import 'chat/dictation_trial.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'chat/discuss_screens.dart';
import 'ui/appearance.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MerchantApp());
}

class MerchantApp extends StatelessWidget {
  const MerchantApp({super.key});
  @override
  Widget build(BuildContext context) => AppearanceHost(
    builder: (mode) => MaterialApp(
    title: 'متجري',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: matjariTheme(Brightness.light),
    darkTheme: matjariTheme(Brightness.dark),
    themeMode: mode,
    home: const bool.fromEnvironment('MATJARI_TRIAL') ? const DictationTrial() : const DiscussLogin(),
  ));
}

ThemeData matjariTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors = ColorScheme.fromSeed(seedColor: const Color(0xff00695c), brightness: brightness);
  final panel = dark ? colors.surfaceContainerLow : Colors.white;
  final line = dark ? colors.outlineVariant : const Color(0xffe2ece9);
  return ThemeData(
      useMaterial3: true, brightness: brightness, colorScheme: colors,
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)))),
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)))),
      navigationBarTheme: NavigationBarThemeData(
        height: 68, backgroundColor: panel, indicatorColor: dark ? colors.primaryContainer : const Color(0xffceefe5),
        elevation: 1),
      dialogTheme: const DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(24)))),
      bottomSheetTheme: const BottomSheetThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26)))),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      dividerTheme: DividerThemeData(color: line),
      cardTheme: CardThemeData(elevation: 0, color: panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(18)),
          side: BorderSide(color: line))),
      scaffoldBackgroundColor: dark ? colors.surface : const Color(0xfff6f8f7),
      inputDecorationTheme:  InputDecorationTheme(
        filled: true, fillColor: dark ? colors.surfaceContainerHigh : const Color(0xfff7faf9),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide(color: dark ? colors.outline : const Color(0xffcbded9))),
        border:OutlineInputBorder(borderRadius:BorderRadius.all(Radius.circular(14)))),
      appBarTheme: AppBarTheme(backgroundColor: dark ? colors.surfaceContainer : const Color(0xff103e42),
        foregroundColor: dark ? colors.onSurface : Colors.white));
}
