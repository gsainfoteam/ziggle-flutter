import 'dart:math';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

@RoutePage()
class V5PackageLicensesPage extends StatelessWidget {
  const V5PackageLicensesPage({
    super.key,
    required this.package,
    required this.licenses,
  });

  final String package;
  final List<LicenseParagraph> licenses;

  @override
  Widget build(BuildContext context) {
    final bottomSafe = max(16.0, MediaQuery.paddingOf(context).bottom + 16);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: V5.gray50,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Nav(title: package),
            Expanded(
              child: Scrollbar(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, bottomSafe),
                  child: Container(
                    decoration: V5.card,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        for (final license in licenses)
                          Padding(
                            padding: EdgeInsetsDirectional.only(
                              start: 16.0 * max(license.indent, 0),
                            ),
                            child: Text(
                              license.text,
                              textAlign:
                                  license.indent ==
                                      LicenseParagraph.centeredIndent
                                  ? TextAlign.center
                                  : null,
                              style: V5.caption13.copyWith(
                                color: V5.gray900,
                                height: 1.6,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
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
                            context.t.common.back,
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
