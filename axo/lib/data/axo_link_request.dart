/// A device-link request handed to the kid app: the short code shown by the
/// parent app plus the server it belongs to.
///
/// Accepted inputs, because a parent may scan the QR code or type the code by
/// hand:
///
/// * `axo://connect?code=ABCDEFGHJKLM&server=https%3A%2F%2Faxo.example.com`
/// * `axo://connect/ABCDEFGHJKLM?server=https%3A%2F%2Faxo.example.com`
/// * `https://axo.example.com/link/ABCDEFGHJKLM` (the QR page itself)
/// * a bare code: `ABCDEFGHJKLM`
class AxoLinkRequest {
  const AxoLinkRequest({required this.code, this.server});

  /// Scheme the kid app registers for parent linking.
  static const scheme = 'axo';
  static const host = 'connect';

  final String code;

  /// Backend base URL, when the input carried one.
  final Uri? server;

  bool get hasServer => server != null;

  /// Parses a scanned URL, a QR page link, or a typed code. Returns null when
  /// the input is not a link request at all.
  static AxoLinkRequest? tryParse(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    final uri = Uri.tryParse(trimmed);
    if (uri != null &&
        uri.hasScheme &&
        uri.scheme != 'http' &&
        uri.scheme != 'https') {
      if (uri.scheme != scheme) return null;
      // `axo://connect/<code>` and `axo://connect?code=<code>`.
      if (uri.host.isNotEmpty && uri.host != host) return null;
      final segments = uri.pathSegments.where((part) => part.isNotEmpty);
      final code = _normalizeCode(
        uri.queryParameters['code'] ??
            (segments.isEmpty ? null : segments.last),
      );
      if (code == null) return null;
      return AxoLinkRequest(code: code, server: _serverFrom(uri));
    }

    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      // The QR code points at `https://<server>/link/<CODE>`.
      final segments = uri.pathSegments
          .where((part) => part.isNotEmpty)
          .toList();
      if (segments.length < 2 || segments[segments.length - 2] != 'link') {
        return null;
      }
      final code = _normalizeCode(segments.last);
      if (code == null) return null;
      return AxoLinkRequest(
        code: code,
        server: Uri.parse('${uri.scheme}://${uri.authority}'),
      );
    }

    final code = _normalizeCode(trimmed);
    return code == null ? null : AxoLinkRequest(code: code);
  }

  static Uri? _serverFrom(Uri uri) {
    final raw = uri.queryParameters['server'];
    final base = raw == null || raw.isEmpty ? null : Uri.tryParse(raw);
    if (base != null && base.hasScheme && base.host.isNotEmpty) {
      return base.replace(path: '', query: null, fragment: null);
    }
    return null;
  }

  /// Codes are uppercase letters and digits, at least six of them.
  static String? _normalizeCode(String? raw) {
    if (raw == null) return null;
    final code = raw.trim().toUpperCase();
    if (code.length < 6 || code.length > 32) return null;
    if (!RegExp(r'^[A-Z0-9]+$').hasMatch(code)) return null;
    return code;
  }
}
