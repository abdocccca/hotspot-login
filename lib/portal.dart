import 'dart:convert';
import 'package:crypto/crypto.dart' as c;
import 'package:http/http.dart' as http;

/// Talks to a standard MikroTik hotspot portal as an ordinary client.
/// Only the user's own card/username+password is used.
class Portal {
  Portal({this.base = 'http://10.0.0.1'});
  final String base;
  static const _t = Duration(seconds: 6);

  /// True if internet already works (no captive portal in the way).
  Future<bool> online() async {
    try {
      final r = await http
          .get(Uri.parse('http://connectivitycheck.gstatic.com/generate_204'))
          .timeout(_t);
      return r.statusCode == 204;
    } catch (_) {
      return false;
    }
  }

  /// Plain login. Works when the portal accepts clear-text fields.
  /// If the login page has hexMD5/chap-id values, [loginChap] is used.
  Future<LoginResult> login(String user, String pass) async {
    try {
      // Read the login page to see if CHAP is required.
      final page = await http.get(Uri.parse('$base/login')).timeout(_t);
      final html = utf8.decode(page.bodyBytes, allowMalformed: true);
      final chapId = RegExp(r"hexMD5\('((?:\\\d{3})+)'").firstMatch(html);
      final chapSalt = RegExp(r"\+ hexMD5\('[^']*'\s*\+\s*document\.login\.password\.value\s*\+\s*'((?:\\\d{3})+)'")
          .firstMatch(html);
      Map<String, String> body;
      if (chapId != null && chapSalt != null) {
        final id = _unoct(chapId.group(1)!);
        final salt = _unoct(chapSalt.group(1)!);
        final hash =
            c.md5.convert([...id, ...utf8.encode(pass), ...salt]).toString();
        body = {'username': user, 'password': hash, 'dst': '', 'popup': 'true'};
      } else {
        body = {'username': user, 'password': pass, 'dst': '', 'popup': 'true'};
      }
      final r = await http
          .post(Uri.parse('$base/login'), body: body)
          .timeout(_t);
      final text = utf8.decode(r.bodyBytes, allowMalformed: true);
      if (await online() || text.contains('/status') || text.contains('logout')) {
        return LoginResult(true, 'تم تسجيل الدخول');
      }
      final err = RegExp(r'class="info[^"]*"[^>]*>([^<]+)<').firstMatch(text) ??
          RegExp(r'<td[^>]*>([^<]*(invalid|expired|limit)[^<]*)<', caseSensitive: false).firstMatch(text);
      return LoginResult(false, err?.group(1)?.trim() ?? 'فشل تسجيل الدخول');
    } catch (e) {
      return LoginResult(false, 'تعذر الوصول للراوتر ($base)');
    }
  }

  Future<void> logout() async {
    try {
      await http.get(Uri.parse('$base/logout')).timeout(_t);
    } catch (_) {}
  }

  /// Parses /status. Standard template is an HTML table of label/value cells.
  /// The parser is label-based and must be tuned with the real page.
  Future<Status?> status() async {
    try {
      final r = await http.get(Uri.parse('$base/status')).timeout(_t);
      final html = utf8.decode(r.bodyBytes, allowMalformed: true);
      final cells = RegExp(r'<td[^>]*>(.*?)</td>', dotAll: true)
          .allMatches(html)
          .map((m) => m.group(1)!.replaceAll(RegExp(r'<[^>]+>'), '').trim())
          .where((s) => s.isNotEmpty)
          .toList();
      final map = <String, String>{};
      for (var i = 0; i + 1 < cells.length; i++) {
        if (cells[i].endsWith(':') || _known(cells[i])) {
          map[cells[i].replaceAll(':', '').trim().toLowerCase()] = cells[i + 1];
        }
      }
      if (map.isEmpty) return null;
      return Status(map, html);
    } catch (_) {
      return null;
    }
  }

  static bool _known(String s) {
    final l = s.toLowerCase();
    return ['user', 'ip address', 'bytes up/down', 'connected', 'status refresh', 'time left', 'uptime', 'bytes left'].any(l.contains);
  }

  static List<int> _unoct(String s) => RegExp(r'\\(\d{3})')
      .allMatches(s)
      .map((m) => int.parse(m.group(1)!, radix: 8))
      .toList();
}

class LoginResult {
  LoginResult(this.ok, this.message);
  final bool ok;
  final String message;
}

class Status {
  Status(this.fields, this.raw);
  final Map<String, String> fields;
  final String raw;
}
