import 'package:html/parser.dart' as html;

final _lineEnd = RegExp(
  r'<br\s*/?>|</(p|div|li|h[1-6]|tr|blockquote)>',
  caseSensitive: false,
);

/// The plain text a notice card shows for a [body] written in HTML.
String previewText(String body) =>
    html
        .parseFragment(body.replaceAllMapped(_lineEnd, (m) => '${m[0]}\n'))
        .text
        ?.trim() ??
    '';
