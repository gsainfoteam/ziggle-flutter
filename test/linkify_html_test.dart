import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/notices/presentation/functions/linkify_html.dart';

void main() {
  test('links plain http/https/www URLs', () {
    expect(
      linkifyHtml('<p>see https://a.com/x and www.b.com</p>'),
      '<p>see <a href="https://a.com/x">https://a.com/x</a> and '
      '<a href="https://www.b.com">www.b.com</a></p>',
    );
  });

  test('excludes trailing ) . ,', () {
    expect(
      linkifyHtml('<p>(https://a.com/x).</p>'),
      '<p>(<a href="https://a.com/x">https://a.com/x</a>).</p>',
    );
    expect(
      linkifyHtml('<p>https://a.com, ok</p>'),
      '<p><a href="https://a.com">https://a.com</a>, ok</p>',
    );
  });

  test('stops at Hangul attached to URL', () {
    expect(
      linkifyHtml('<p>https://a.com/x에서 확인</p>'),
      '<p><a href="https://a.com/x">https://a.com/x</a>에서 확인</p>',
    );
  });

  test('leaves a, code and pre untouched', () {
    const src =
        '<a href="https://a.com">https://a.com</a><code>https://b.com</code>'
        '<pre>https://c.com</pre>';
    expect(linkifyHtml(src), src);
  });

  test('no URL returns input as is', () {
    expect(linkifyHtml('<p>hello</p>'), '<p>hello</p>');
  });

  test('keeps balanced parentheses', () {
    expect(
      linkifyHtml('<p>(https://a.com/x(y))</p>'),
      '<p>(<a href="https://a.com/x(y)">https://a.com/x(y)</a>)</p>',
    );
  });

  test('links scheme-less domains only with a valid TLD', () {
    expect(
      linkifyHtml('<p>naver.com/a</p>'),
      '<p><a href="https://naver.com/a">naver.com/a</a></p>',
    );
    for (final t in ['file.txt', 'v1.2', '3.14']) {
      expect(linkifyHtml('<p>$t</p>'), '<p>$t</p>');
    }
  });

  test('skips non-http(s) schemes and emails', () {
    for (final t in [
      'ftp://a.com/x',
      'mailto:a@b.com',
      'me@a.com',
      'www.user@example.com',
    ]) {
      expect(linkifyHtml('<p>$t</p>'), '<p>$t</p>');
    }
  });

  test('links IP address URLs on their own', () {
    expect(
      linkifyHtml('<p>https://1.1.1.1/</p>'),
      '<p><a href="https://1.1.1.1/">https://1.1.1.1/</a></p>',
    );
  });
}
