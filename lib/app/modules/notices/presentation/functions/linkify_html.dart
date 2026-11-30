import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

// Chars that end a URL: whitespace, markup quotes and Hangul (U+3131-318E,
// U+AC00-D7A3), so `https://a.com/x에서` links only `https://a.com/x`.
const _stop = r'\s<>"\u3131-\u318E\uAC00-\uD7A3';
final _hasUrl = RegExp(r'https?://|[a-z0-9]\.[a-z]', caseSensitive: false);
final _urlPattern = RegExp(
  '(?<![\\w@./:-])'
  '(?:'
  'https?://[^$_stop]+'
  '|www\\.[^$_stop]+'
  '|(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,24}(?![\\w@-])(?::\\d+)?(?:[/?#][^$_stop]*)?'
  ')',
  caseSensitive: false,
);
final _scheme = RegExp(r'^https?://', caseSensitive: false);
final _bareScheme = RegExp(r'^(?:https?://|www\.)$', caseSensitive: false);
final _trailing = RegExp(r'[.,]$');
const _skipTags = {'a', 'code', 'pre', 'script', 'style'};

/// Only bare domains (no scheme) are checked against this list, so that
/// `file.txt`, `v1.2` and `3.14` are not linked.
const _tlds = {
  'com',
  'net',
  'org',
  'edu',
  'gov',
  'mil',
  'int',
  'info',
  'biz',
  'name',
  'pro',
  'io',
  'ai',
  'app',
  'dev',
  'me',
  'co',
  'tv',
  'xyz',
  'site',
  'online',
  'tech',
  'store',
  'blog',
  'cloud',
  'page',
  'link',
  'live',
  'news',
  'shop',
  'club',
  'top',
  'wiki',
  'kr',
  'jp',
  'cn',
  'us',
  'uk',
  'de',
  'fr',
  'ru',
  'it',
  'es',
  'nl',
  'se',
  'no',
  'fi',
  'dk',
  'ch',
  'at',
  'be',
  'pl',
  'cz',
  'ca',
  'au',
  'nz',
  'in',
  'sg',
  'hk',
  'tw',
  'th',
  'vn',
  'id',
  'my',
  'ph',
  'br',
  'mx',
  'ar',
  'cl',
  'za',
  'ie',
  'pt',
  'gr',
  'tr',
  'il',
  'ua',
  'eu',
  'asia',
  'ly',
  'gg',
  'to',
  'fm',
  'cc',
  'ws',
  'gl',
  'sh',
  'so',
};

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

/// Drops trailing `.`/`,` and any `)` that has no matching `(`.
String _trimTrailing(String url) {
  while (url.isNotEmpty) {
    if (_trailing.hasMatch(url)) {
      url = url.substring(0, url.length - 1);
    } else if (url.endsWith(')') &&
        ')'.allMatches(url).length > '('.allMatches(url).length) {
      url = url.substring(0, url.length - 1);
    } else {
      break;
    }
  }
  return url;
}

bool _isLinkable(String url) {
  if (_bareScheme.hasMatch(url)) return false;
  if (_scheme.hasMatch(url)) return true;
  if (url.toLowerCase().startsWith('www.')) {
    // `www.user@example.com` is an email address, not a URL.
    return !url.split(RegExp(r'[/?#]')).first.contains('@');
  }
  final host = url.split(RegExp(r'[:/?#]')).first;
  return _tlds.contains(host.split('.').last.toLowerCase());
}

List<Node>? _linkifyText(String text) {
  final nodes = <Node>[];
  var last = 0;
  for (final match in _urlPattern.allMatches(text)) {
    final url = _trimTrailing(match.group(0)!);
    if (!_isLinkable(url)) continue;
    if (match.start > last) nodes.add(Text(text.substring(last, match.start)));
    final href = _scheme.hasMatch(url) ? url : 'https://$url';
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
