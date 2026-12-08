import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'account.dart';

/// The account on Firebase: login with Google or e-mail and password, open to everyone with a
/// confirmed e-mail, as the Firestore rules decide it (firebase/firestore.rules).
class FirebaseAccountBackend implements AccountBackend {
  FirebaseAccountBackend() {
    _auth.setLanguageCode('it'); // confirmation and password e-mails in Italian
  }

  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;
  bool _googleReady = false;

  static AccountUser? _user(User? u) => u == null
      ? null
      : AccountUser(
          uid: u.uid,
          email: u.email ?? '',
          verified: u.emailVerified,
          name: u.displayName,
          google: u.providerData.any((p) => p.providerId == 'google.com'),
        );

  @override
  Stream<AccountUser?> userChanges() => _auth.userChanges().map(_user);

  @override
  Future<void> signInWithGoogle() async {
    final google = GoogleSignIn.instance;
    try {
      if (!_googleReady) {
        await google.initialize(); // the web client comes from google-services.json
        _googleReady = true;
      }
      final account = await google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) throw const AccountError('Google non ha dato il permesso di accesso. Riprova.');
      await _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
    } on GoogleSignInException catch (err) {
      if (err.code == GoogleSignInExceptionCode.canceled) return; // closed by the user
      throw AccountError('Accesso con Google non riuscito (${err.code.name}). Riprova.');
    } on FirebaseAuthException catch (err) {
      throw AccountError(_authMessage(err));
    }
  }

  @override
  Future<void> signInWithEmail(String email, String password) =>
      _guard(() => _auth.signInWithEmailAndPassword(email: email, password: password));

  @override
  Future<void> register(String email, String password) => _guard(() async {
        final cred = await _auth.createUserWithEmailAndPassword(email: email, password: password);
        await cred.user?.sendEmailVerification();
      });

  @override
  Future<void> sendPasswordReset(String email) => _guard(() => _auth.sendPasswordResetEmail(email: email));

  @override
  Future<void> sendVerification() => _guard(() async => _auth.currentUser?.sendEmailVerification());

  @override
  Future<AccountUser?> reload() async {
    final u = _auth.currentUser;
    if (u == null) return null;
    await _guard(() async {
      await u.reload();
      await _auth.currentUser?.getIdToken(true); // the rules see the confirmed e-mail only in a new token
    });
    return _user(_auth.currentUser);
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    if (_googleReady) await GoogleSignIn.instance.signOut();
  }

  @override
  Future<bool> isAdmitted(String uid) async {
    try {
      await _db.doc('utenti/$uid').get(const GetOptions(source: Source.server));
      return true;
    } on FirebaseException catch (err) {
      if (err.code == 'permission-denied') return false;
      rethrow;
    }
  }

  @override
  Future<void> forgetEmail(String uid) async {
    final doc = _db.doc('utenti/$uid');
    final snap = await doc.get();
    if (snap.data()?.containsKey('email') ?? false) await doc.update({'email': FieldValue.delete()});
  }

  @override
  Future<void> reauthenticate({String? password}) async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      if (password != null) {
        await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email ?? '', password: password));
        _confirmedAt = DateTime.now();
      } else {
        final google = GoogleSignIn.instance;
        if (!_googleReady) {
          await google.initialize();
          _googleReady = true;
        }
        final idToken = (await google.authenticate()).authentication.idToken;
        if (idToken == null) throw const AccountError('Google non ha dato il permesso di accesso. Riprova.');
        await user.reauthenticateWithCredential(GoogleAuthProvider.credential(idToken: idToken));
        _confirmedAt = DateTime.now();
      }
    } on GoogleSignInException catch (err) {
      if (err.code == GoogleSignInExceptionCode.canceled) {
        throw const AccountError('Conferma annullata: l’account non è stato eliminato.');
      }
      throw AccountError('Accesso con Google non riuscito (${err.code.name}). Riprova.');
    } on FirebaseAuthException catch (err) {
      throw AccountError(_authMessage(err));
    }
  }

  /// Firebase lets an account be deleted only within a few minutes of signing in: past that,
  /// the identity is confirmed first, so the data are not deleted while the account stays.
  static const _recentSignIn = Duration(minutes: 4);
  DateTime? _confirmedAt; // the last confirmation of the identity in this session

  @override
  Future<void> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;
    final uid = user.uid;
    final google = user.providerData.any((p) => p.providerId == 'google.com');
    final times = [user.metadata.lastSignInTime, _confirmedAt].whereType<DateTime>();
    final last = times.isEmpty ? null : times.reduce((a, b) => a.isAfter(b) ? a : b);
    if (last == null || DateTime.now().difference(last) > _recentSignIn) {
      throw ReauthNeeded(google: google);
    }
    try {
      // The data first, while the rules still let this account in (a batch takes up to 500)
      for (final name in const ['artisti', 'novita', 'anteprime', 'telefoni']) {
        final docs = (await _db.collection('utenti/$uid/$name').get()).docs;
        for (var start = 0; start < docs.length; start += 400) {
          final batch = _db.batch();
          for (final d in docs.skip(start).take(400)) {
            batch.delete(d.reference);
          }
          await batch.commit();
        }
      }
      await _db.doc('utenti/$uid').delete();
    } on FirebaseException catch (err) {
      if (err.code != 'permission-denied') {
        throw AccountError('Dati non cancellati (${err.code}). Controlla la connessione e riprova.');
      }
    }
    try {
      await user.delete();
    } on FirebaseAuthException catch (err) {
      // Rare (the clock of the phone is wrong): the data are gone, the account is deleted
      // after the new confirmation; what is left meanwhile goes with the cleanup on GitHub
      if (err.code == 'requires-recent-login') throw ReauthNeeded(google: google);
      throw AccountError(_authMessage(err));
    }
    if (_googleReady) await GoogleSignIn.instance.signOut();
  }

  static Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on FirebaseAuthException catch (err) {
      throw AccountError(_authMessage(err));
    }
  }

  static String _authMessage(FirebaseAuthException err) => switch (err.code) {
        'invalid-email' => 'L’indirizzo email non è valido.',
        'user-disabled' => 'Questo account è stato disattivato.',
        'user-not-found' || 'wrong-password' || 'invalid-credential' => 'Email o password sbagliate.',
        'email-already-in-use' => 'Esiste già un account con questa email: accedi, o recupera la password.',
        'weak-password' => 'La password è troppo debole: usane una di almeno 6 caratteri.',
        'too-many-requests' => 'Troppi tentativi: aspetta qualche minuto e riprova.',
        'network-request-failed' => 'Senza connessione: riprova quando sei online.',
        'operation-not-allowed' => 'Questo modo di accesso non è attivo in Firebase.',
        'account-exists-with-different-credential' =>
          'Questa email ha già un account con un altro modo di accesso: usa quello.',
        _ => 'Accesso non riuscito (${err.code}).',
      };
}
