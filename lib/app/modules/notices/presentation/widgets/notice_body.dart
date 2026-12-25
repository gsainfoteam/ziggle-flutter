import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/route_entrance.dart';
import 'package:ziggle/app/modules/notices/presentation/functions/linkify_html.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/notice_image_viewer.dart';
import 'package:ziggle/app/values/palette.dart';

class NoticeBody extends StatefulWidget {
  const NoticeBody({
    super.key,
    required this.body,
    this.placeholderBuilder,
    @visibleForTesting this.webViewBuilder,
  });

  final String body;
  final Widget Function(bool animate)? placeholderBuilder;
  final Widget Function(
    ValueChanged<double> onResize,
    ValueChanged<Future<void> Function(String)> onDocumentReady,
  )?
  webViewBuilder;

  @override
  State<NoticeBody> createState() => _NoticeBodyState();
}

class _NoticeBodyState extends State<NoticeBody> {
  double _height = 1;
  bool _loaded = false;
  bool _skeletonDismissed = false;
  Future<void> Function(String)? _writeHtml;
  bool _pendingBodyUpdate = false;

  /// The WebView is created only after the page has finished sliding in.
  /// Creating it starts a WKWebView on the platform thread (which runs Dart
  /// too), and a platform view on screen makes Flutter composite every frame
  /// around it, so both would make the route transition stutter. The body
  /// starts 1 pt tall until it has loaded anyway, so nothing visible is lost.
  bool _showWebView = false;
  Animation<double>? _entrance;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_showWebView || _entrance != null) return;
    final entrance = RouteEntrance.of(context);
    if (entrance == null || entrance.status == AnimationStatus.completed) {
      _showWebView = true;
      return;
    }
    _entrance = entrance..addStatusListener(_onEntranceStatus);
  }

  void _onEntranceStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _entrance?.removeStatusListener(_onEntranceStatus);
    if (mounted) setState(() => _showWebView = true);
  }

  @override
  void dispose() {
    _entrance?.removeStatusListener(_onEntranceStatus);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant NoticeBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 상세 API 응답, 반응 변경 등으로 부모가 다시 빌드될 때마다 본문을 다시 쓰면
    // WebView가 레이아웃과 이미지 로딩을 처음부터 다시 한다. 상세 화면으로
    // 전환되는 도중에 이 작업이 겹치면 애니메이션이 끊기므로, 본문이 실제로
    // 바뀐 경우에만 갱신한다.
    if (oldWidget.body == widget.body) return;
    final writeHtml = _writeHtml;
    if (writeHtml == null) {
      _pendingBodyUpdate = _showWebView;
    } else {
      unawaited(writeHtml(_body));
    }
  }

  void _onDocumentReady(Future<void> Function(String) writeHtml) {
    if (!mounted) return;
    _writeHtml = writeHtml;
    if (_pendingBodyUpdate) {
      _pendingBodyUpdate = false;
      unawaited(writeHtml(_body));
    }
  }

  void _handleResize(double height) {
    if (!mounted || height <= 0) return;
    // 높이가 그대로면 Flutter 레이아웃을 다시 하지 않는다.
    if (!_loaded || (height - _height).abs() >= 0.5) {
      setState(() {
        _loaded = true;
        _height = height;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_showWebView) {
      if (widget.placeholderBuilder case final builder?) {
        return builder(false);
      }
      return SizedBox(height: _height);
    }
    final webView = SizedBox(
      height: _height,
      child: widget.webViewBuilder != null
          ? widget.webViewBuilder!(_handleResize, _onDocumentReady)
          : InAppWebView(
        initialSettings: InAppWebViewSettings(
          supportZoom: false,
          disableVerticalScroll: true,
          disableHorizontalScroll: true,
          builtInZoomControls: false,
        ),
        shouldOverrideUrlLoading: (controller, navigationAction) async {
          if (navigationAction.request.url.toString() == 'about:blank') {
            return NavigationActionPolicy.ALLOW;
          }
          final uri = navigationAction.request.url;
          if (uri != null) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          }
          return NavigationActionPolicy.CANCEL;
        },
        onWebViewCreated: (controller) async {
          controller.addJavaScriptHandler(
            handlerName: 'Resize',
            callback: (arguments) {
              if (arguments.isEmpty) return;
              _handleResize((arguments.first as num).toDouble());
            },
          );
          controller.addJavaScriptHandler(
            handlerName: 'ImageTap',
            callback: (arguments) {
              if (!mounted) return;
              final src = arguments.first as String;
              NoticeImageViewer.show(
                context,
                images: [CachedNetworkImageProvider(src)],
              );
            },
          );
        },
        onLoadStop: (controller, _) {
          _onDocumentReady((html) async {
            await controller.callAsyncJavaScript(
              functionBody:
                  '''
                content.innerHTML = ${jsonEncode(html)};
                window.__ziggleReportHeight?.();
              ''',
            );
          });
          controller.evaluateJavascript(
            source: 'window.__ziggleReportHeight?.();',
          );
        },
        initialUserScripts: UnmodifiableListView([
          UserScript(
            source: '''
              const reportHeight = () => {
                const height = Math.ceil(
                  Math.max(content.offsetHeight, content.scrollHeight),
                );
                if (height > 0) {
                  window.flutter_inappwebview.callHandler('Resize', height);
                }
              };
              window.__ziggleReportHeight = reportHeight;

              const resizeObserver = new ResizeObserver(reportHeight);
              resizeObserver.observe(content);

              const bindImages = () => {
                for (const img of content.querySelectorAll('img')) {
                  if (!img.complete) {
                    img.addEventListener('load', reportHeight, { once: true });
                    img.addEventListener('error', reportHeight, { once: true });
                  }
                }
              };
              bindImages();
              const mutationObserver = new MutationObserver(() => {
                bindImages();
                reportHeight();
              });
              mutationObserver.observe(content, {
                childList: true,
                subtree: true,
              });
              window.addEventListener('load', reportHeight);
              document.fonts?.ready?.then(reportHeight);
              reportHeight();

              // 본문 이미지를 탭하면 앱의 전체 화면 뷰어로 연다. 링크로 감싼
              // 이미지는 링크를 그대로 따른다.
              content.addEventListener('click', (event) => {
                const img = event.target.closest('img');
                if (!img || img.closest('a')) return;
                const src = img.currentSrc || img.src;
                if (!/^https?:/.test(src)) return;
                event.preventDefault();
                window.flutter_inappwebview.callHandler('ImageTap', src);
              });
            ''',
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
          ),
        ]),
        initialData: InAppWebViewInitialData(
          data:
              '''
            <!DOCTYPE html>
            <html>
              <head>
                <meta name="viewport" content="width=device-width, initial-scale=1.0">
                <style>
                  body {
                    margin: 0;
                    padding: 0;
                    font-family: sans-serif;
                    font-size: 1rem;
                    line-height: 1.5;
                    font-weight: 400;
                  }
                  #content {
                    overflow-x: hidden;
                    overflow-y: auto;
                    overflow-wrap: anywhere;
                  }
                  #content *[style*="width"] {
                    width: auto !important;
                    word-break: break-all;
                  }
                  p {
                    margin-top: 1rem;
                    margin-bottom: 1rem;
                  }
                  a {
                    color: ${Palette.grayText.css};
                  }
                  img {
                    max-width: 100%;
                    height: auto;
                  }
                </style>
              </head>
              <body>
                <div id="content">
                  $_body
                </div>
              </body>
            </html>
          ''',
        ),
      ),
    );
    if (widget.placeholderBuilder case final builder?) {
      // Keep the Stack structure constant so InAppWebView stays mounted at
      // index 0 while the skeleton fades out; unwrapping Stack disposes the
      // PlatformView and recreates it without its JS Resize handler.
      return Stack(
        children: [
          webView,
          if (!_skeletonDismissed)
            IgnorePointer(
              ignoring: _loaded,
              child: AnimatedOpacity(
                opacity: _loaded ? 0 : 1,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                onEnd: () {
                  if (_loaded && mounted) {
                    setState(() => _skeletonDismissed = true);
                  }
                },
                child: ColoredBox(
                  color: Palette.white,
                  child: builder(!_loaded),
                ),
              ),
            ),
        ],
      );
    }
    return webView;
  }

  String get _body =>
      linkifyHtml(widget.body.replaceAll('src="//', 'src="https://'));
}
