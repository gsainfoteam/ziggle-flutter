import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

final _hasUrl = RegExp(r'https?://|www\.', caseSensitive: false);
final _urlPattern = RegExp(
  r'(?:https?://|www\.)[^\s<>"ㄱ-ㆎ가-힣]+',
  caseSensitive: false,
);
final _bareScheme = RegExp(r'^(?:https?://|www\.)$', caseSensitive: false);
final _trailing = RegExp(r'[).,]+$');
const _skipTags = {'a', 'code', 'pre'};

/// Wraps plain-text URLs (http/https/www.) outside of `<a>`, `<code>` and
/// `<pre>` in `<a href>` so they are tappable. Trailing `)`, `.`, `,` are not
/// part of the link, and Hangul directly after a URL ends it.
String linkifyHtml(String html) {
  if (!_hasUrl.hasMatch(html)) return html;
  final fragment = html_parser.parseFragment(html);
  _walk(fragment);
  return fragment.outerHtml;
}

void _walk(Node node) {
  for (final child in node.nodes.toList()) {
    if (child is Element) {
      if (!_skipTags.contains(child.localName)) _walk(child);
    } else if (child is Text) {
      final replaced = _linkifyText(child.data);
      if (replaced == null) continue;
      final parent = child.parentNode!;
      final index = parent.nodes.indexOf(child);
      parent.nodes.removeAt(index);
      parent.nodes.insertAll(index, replaced);
    }
  }
}

List<Node>? _linkifyText(String text) {
  final nodes = <Node>[];
  var last = 0;
  for (final match in _urlPattern.allMatches(text)) {
    final url = match.group(0)!.replaceFirst(_trailing, '');
    if (_bareScheme.hasMatch(url)) continue;
    if (match.start > last) nodes.add(Text(text.substring(last, match.start)));
    final href = url.toLowerCase().startsWith('www.') ? 'https://$url' : url;
    nodes.add(
      Element.tag('a')
        ..attributes['href'] = href
        ..append(Text(url)),
    );
    last = match.start + url.length;
  }
  if (nodes.isEmpty) return null;
  if (last < text.length) nodes.add(Text(text.substring(last)));
  return nodes;
}
