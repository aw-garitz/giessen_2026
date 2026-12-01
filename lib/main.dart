import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'admin_desktop_screen.dart';
import 'mobil/mobile_main_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Supabase.initialize(
      url: 'https://sekahpqggcbvmhhxxtjg.supabase.co',
      anonKey: 'sb_publishable_lIOp5PSekv5aaouBj6U8Ng_vxyEFneS',
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );
  } catch (e) {
    debugPrint("Initialisierungsfehler: $e");
  }
  runApp(const GiessenApp());
}

class GiessenApp extends StatelessWidget {
  const GiessenApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gieß-Logistik Bad Kissingen',
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('de', 'DE')],
      locale: const Locale('de', 'DE'),
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32)),
        useMaterial3: true,
      ),
      debugShowCheckedModeBanner: false,
      home: kIsWeb
          ? const AdminDesktopScreen(userName: 'Benutzer')
          : const MobileMainView(userName: 'Benutzer'),
    );
  }
}