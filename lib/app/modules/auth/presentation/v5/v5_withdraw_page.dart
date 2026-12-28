import 'dart:async';
import 'dart:math';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/auth_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

@RoutePage()
class V5WithdrawPage extends StatefulWidget {
  const V5WithdrawPage({super.key});

  @override
  State<V5WithdrawPage> createState() => _V5WithdrawPageState();
}

class _V5WithdrawPageState extends State<V5WithdrawPage> {
  bool _submitting = false;

  Future<void> _confirmWithdraw() async {
    if (_submitting) return;
    final t = context.t.user.withdraw;
    final confirmed = await V5Dialog(
      title: t.title,
      description: t.confirm,
      confirmLabel: t.actions.withdraw,
      danger: true,
    ).show(context);
    if (!confirmed || !mounted || _submitting) return;

    setState(() => _submitting = true);
    try {
      final router = context.router;
      final bloc = context.read<UserBloc>();
      final authBloc = context.read<AuthBloc>();
      final result = Completer<void>();
      bloc.add(UserEvent.withdraw(result: result));
      await result.future;
      authBloc.add(const AuthEvent.logout(source: PageSource.withdraw));
      // guard의 영향을 받기 위해 feed route로 이동
      router.replaceAll([FeedRoute()]);
    } catch (error) {
      V5Haptics.error();
      if (mounted) {
        context.showToast(
          context.t.v5.saveFailed,
          statusCode: error.statusCode,
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.user.withdraw;
    final bottomSafe = max(20.0, MediaQuery.paddingOf(context).bottom + 12);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: V5.gray50,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Nav(title: t.title),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Container(
                  decoration: V5.card,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: V5.orange50,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Assets.icons.v5.alertTriangle.svg(
                          width: 22,
                          height: 22,
                          colorFilter: const ColorFilter.mode(
                            V5.orange500,
                            BlendMode.srcIn,
                          ),
                        ),
                      ),
                      Text(t.title, style: V5.title20),
                      Text(
                        t.description,
                        style: V5.body15.copyWith(color: V5.gray600),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, bottomSafe),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: V5Button(
                      label: context.t.common.cancel,
                      style: V5ButtonStyle.outline,
                      size: V5ButtonSize.large,
                      onPressed: _submitting ? null : () => context.maybePop(),
                    ),
                  ),
                  Expanded(
                    child: V5Button(
                      label: t.actions.withdraw,
                      style: V5ButtonStyle.danger,
                      size: V5ButtonSize.large,
                      loading: _submitting,
                      onPressed: _confirmWithdraw,
                    ),
                  ),
                ],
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
                        const AnalyticsEvent.back(PageSource.withdraw),
                      );
                      context.maybePop();
                    },
                    child: Row(
                      children: [
                        Assets.icons.v5.back.svg(width: 24, height: 24),
                        Flexible(
                          child: Text(
                            context.t.user.myInfo,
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
