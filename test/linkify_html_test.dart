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
}
