import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.code});
  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({
    required this.baseUrl,
    this.getAccessToken,
    this.onUnauthorized,
  });

  final String baseUrl;
  final Future<String?> Function()? getAccessToken;
  final Future<void> Function()? onUnauthorized;

  Future<Map<String, dynamic>> get(String path) => _send('GET', path);

  Future<Map<String, dynamic>> post(String path, [Map<String, dynamic>? body]) =>
      _send('POST', path, body: body);

  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) =>
      _send('PATCH', path, body: body);

  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body) =>
      _send('PUT', path, body: body);

  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
  }) =>
      _send('DELETE', path, body: body);

  bool _isPresignedExternal(Uri uri) {
    final base = Uri.parse(baseUrl);
    return uri.hasScheme &&
        uri.host.isNotEmpty &&
        (uri.host != base.host || uri.port != base.port);
  }

  /// Raw byte download (media/backup GET). Path may be absolute or relative.
  Future<Uint8List> getBytes(String pathOrUrl) async {
    final uri = pathOrUrl.startsWith('http')
        ? Uri.parse(pathOrUrl)
        : Uri.parse('$baseUrl$pathOrUrl');
    final headers = <String, String>{'Accept': '*/*'};
    if (!_isPresignedExternal(uri)) {
      final token = await getAccessToken?.call();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    final res = await http.get(uri, headers: headers).timeout(
      const Duration(seconds: 120),
    );
    if (res.statusCode == 401) {
      await onUnauthorized?.call();
    }
    if (res.statusCode >= 400) {
      throw ApiException('Download failed', statusCode: res.statusCode);
    }
    return res.bodyBytes;
  }

  /// Raw byte upload (media PUT). Path may be absolute upload_url or relative.
  /// Presigned MinIO URLs omit Bearer; API-proxy paths keep JWT.
  Future<void> putBytes(String pathOrUrl, List<int> bytes, String contentType) async {
    final uri = pathOrUrl.startsWith('http')
        ? Uri.parse(pathOrUrl)
        : Uri.parse('$baseUrl$pathOrUrl');
    final headers = <String, String>{
      'Content-Type': contentType,
      'Accept': 'application/json',
    };
    if (!_isPresignedExternal(uri)) {
      final token = await getAccessToken?.call();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    final res = await http.put(uri, headers: headers, body: bytes).timeout(
      const Duration(seconds: 120),
    );
    if (res.statusCode == 401) {
      await onUnauthorized?.call();
    }
    if (res.statusCode >= 400) {
      throw ApiException('Upload failed', statusCode: res.statusCode);
    }
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final token = await getAccessToken?.call();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    late http.Response res;
    try {
      final req = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) req.body = jsonEncode(body);
      final streamed = await req.send().timeout(const Duration(seconds: 20));
      res = await http.Response.fromStream(streamed);
    } catch (_) {
      throw ApiException(
        'Cannot reach Relay server ($baseUrl). Is the API running?',
      );
    }

    Map<String, dynamic> json = {};
    if (res.body.isNotEmpty) {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) json = decoded;
    }

    if (res.statusCode == 401) {
      await onUnauthorized?.call();
    }

    if (res.statusCode >= 400) {
      final err = json['error'];
      var message = 'Request failed';
      String? code;
      if (err is Map) {
        message = (err['message'] as String?) ?? message;
        code = err['code'] as String?;
      }
      throw ApiException(message, statusCode: res.statusCode, code: code);
    }

    return json;
  }
}
