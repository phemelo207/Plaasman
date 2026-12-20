import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'record.dart';

class Problem implements Exception {
  final String message;
  const Problem(this.message);
  @override
  String toString() => message;
}

abstract interface class Remote {
  Future<Json> pull(String? cursor);
  Future<Json> commit(Entry entry);
  Future<void> upload(String id, Uint8List bytes);
  Future<Uint8List> download(String id);
}

class Appwrite implements Remote {
  static const endpoint = String.fromEnvironment('APPWRITE_ENDPOINT');
  static const project = String.fromEnvironment('APPWRITE_PROJECT');
  static const team = String.fromEnvironment(
    'APPWRITE_TEAM',
    defaultValue: 'family_farm',
  );
  static const bucket = String.fromEnvironment(
    'APPWRITE_BUCKET',
    defaultValue: 'cattle_photos',
  );
  static const function = String.fromEnvironment(
    'APPWRITE_FUNCTION',
    defaultValue: 'herd',
  );
  static const demo = project == '' && endpoint == '';
  static const _vault = FlutterSecureStorage();
  static const _key = 'plaasman:$endpoint:$project:$team:$function';
  final String user, _cookie;
  Appwrite._(this.user, this._cookie);

  static Future<Appwrite?> saved() async {
    final value = await _vault.read(key: _key);
    if (value == null) return null;
    final json = jsonDecode(value);
    return Appwrite._(json['user'], json['cookie']);
  }

  Future<void> remember() => _vault.write(
    key: _key,
    value: jsonEncode({'user': user, 'cookie': _cookie}),
  );
  Future<void> signOut() async {
    await _vault.delete(key: _key);
    try {
      await http
          .delete(_uri('/account/sessions/current'), headers: _headers)
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Local sign out also works when Appwrite is paused.
    }
  }

  static Uri _uri(String path) {
    final url = Uri.parse('$endpoint$path');
    if (url.scheme != 'https' || url.host.isEmpty || project.isEmpty) {
      throw const Problem('Check the HTTPS endpoint and project ID.');
    }
    return url;
  }

  static const _base = {
    'X-Appwrite-Project': project,
    'X-Appwrite-Platform': 'com.example.plaasman',
  };
  Map<String, String> get _headers => {..._base, 'Cookie': _cookie};
  static void _check(http.Response response) {
    final status = response.statusCode;
    if (status == 401 || status == 403) {
      throw const Problem('Check your family account or sign in again.');
    }
    if (status < 200 || status >= 300) {
      throw Problem('Appwrite could not complete the request ($status).');
    }
  }

  static Future<Appwrite> login(String email, String password) async {
    final response = await http
        .post(
          _uri('/account/sessions/email'),
          headers: {..._base, 'Content-Type': 'application/json'},
          body: jsonEncode({'email': email.trim(), 'password': password}),
        )
        .timeout(const Duration(seconds: 20));
    _check(response);
    final cookie = RegExp(
      '(?:^|,\\s*)(a_session_${RegExp.escape(project)}=[^;,]+)',
    ).firstMatch(response.headers['set-cookie'] ?? '')?.group(1);
    if (cookie == null) {
      throw const Problem('No secure Appwrite session received.');
    }
    final session = Appwrite._(jsonDecode(response.body)['userId'], cookie);
    final result = await session.pull(null);
    if (!result['members'].containsKey(session.user)) {
      throw const Problem('Family membership required.');
    }
    return session;
  }

  Future<Json> _execute(Json payload) async {
    final response = await http
        .post(
          _uri('/functions/$function/executions'),
          headers: {..._headers, 'Content-Type': 'application/json'},
          body: jsonEncode({
            'body': jsonEncode(payload),
            'async': false,
            'method': 'POST',
            'headers': {'content-type': 'application/json'},
          }),
        )
        .timeout(const Duration(seconds: 30));
    _check(response);
    final execution = jsonDecode(utf8.decode(response.bodyBytes));
    if (execution['status'] != 'completed') {
      throw const Problem('The herd function did not complete.');
    }
    final Json result = jsonDecode(execution['responseBody']);
    if (result.containsKey('error')) throw Problem(result['error']);
    return result;
  }

  @override
  Future<Json> pull(String? cursor) =>
      _execute({'action': 'pull', 'cursor': cursor});
  @override
  Future<Json> commit(Entry entry) =>
      _execute({'action': 'commit', 'row': entry.toJson()});

  static const files = '/storage/buckets/$bucket/files';
  @override
  Future<void> upload(String id, Uint8List bytes) async {
    final request = http.MultipartRequest('POST', _uri(files))
      ..headers.addAll(_headers)
      ..fields.addAll({'fileId': id, 'permissions[0]': 'read("team:$team")'})
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: '$id.jpg',
          contentType: MediaType('image', 'jpeg'),
        ),
      );
    final result = await request
        .send()
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 45));
    if (result.statusCode == 409) {
      // A previous upload may have succeeded just before losing connectivity.
      final stored = await download(id);
      if (base64Encode(stored) == base64Encode(bytes)) return;
    }
    _check(result);
  }

  @override
  Future<Uint8List> download(String id) async {
    final result = await http
        .get(_uri('$files/$id/view'), headers: _headers)
        .timeout(const Duration(seconds: 30));
    _check(result);
    if (result.bodyBytes.length > 4000000) {
      throw const Problem('Photo exceeds 4 MB.');
    }
    return result.bodyBytes;
  }
}

String explain(Object e) => e is Problem
    ? e.message
    : e is FileSystemException
    ? 'Check the available space and file permissions.'
    : 'Could not connect. Changes are safe on this phone.';
