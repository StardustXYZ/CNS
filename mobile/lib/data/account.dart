import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// The signed-in account, as the app needs it.
@immutable
class AccountUser {
  const AccountUser({required this.uid, required this.email, required this.verified, this.name, this.google = false});

  final String uid;
  final String email;
  final bool verified; // e-mail confirmed (Google accounts always are)
  final String? name;
  final bool google;
}

/// What the account can do in CNS, as the Firestore rules say.
enum Admission { none, checking, admitted, notAdmitted, error }

/// A problem with words for the user.
class AccountError implements Exception {
  const AccountError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Firebase wants a recent sign-in before deleting the account: the app asks for it again
/// (Google's window, or the password) and then retries.
class ReauthNeeded extends AccountError {
  const ReauthNeeded({required this.google}) : super('Per sicurezza conferma di nuovo chi sei.');

  final bool google; // signed in with Google (else e-mail and password)
}

/// Firebase behind an interface, so the tests can do without it.
abstract class AccountBackend {
  Stream<AccountUser?> userChanges();
  Future<void> signInWithGoogle();
  Future<void> signInWithEmail(String email, String password);
  Future<void> register(String email, String password); // also sends the confirmation e-mail
  Future<void> sendPasswordReset(String email);
  Future<void> sendVerification();
  Future<AccountUser?> reload(); // the e-mail may have been confirmed meanwhile
  Future<void> signOut();

  /// Whether the rules let this account in (reading its own document utenti/{uid}): every
  /// account with a confirmed e-mail.
  Future<bool> isAdmitted(String uid);

  /// Takes away the e-mail the old versions saved in the account's settings (for the list
  /// of invited people, now gone): CNS does not need it.
  Future<void> forgetEmail(String uid);

  /// A fresh sign-in, asked by Firebase before deleting the account ([password] for e-mail accounts).
  Future<void> reauthenticate({String? password});

  /// Deletes the account's data in Firestore (artists, Novità, In arrivo, phones, settings)
  /// and then the account itself. Throws [ReauthNeeded] when Firebase wants a recent
  /// sign-in first: then nothing has been deleted yet.
  Future<void> deleteAccount();
}

/// The last account let in on this phone: without connection it gets in again.
abstract class AdmittedStore {
  Future<String> read(); // "" when there is none
  Future<void> write(String uid);
}

class FileAdmittedStore implements AdmittedStore {
  Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/account_entrato.txt');

  @override
  Future<String> read() async {
    try {
      final file = await _file();
      return await file.exists() ? (await file.readAsString()).trim() : '';
    } catch (_) {
      return '';
    }
  }

  @override
  Future<void> write(String uid) async {
    try {
      await (await _file()).writeAsString(uid);
    } catch (_) {
      // Not essential: without connection the app waits for it, as the first time
    }
  }
}

class MemoryAdmittedStore implements AdmittedStore {
  String uid = '';

  @override
  Future<String> read() async => uid;

  @override
  Future<void> write(String value) async => uid = value;
}

/// The account part of the app: who is signed in and whether Firebase lets it in.
/// Without a backend (Firebase not started, or in the tests) the account is not available.
class AccountStore extends ChangeNotifier {
  AccountStore(this._backend, this._admitted) {
    _sub = _backend?.userChanges().listen(_onUser);
  }

  final AccountBackend? _backend;
  final AdmittedStore _admitted;
  static const _retryAfter = Duration(minutes: 1);
  Timer? _retry; // let in without connection: the rules are asked again
  StreamSubscription<AccountUser?>? _sub;

  bool get available => _backend != null;
  AccountUser? user;
  Admission admission = Admission.none;
  bool busy = false;

  /// Run before signing out, while still signed in (e.g. to unregister this phone).
  final beforeSignOut = <Future<void> Function()>[];

  void _onUser(AccountUser? u) {
    final changed = u?.uid != user?.uid || u?.verified != user?.verified;
    user = u;
    if (changed) {
      _retry?.cancel();
      admission = Admission.none; // the answer was about the account of before
    }
    if (u == null) {
      admission = Admission.none;
      notifyListeners();
    } else if (changed) {
      checkAdmission();
    } else {
      notifyListeners();
    }
  }

  /// Ask the rules whether this account is in (it is, once the e-mail is confirmed). One already
  /// let in on this phone gets in at once, also without connection, and is checked meanwhile.
  Future<void> checkAdmission() async {
    final u = user, backend = _backend;
    if (u == null || backend == null) return;
    _retry?.cancel();
    if (!u.verified) {
      admission = Admission.none; // first the e-mail must be confirmed
      notifyListeners();
      return;
    }
    if (admission != Admission.admitted) {
      admission = Admission.checking;
      notifyListeners();
    }
    final known = await _admitted.read() == u.uid;
    if (user?.uid != u.uid) return;
    if (known && admission != Admission.admitted) {
      admission = Admission.admitted;
      notifyListeners();
    }
    try {
      final ok = await backend.isAdmitted(u.uid);
      if (user?.uid != u.uid) return; // signed out or changed account meanwhile
      admission = ok ? Admission.admitted : Admission.notAdmitted;
      if (ok != known) unawaited(_admitted.write(ok ? u.uid : ''));
      if (ok) {
        // Not needed to use the app: a failure here only waits for the next opening
        unawaited(backend.forgetEmail(u.uid).catchError((Object err) {
          debugPrint('Vecchia email non tolta dalle impostazioni: $err');
        }));
      }
    } catch (err) {
      debugPrint('Ammissione non controllata: $err');
      if (user?.uid != u.uid || _disposed) return;
      if (known) {
        _retry = Timer(_retryAfter, checkAdmission);
      } else {
        admission = Admission.error;
      }
    }
    notifyListeners();
  }

  /// Runs an account action, showing it as busy; errors come back with words for the user.
  Future<void> _run(Future<void> Function(AccountBackend backend) action) async {
    final backend = _backend;
    if (backend == null) throw const AccountError("L'accesso non è disponibile in questa versione.");
    busy = true;
    notifyListeners();
    try {
      await action(backend);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signInWithGoogle() => _run((b) => b.signInWithGoogle());
  Future<void> signInWithEmail(String email, String password) => _run((b) => b.signInWithEmail(email.trim(), password));
  Future<void> register(String email, String password) => _run((b) => b.register(email.trim(), password));
  Future<void> sendPasswordReset(String email) => _run((b) => b.sendPasswordReset(email.trim()));
  Future<void> sendVerification() => _run((b) => b.sendVerification());
  Future<void> signOut() => _run((b) async {
        for (final hook in [...beforeSignOut]) {
          await hook();
        }
        await b.signOut();
        await _admitted.write('');
      });

  /// "Elimina l'account": its data in Firebase and the account. Not undoable.
  Future<void> deleteAccount() => _run((b) async {
        await b.deleteAccount();
        await _admitted.write('');
      });

  /// Signs in again before deleting the account, when Firebase asks for it.
  Future<void> reauthenticate({String? password}) => _run((b) => b.reauthenticate(password: password));

  /// "Ho confermato": reads the account again; if the e-mail is now confirmed, checks it.
  Future<bool> reloadVerified() async {
    var verified = false;
    await _run((b) async {
      final u = await b.reload();
      if (u != null) _onUser(u);
      verified = u?.verified ?? false;
    });
    return verified;
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}

/// A plausible e-mail address (Firebase checks it for real).
bool looksLikeEmail(String text) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text.trim());
