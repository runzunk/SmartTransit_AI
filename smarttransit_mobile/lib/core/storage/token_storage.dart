import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../constants/api_constants.dart';

class TokenStorage {
  const TokenStorage({this.storage = const FlutterSecureStorage()});

  final FlutterSecureStorage storage;

  Future<String?> read() => storage.read(key: accessTokenStorageKey);

  Future<void> save(String token) =>
      storage.write(key: accessTokenStorageKey, value: token);

  Future<void> clear() => storage.delete(key: accessTokenStorageKey);
}
