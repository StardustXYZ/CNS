import 'dart:async';

import 'package:cns/data/account.dart';

/// Firebase as the rules would answer: every account with a confirmed e-mail gets in
/// ("capo" signs in with Google, amico@example.com with a password).
class FakeBackend implements AccountBackend {
  final _users = StreamController<AccountUser?>.broadcast();
  AccountUser? _current;
  final accounts = <String, String>{'amico@example.com': 'segreta1'}; // e-mail -> password
  final verifiedEmails = <String>{'amico@example.com'};
  final sent = <String>[];
  final forgotten = <String>[]; // uids whose old e-mail was taken off the settings
  bool offline = false;
  bool refused = false; // the rules refuse the account (e.g. not published yet)
  bool needsReauth = false; // Firebase wants a recent sign-in before deleting
  final reauths = <String?>[]; // the passwords given to confirm (null: Google)

  static const capo = AccountUser(uid: 'capo', email: 'Capo@gmail.com', verified: true, name: 'Capo', google: true);

  void _set(AccountUser? u) {
    _current = u;
    _users.add(u);
  }

  AccountUser _emailUser(String email) =>
      AccountUser(uid: email.split('@').first, email: email, verified: verifiedEmails.contains(email));

  @override
  Stream<AccountUser?> userChanges() => _users.stream;

  @override
  Future<void> signInWithGoogle() async => _set(capo);

  @override
  Future<void> signInWithEmail(String email, String password) async {
    if (accounts[email] != password) throw const AccountError('Email o password sbagliate.');
    _set(_emailUser(email));
  }

  @override
  Future<void> register(String email, String password) async {
    if (accounts.containsKey(email)) throw const AccountError('Esiste già un account con questa email.');
    accounts[email] = password;
    sent.add('conferma:$email');
    _set(_emailUser(email));
  }

  @override
  Future<void> sendPasswordReset(String email) async => sent.add('password:$email');

  @override
  Future<void> sendVerification() async => sent.add('conferma:${_current!.email}');

  @override
  Future<AccountUser?> reload() async {
    final u = _current == null ? null : _emailUser(_current!.email);
    if (u != null) _current = u;
    return u;
  }

  @override
  Future<void> signOut() async => _set(null);

  @override
  Future<bool> isAdmitted(String uid) async {
    if (offline) throw Exception('unavailable');
    return !refused && (_current?.verified ?? false);
  }

  @override
  Future<void> forgetEmail(String uid) async => forgotten.add(uid);

  @override
  Future<void> reauthenticate({String? password}) async {
    if (password != null && accounts[_current!.email] != password) throw const AccountError('Password sbagliata.');
    reauths.add(password);
    needsReauth = false;
  }

  final deleted = <String>[];

  @override
  Future<void> deleteAccount() async {
    if (needsReauth) throw ReauthNeeded(google: _current!.google);
    deleted.add(_current!.uid);
    _set(null);
  }
}

Future<void> settle() => Future<void>.delayed(Duration.zero);
