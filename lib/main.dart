import 'chat/dictation_trial.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'chat/discuss_screens.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MerchantApp());
}

class MerchantApp extends StatelessWidget {
  const MerchantApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'متجري',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(useMaterial3:true,
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)))),
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)))),
      navigationBarTheme: const NavigationBarThemeData(
        height: 68, backgroundColor: Colors.white, indicatorColor: Color(0xffceefe5),
        elevation: 1),
      dialogTheme: const DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(24)))),
      bottomSheetTheme: const BottomSheetThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26)))),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      dividerTheme: const DividerThemeData(color: Color(0xffe2ece9)),
      cardTheme: const CardThemeData(elevation: 0, color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(18)),
          side: BorderSide(color: Color(0xffe2ece9)))) ,
      colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xff00695c)),
      scaffoldBackgroundColor:const Color(0xfff6f8f7),
      inputDecorationTheme:const InputDecorationTheme(
        filled: true, fillColor: Color(0xfff7faf9),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide(color: Color(0xffcbded9))),
        border:OutlineInputBorder(borderRadius:BorderRadius.all(Radius.circular(14)))),
      appBarTheme:const AppBarTheme(backgroundColor:Color(0xff103e42),foregroundColor:Colors.white)),
    home: const bool.fromEnvironment('MATJARI_TRIAL') ? const DictationTrial() : const DiscussLogin(),
  );
}
