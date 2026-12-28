import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:ziggle/app/app.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_splash_page.dart';
import 'package:ziggle/app/modules/user/domain/repositories/language_setting_repository.dart';
import 'package:ziggle/app/values/fonts.dart';
import 'package:ziggle/app_bloc_observer.dart';
import 'package:ziggle/firebase_options.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';
import 'package:ziggle/hive/hive_registrar.g.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  _initBloc();
  _initCrashlytics();
  await dotenv.load();
  await _initHive();
  await configureDependencies();
  if (UiMode.useV5) {
    await V5SplashPage.preload();
  }
  await _initLocale();
  _initFont();
  runApp(TranslationProvider(child: const App()));
}

void _initCrashlytics() {
  if (kReleaseMode) {
    FlutterError.onError = (errorDetails) {
      FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  }
}

Future<void> _initHive() async {
  await Hive.initFlutter();
  Hive.registerAdapters();
}

Future<void> _initLocale() async {
  final saved = await sl<LanguageSettingRepository>().getLanguage();
  final locale = saved != null
      ? AppLocale.values.byName(saved.name)
      : await LocaleSettings.useDeviceLocale();
  LocaleSettings.setPluralResolver(
    locale: AppLocale.ko,
    cardinalResolver: (n, {few, many, one, other, two, zero}) =>
        other ?? n.toString(),
    ordinalResolver: (n, {few, many, one, other, two, zero}) =>
        other ?? n.toString(),
  );
  LocaleSettings.setLocale(locale);
  await initializeDateFormatting();
  Intl.defaultLocale = locale.languageCode;
}

void _initBloc() {
  if (kDebugMode) {
    Bloc.observer = AppBlocObserver();
  }
}

void _initFont() {
  Pretendard.register();
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString(Assets.fonts.bithumbGothic.ofl);
    yield LicenseEntryWithLineBreaks(['Bithumb Gothic'], license);
  });
}
