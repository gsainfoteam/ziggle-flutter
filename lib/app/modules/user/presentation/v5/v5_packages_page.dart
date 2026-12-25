import 'package:auto_route/auto_route.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_lottie.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_menu.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

@RoutePage()
class V5PackagesPage extends StatefulWidget {
  const V5PackagesPage({super.key}) : loadLicenses = null;

  @visibleForTesting
  const V5PackagesPage.forTesting({super.key, this.loadLicenses});

  final Future<List<MapEntry<String, List<LicenseParagraph>>>> Function()?
  loadLicenses;

  @override
  State<V5PackagesPage> createState() => _V5PackagesPageState();
}

class _V5PackagesPageState extends State<V5PackagesPage> {
  late Future<List<MapEntry<String, List<LicenseParagraph>>>> _licenses =
      _load();

  Future<List<MapEntry<String, List<LicenseParagraph>>>> _load() =>
      widget.loadLicenses?.call() ??
      LicenseRegistry.licenses
          .fold(<String, List<LicenseParagraph>>{}, (previous, element) {
            if (element.packages.isEmpty) return previous;
            for (final package in element.packages) {
              previous
                  .putIfAbsent(package, () => <LicenseParagraph>[])
                  .addAll(element.paragraphs);
            }
            return previous;
          })
          .then(
            (value) => value.entries.sortedBy((a) => a.key.toLowerCase()),
          );

  void _retry() {
    setState(() {
      _licenses = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = context.t.user.setting.information.openSourceLicense;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: V5.gray50,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Nav(title: title),
            Expanded(
              child: FutureBuilder(
                future: _licenses,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: V5LoadingIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 12,
                          children: [
                            Text(
                              context.t.v5.licensesLoadFailed,
                              textAlign: TextAlign.center,
                              style: V5.label14.copyWith(color: V5.gray600),
                            ),
                            TextButton(
                              onPressed: _retry,
                              child: Text(context.t.v5.retry),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  final data = snapshot.data;
                  if (data == null || data.isEmpty) {
                    return Center(
                      child: Text(
                        context.t.v5.licensesEmpty,
                        style: V5.label14.copyWith(color: V5.gray500),
                      ),
                    );
                  }
                  return Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      MediaQuery.paddingOf(context).bottom + 16,
                    ),
                    child: Container(
                      decoration: V5.card,
                      clipBehavior: Clip.antiAlias,
                      child: Material(
                        type: MaterialType.transparency,
                        child: ListView.separated(
                          padding: EdgeInsets.zero,
                          itemCount: data.length,
                          separatorBuilder: (_, _) => const Divider(
                            height: 1,
                            thickness: 1,
                            indent: 16,
                            endIndent: 16,
                            color: V5.gray200,
                          ),
                          itemBuilder: (context, index) {
                            final item = data[index];
                            return V5MenuRow(
                              title: item.key,
                              trailing: const V5Chevron(),
                              onTap: () => V5PackageLicensesRoute(
                                package: item.key,
                                licenses: item.value,
                              ).push(context),
                            );
                          },
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Nav extends StatelessWidget {
  const _Nav({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: 50,
        child: Padding(
          padding: const EdgeInsets.only(left: 12, right: 16),
          child: Row(
            children: [
              SizedBox(
                width: 100,
                child: Semantics(
                  identifier: 'back',
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      AnalyticsRepository.click(
                        const AnalyticsEvent.back(
                          PageSource.settingInformationLicense,
                        ),
                      );
                      context.maybePop();
                    },
                    child: Row(
                      children: [
                        Assets.icons.v5.back.svg(width: 24, height: 24),
                        Flexible(
                          child: Text(
                            context.t.user.setting.title,
                            style: V5.label14,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  title,
                  style: V5.nav17,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 100),
            ],
          ),
        ),
      ),
    );
  }
}
