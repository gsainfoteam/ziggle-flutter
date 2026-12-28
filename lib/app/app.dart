import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:rxdart/rxdart.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart';
import 'package:ziggle/app/modules/core/presentation/bloc/link_bloc.dart';
import 'package:ziggle/app/modules/core/presentation/bloc/messaging_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/copy_link_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/share_cubit.dart';
import 'package:ziggle/app/modules/user/data/repositories/v5_survey_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/auth_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/developer_option_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/router.dart';
import 'package:ziggle/app/router_observer.dart';
import 'package:ziggle/app/values/palette.dart';
import 'package:ziggle/app/values/theme.dart';
import 'package:ziggle/gen/strings.g.dart';

final _appRouter = AppRouter();

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    V5Toast.rootNavigatorKey = _appRouter.navigatorKey;
    return AnnotatedRegion(
      value: const SystemUiOverlayStyle(
        systemNavigationBarColor: Palette.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: GestureDetector(
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.theme,
          routerConfig: _appRouter.config(
            navigatorObservers: () => [
              AutoRouteObserver(),
              sl<AppRouterObserver>(),
            ],
            reevaluateListenable: ReevaluateListenable.stream(
              MergeStream([sl<AuthBloc>().stream, sl<UserBloc>().stream]),
            ),
          ),
          locale: TranslationProvider.of(context).flutterLocale,
          supportedLocales: AppLocaleUtils.supportedLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) =>
              _Providers(child: child ?? const SizedBox.shrink()),
        ),
      ),
    );
  }
}

class _Providers extends StatefulWidget {
  const _Providers({required this.child});

  final Widget child;

  @override
  State<_Providers> createState() => _ProvidersState();
}

class _ProvidersState extends State<_Providers> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _recordV5Session();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _recordV5Session();
    }
  }

  void _recordV5Session() {
    final repo = sl.maybeGet<V5SurveyRepository>();
    if (repo == null) return;
    unawaited(repo.recordV5Session(useV5: UiMode.useV5));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          lazy: false,
          create: (_) => sl<AuthBloc>()..add(const AuthEvent.load()),
        ),
        BlocProvider(
          lazy: false,
          create: (_) => sl<UserBloc>()..add(const UserEvent.init()),
        ),
        BlocProvider(
          lazy: false,
          create: (_) => sl<MessagingBloc>()..add(const MessagingEvent.init()),
        ),
        BlocProvider(
          lazy: false,
          create: (_) => sl<LinkBloc>()..add(const LinkEvent.init()),
        ),
        BlocProvider(create: (_) => sl<ShareCubit>()),
        BlocProvider(create: (_) => sl<CopyLinkCubit>()),
        BlocProvider(
          create: (_) =>
              sl<DeveloperOptionBloc>()..add(const DeveloperOptionEvent.load()),
        ),
      ],
      child: MultiBlocListener(
        listeners: [
          BlocListener<AuthBloc, AuthState>(
            listener: (context, state) => state.whenOrNull(
              error: (message, statusCode) =>
                  context.showToast(message, statusCode: statusCode),
            ),
          ),
          BlocListener<UserBloc, UserState>(
            listenWhen: (previous, current) =>
                previous.isConsent != current.isConsent,
            listener: (context, state) => context.read<MessagingBloc>().add(
              const MessagingEvent.refresh(),
            ),
          ),
          BlocListener<LinkBloc, LinkState>(
            listener: (context, state) => state.mapOrNull(
              loaded: (s) => WidgetsBinding.instance.addPostFrameCallback((_) {
                _appRouter.openLink(s.link);
              }),
            ),
          ),
        ],
        child: widget.child,
      ),
    );
  }
}
