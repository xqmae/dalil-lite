import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Internal seam of `library/` for persisting remembered encrypted-PDF
/// passwords in the OS credential store (Windows Credential Manager / Android
/// Keystore), swappable with [FakeCredentialStore] in tests.
abstract interface class CredentialStore {
  Future<String?> readPassword(String documentId);
  Future<void> writePassword(String documentId, String password);
  Future<void> deletePassword(String documentId);
}

/// Production [CredentialStore] backed by `flutter_secure_storage`.
class SecureCredentialStore implements CredentialStore {
  SecureCredentialStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _keyPrefix = 'dalil_lite_doc_pw_';
  final FlutterSecureStorage _storage;

  String _key(String documentId) => '$_keyPrefix$documentId';

  @override
  Future<String?> readPassword(String documentId) =>
      _storage.read(key: _key(documentId));

  @override
  Future<void> writePassword(String documentId, String password) =>
      _storage.write(key: _key(documentId), value: password);

  @override
  Future<void> deletePassword(String documentId) =>
      _storage.delete(key: _key(documentId));
}

/// In-memory [CredentialStore] fake for unit/widget tests, supporting
/// simulated keystore failures (e.g., Android lock-screen reset).
class FakeCredentialStore implements CredentialStore {
  final Map<String, String> _passwords = <String, String>{};

  bool throwOnRead = false;
  bool throwOnWrite = false;
  bool throwOnDelete = false;

  Map<String, String> get entries =>
      Map<String, String>.unmodifiable(_passwords);

  @override
  Future<String?> readPassword(String documentId) async {
    if (throwOnRead) {
      throw StateError('Simulated credential store read failure.');
    }
    return _passwords[documentId];
  }

  @override
  Future<void> writePassword(String documentId, String password) async {
    if (throwOnWrite) {
      throw StateError('Simulated credential store write failure.');
    }
    _passwords[documentId] = password;
  }

  @override
  Future<void> deletePassword(String documentId) async {
    if (throwOnDelete) {
      throw StateError('Simulated credential store delete failure.');
    }
    _passwords.remove(documentId);
  }
}
