import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/offline_cache.dart';
import 'core/router.dart';
import 'core/theme.dart';
import 'core/user_data.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await OfflineCache.instance.init();
  await UserData.instance.init();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const ProviderScope(child: DealsCommunityApp()));
}

class DealsCommunityApp extends ConsumerWidget {
  const DealsCommunityApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'مجتمع التخفيضات والعروض',
      debugShowCheckedModeBanner: false,
      // عربي RTL أولاً، إنجليزي ثانوياً.
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: router,
      builder: (context, child) {
        // اتجاه RTL قسري للعربية.
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
