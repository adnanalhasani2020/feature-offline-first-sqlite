import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'chat/discuss_screens.dart';

void main() => runApp(const MerchantApp());

class MerchantApp extends StatelessWidget {
  const MerchantApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'متجري للتاجر',
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(useMaterial3:true,
      colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xff00695c)),
      scaffoldBackgroundColor:const Color(0xfff6f8f7),
      inputDecorationTheme:const InputDecorationTheme(
        border:OutlineInputBorder(borderRadius:BorderRadius.all(Radius.circular(14)))),
      appBarTheme:const AppBarTheme(backgroundColor:Color(0xff103e42),foregroundColor:Colors.white)),
    home: const DiscussLogin(),
  );
}
