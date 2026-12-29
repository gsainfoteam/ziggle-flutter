import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_skeleton.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_time_ago.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/platform_view_stretch_scroll_behavior.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_pressable.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_content_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_document_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/language_toggle.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/notice_body.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/notice_image_viewer.dart';
import 'package:ziggle/app/modules/user/data/repositories/v5_survey_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_additional_notices.dart';
import 'v5_author_menu.dart';
import 'v5_category_tag.dart';
import 'v5_detail_actions.dart';
import 'v5_pinned_deadline.dart';
import 'v5_promo_banner.dart';

class V5DetailPage extends StatefulWidget {
  const V5DetailPage({super.key});

  @override
  State<V5DetailPage> createState() => _V5DetailPageState();
}

class _V5DetailPageState extends State<V5DetailPage>
    with AutoRouteAwareStateMixin<V5DetailPage> {
  final _contentKey = GlobalKey<_V5DetailContentState>();
  int? _recordedDetailId;

  @override
  void initState() {
    super.initState();
    _recordDetailIfNeeded(context.read<NoticeBloc>().state.entity);
  }

  @override
  void didPush() => _track();

  @override
  void didPopNext() {
    _track();
    _contentKey.currentState?.resetLanguage();
  }

  void _track() {
    final notice = context.read<NoticeBloc>().state.entity;
    if (notice != null) {
      AnalyticsRepository.pageView(AnalyticsEvent.notice(notice.id));
      _recordDetailIfNeeded(notice);
    }
  }

  void _recordDetailIfNeeded(NoticeEntity? notice) {
    if (notice == null || _recordedDetailId == notice.id) return;
    _recordedDetailId = notice.id;
    final repo = sl.maybeGet<V5SurveyRepository>();
    if (repo != null) {
      unawaited(repo.recordViewedDetail(notice.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = context.select((NoticeBloc bloc) => bloc.state.entity);
    final userId = context.select((UserBloc bloc) => bloc.state.user?.uuid);
    return BlocListener<NoticeBloc, NoticeState>(
      listenWhen: (previous, current) =>
          previous.entity?.id != current.entity?.id ||
          current.isDeleted ||
          (current.mapOrNull(error: (_) => true) ?? false),
      listener: (context, state) {
        _recordDetailIfNeeded(state.entity);
        if (state.isDeleted) {
          context.router.maybePop();
        } else if (state.mapOrNull(error: (_) => true) ?? false) {
          V5Haptics.error();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(
            children: [
              const _Nav(),
              if (notice != null)
                Expanded(
                  child: V5DetailContent(
                    key: _contentKey,
                    notice: notice,
                    isAuthor: userId == notice.author.uuid,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class V5DetailContent extends StatefulWidget {
  const V5DetailContent({
    super.key,
    required this.notice,
    this.isAuthor = false,
    this.preview = false,
    this.isDraftPreview = false,
    this.deadline,
    @visibleForTesting this.onLaunchUrl,
  });
  final NoticeEntity notice;
  final bool isAuthor;
  final bool preview;
  final bool isDraftPreview;
  final DateTime? deadline;
  final Future<bool> Function(String url)? onLaunchUrl;
  @override
  State<V5DetailContent> createState() => _V5DetailContentState();
}

class _V5DetailContentState extends State<V5DetailContent> {
  final _scroll = ScrollController();
  final _language = Language.getCurrentLanguage();
  late final V5PromoService? _promoService = widget.preview
      ? null
      : V5PromoBanner.nextService();
  final _localized = <Language, NoticeEntity>{};
  Language? _selected;
  ({Language language, Object token})? _pending;

  bool get _loading => _pending != null;

  @override
  void didUpdateWidget(V5DetailContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.notice;
    final notice = widget.notice;
    if (previous.id == notice.id &&
        mapEquals(previous.titles, notice.titles) &&
        mapEquals(previous.contents, notice.contents) &&
        listEquals(previous.langs, notice.langs) &&
        previous.deadline == notice.deadline &&
        listEquals(
          previous.additionalContents.map(_additionalContent).toList(),
          notice.additionalContents.map(_additionalContent).toList(),
        )) {
      return;
    }

    final language = _pending?.language ?? _selected;
    _localized.clear();
    _pending = null;
    if (previous.id == notice.id &&
        language != null &&
        notice.langs.contains(language)) {
      _selectLanguage(language);
    } else {
      _selected = null;
    }
  }

  static (int, Language, String, DateTime?, DateTime) _additionalContent(
    NoticeContentEntity entry,
  ) => (entry.id, entry.lang, entry.content, entry.deadline, entry.createdAt);

  void resetLanguage() {
    // Edits can change both the original and its translation.
    if (_localized.isNotEmpty || _selected != null || _loading) {
      setState(() {
        _localized.clear();
        _selected = null;
        _pending = null;
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _switchLanguage(bool english) {
    if (_loading) return;
    V5Haptics.selection();
    setState(() => _selectLanguage(english ? Language.en : Language.ko));
  }

  void _selectLanguage(Language language) {
    final notice = widget.notice;
    if (notice.contents.containsKey(language) ||
        _localized.containsKey(language)) {
      _selected = language;
    } else {
      final request = (language: language, token: Object());
      _pending = request;
      unawaited(_loadLanguage(notice.id, request));
    }
  }

  Future<void> _loadLanguage(
    int id,
    ({Language language, Object token}) request,
  ) async {
    try {
      final notice = await sl<NoticeRepository>().getNotice(
        id,
        lang: request.language,
      );
      if (!mounted || _pending != request) return;
      setState(() {
        _localized[request.language] = notice;
        _selected = request.language;
        _pending = null;
      });
    } catch (error) {
      if (!mounted || _pending != request) return;
      setState(() => _pending = null);
      context.showToast(error.toString(), statusCode: error.statusCode);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = widget.notice;
    final isAuthor = widget.isAuthor;
    final lang = _selected ?? _language;
    final text = _localized[lang] ?? notice;
    final images = notice.images;
    final deadline = widget.deadline ?? notice.currentDeadline;
    final langs = widget.preview ? notice.contents.keys : notice.langs;
    final bilingual =
        langs.contains(Language.en) && langs.contains(Language.ko);
    final summary = widget.preview ? null : notice.summary?.trim();
    return ScrollConfiguration(
      behavior: const PlatformViewStretchScrollBehavior(),
      child: NestedScrollView(
        controller: _scroll,
        headerSliverBuilder: (_, _) => [
          const SliverToBoxAdapter(child: SizedBox(height: 9)),
          if (deadline != null)
            V5PinnedDeadline(deadline: deadline, controller: _scroll),
        ],
        body: CustomScrollView(
          slivers: [
            _section(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Row(
                    spacing: 6,
                    children: [
                      Assets.icons.v5.detailAuthor.svg(),
                      Flexible(
                        child: Text(
                          notice.author.name,
                          style: V5.author18.copyWith(color: V5.gray600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  Text.rich(
                    widget.isDraftPreview
                        ? TextSpan(
                            text: context.t.v5.compose.justNow,
                            style: V5.label14Bold.copyWith(
                              height: 20 / 14,
                              color: V5.gray900,
                              letterSpacing: 0,
                            ),
                          )
                        : TextSpan(
                            style: V5.body14.copyWith(
                              height: 20 / 14,
                              color: V5.gray600,
                              letterSpacing: 0,
                            ),
                            children: [
                              TextSpan(
                                text: DateFormat(
                                  'yyyy.MM.dd. HH:mm',
                                ).format(notice.createdAt.toLocal()),
                              ),
                              const TextSpan(
                                text: ' · ',
                                style: TextStyle(color: V5.gray400),
                              ),
                              TextSpan(
                                text: v5TimeAgo(context, notice.createdAt),
                                style: V5.label14Bold.copyWith(
                                  height: 20 / 14,
                                  color: V5.gray900,
                                  letterSpacing: 0,
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
            if (isAuthor)
              _section(V5AuthorMenu(notice: notice), fullWidth: true),
            _section(
              Stack(
                children: [
                  Opacity(
                    opacity: _loading ? 0 : 1,
                    child: Semantics(
                      identifier: 'notice.detail.title',
                      child: Text(
                        text.titles[lang] ?? text.titles.current,
                        style: V5.title25,
                      ),
                    ),
                  ),
                  if (_loading)
                    const Positioned.fill(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: V5SkeletonBox(
                          width: 240,
                          height: 30,
                          radius: 8,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            _section(
              Wrap(
                spacing: 7,
                runSpacing: 7,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  V5CategoryTag(
                    notice: notice,
                    size: V5CategoryTagSize.large,
                  ),
                  for (final tag in notice.tags)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: V5.gray200),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Text(
                          '#$tag',
                          style: V5.label14.copyWith(
                            color: const Color(0xff575757),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (bilingual)
              _section(
                Align(
                  alignment: Alignment.centerLeft,
                  child: LanguageToggle(
                    value: lang == Language.en,
                    loading: _loading,
                    activeColor: V5.gray900,
                    inactiveColor: V5.gray500,
                    trackColor: V5.gray100,
                    onToggle: _switchLanguage,
                  ),
                ),
              ),
            if (summary != null && summary.isNotEmpty)
              _section(_V5DetailSummary(summary: summary)),
            if (images.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 9,
                ),
                sliver: SliverList.separated(
                  itemCount: images.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 18),
                  itemBuilder: (context, index) =>
                      _Photo(images: images, index: index),
                ),
              ),
            _section(
              Stack(
                children: [
                  IgnorePointer(
                    ignoring: _loading,
                    child: NoticeBody(
                      body:
                          _bodyStyle +
                          (text.contents[lang] ?? text.contents.current),
                      placeholderBuilder: widget.preview
                          ? null
                          : (animate) => V5DetailBodySkeleton(animate: animate),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: !_loading,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOut,
                        switchOutCurve: Curves.easeOut,
                        child: _loading
                            ? const ColoredBox(
                                key: ValueKey('language-loading-skeleton'),
                                color: Colors.white,
                                child: ClipRect(
                                  child: SingleChildScrollView(
                                    physics: NeverScrollableScrollPhysics(),
                                    child: V5DetailBodySkeleton(),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if ((notice.crawledUrl?.trim().isNotEmpty ?? false) ||
                notice.documents.isNotEmpty)
              _section(
                IgnorePointer(
                  ignoring: widget.preview,
                  child: _V5DetailAttachments(
                    crawledUrl: notice.crawledUrl?.trim().isNotEmpty == true
                        ? notice.crawledUrl!.trim()
                        : null,
                    documents: notice.documents,
                    onLaunchUrl: widget.onLaunchUrl,
                  ),
                ),
              ),
            _section(
              IgnorePointer(
                ignoring: widget.preview,
                child: V5DetailActions(notice: notice),
              ),
            ),
            V5AdditionalNotices(notice: text, language: lang),
            if (_promoService case final service?)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 9, 18, 18),
                sliver: SliverToBoxAdapter(
                  child: V5PromoBanner(
                    service: service,
                    noticeId: notice.id,
                    scrollController: _scroll,
                  ),
                ),
              )
            else
              const SliverToBoxAdapter(child: SizedBox(height: 9)),
          ],
        ),
      ),
    );
  }

  static Widget _section(Widget child, {bool fullWidth = false}) =>
      SliverPadding(
        padding: EdgeInsets.symmetric(
          horizontal: fullWidth ? 0 : 18,
          vertical: 9,
        ),
        sliver: SliverToBoxAdapter(child: child),
      );

  // Flutter's registered fonts are not available inside the platform WebView.
  static const _bodyStyle = '''
<style>
  @font-face {
    font-family: Pretendard;
    font-weight: 400;
    font-display: swap;
    src: local("Pretendard Regular"), url("https://cdn.jsdelivr.net/gh/orioncactus/pretendard@v1.3.9/packages/pretendard/dist/web/static/woff2/Pretendard-Regular.woff2") format("woff2");
  }
  #content {
    font: 400 18px/1.4 Pretendard, sans-serif;
    letter-spacing: -0.18px;
    color: #303030;
  }
</style>''';
}

class _Nav extends StatelessWidget {
  const _Nav();

  @override
  Widget build(BuildContext context) => Container(
    height: 44,
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: V5.gray300)),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        Center(
          child: Text(
            context.t.notice.detail.title,
            style: V5.nav17.copyWith(
              color: const Color(0xff1d1d1f),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Semantics(
            identifier: 'back',
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                AnalyticsRepository.click(
                  const AnalyticsEvent.back(PageSource.detail),
                );
                context.maybePop();
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Assets.icons.v5.back.svg(),
                  Text(context.t.notice.detail.back, style: V5.label16),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Photo extends StatelessWidget {
  const _Photo({required this.images, required this.index});
  final List<ImageProvider> images;
  final int index;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(10));
    return GestureDetector(
      onTap: () =>
          NoticeImageViewer.show(context, images: images, initialIndex: index),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: const BoxDecoration(
          borderRadius: radius,
          border: Border.fromBorderSide(BorderSide(color: V5.gray300)),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Hero(
            tag: NoticeImageHeroTag(images[index]),
            child: V5SkeletonImage(
              image: noticeImagePreview(context, images[index]),
              fit: BoxFit.cover,
              radius: 10,
              placeholderAspectRatio: 16 / 10,
            ),
          ),
        ),
      ),
    );
  }
}

class _V5DetailAttachments extends StatelessWidget {
  const _V5DetailAttachments({
    required this.crawledUrl,
    required this.documents,
    this.onLaunchUrl,
  });

  final String? crawledUrl;
  final List<NoticeDocumentEntity> documents;
  final Future<bool> Function(String url)? onLaunchUrl;

  static bool _isSupportedUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return false;
    final scheme = uri.scheme.toLowerCase();
    return scheme == 'http' || scheme == 'https';
  }

  Future<void> _openUrl(BuildContext context, String url) async {
    V5Haptics.selection();
    final target = url.trim();
    var opened = false;
    if (_isSupportedUrl(target)) {
      try {
        final launch =
            onLaunchUrl ??
            (value) => launchUrlString(
              value,
              mode: LaunchMode.externalApplication,
            );
        opened = await launch(target);
      } catch (_) {
        opened = false;
      }
    }
    if (!opened && context.mounted) {
      V5Toast.show(context, message: context.t.v5.linkOpenFailed);
    }
  }

  Future<void> _openDocument(
    BuildContext context,
    NoticeDocumentEntity doc,
  ) async {
    if (doc.isImage) {
      V5Haptics.selection();
      final target = doc.url.trim();
      if (!_isSupportedUrl(target)) {
        if (context.mounted) {
          V5Toast.show(context, message: context.t.v5.linkOpenFailed);
        }
        return;
      }
      await NoticeImageViewer.show(
        context,
        images: [CachedNetworkImageProvider(target)],
      );
      return;
    }
    await _openUrl(context, doc.url);
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.t.notice.detail;
    final viewOriginal = context.t.v5.viewOriginal;
    return Container(
      decoration: BoxDecoration(
        color: V5.gray50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: V5.gray200),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (crawledUrl case final url?)
            Semantics(
              identifier: 'notice.detail.crawledUrl',
              button: true,
              label: '$viewOriginal, ${labels.crawledUrl}',
              onTap: () => _openUrl(context, url),
              excludeSemantics: true,
              child: ZigglePressable(
                onPressed: () => _openUrl(context, url),
                behavior: HitTestBehavior.opaque,
                haptic: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Assets.icons.v5.link.svg(
                          width: 16,
                          height: 16,
                          colorFilter: const ColorFilter.mode(
                            V5.gray600,
                            BlendMode.srcIn,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          viewOriginal,
                          style: V5.label14.copyWith(
                            color: V5.gray900,
                            decoration: TextDecoration.underline,
                          ),
                          softWrap: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (crawledUrl != null && documents.isNotEmpty)
            const Divider(height: 1, thickness: 1, color: V5.gray200),
          if (documents.isNotEmpty) ...[
            Row(
              spacing: 6,
              children: [
                Assets.icons.paperclip.svg(
                  width: 14,
                  height: 14,
                  colorFilter: const ColorFilter.mode(
                    V5.gray500,
                    BlendMode.srcIn,
                  ),
                ),
                Expanded(
                  child: Text(
                    labels.documents,
                    style: V5.caption13.copyWith(color: V5.gray500),
                    softWrap: true,
                  ),
                ),
              ],
            ),
            for (final doc in documents)
              Semantics(
                button: true,
                label: '${labels.documents}: ${doc.name}',
                onTap: () => _openDocument(context, doc),
                excludeSemantics: true,
                child: ZigglePressable(
                  onPressed: () => _openDocument(context, doc),
                  behavior: HitTestBehavior.opaque,
                  haptic: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: (doc.isImage
                                  ? Assets.icons.v5.sharedPhoto
                                  : Assets.icons.paperclip)
                              .svg(
                                width: 15,
                                height: 15,
                                colorFilter: const ColorFilter.mode(
                                  V5.gray600,
                                  BlendMode.srcIn,
                                ),
                              ),
                        ),
                        Expanded(
                          child: Text(
                            doc.name,
                            style: V5.label14.copyWith(
                              color: V5.gray900,
                              decoration: TextDecoration.underline,
                            ),
                            softWrap: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _V5DetailSummary extends StatelessWidget {
  const _V5DetailSummary({required this.summary});

  final String summary;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: V5.gray50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: V5.gray200),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              spacing: 6,
              children: [
                Assets.icons.v5.stars.svg(width: 18, height: 18),
                Flexible(
                  child: Text(
                    context.t.notice.detail.summary,
                    style: V5.label14Bold.copyWith(color: V5.orange500),
                  ),
                ),
              ],
            ),
            Text(
              summary,
              style: V5.body15.copyWith(color: V5.gray900),
            ),
          ],
        ),
      ),
    );
  }
}
