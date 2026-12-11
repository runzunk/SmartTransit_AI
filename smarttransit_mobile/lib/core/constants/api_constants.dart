import 'package:flutter/foundation.dart';

const configuredBaseUrl = String.fromEnvironment('API_BASE_URL');

String get defaultApiBaseUrl {
  if (configuredBaseUrl.isNotEmpty) return configuredBaseUrl;
  return kIsWeb ? 'http://127.0.0.1:8000' : 'http://10.0.2.2:8000';
}

const accessTokenStorageKey = 'smarttransit_access_token';
