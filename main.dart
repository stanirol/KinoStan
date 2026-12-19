import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'ui/debug/ble_debug_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF101114),
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  runApp(const DomyosTrainerApp());
}

class DomyosTrainerApp extends StatelessWidget {
  const DomyosTrainerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Domyos Trainer',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFFC6F000),
            brightness: Brightness.dark,
            surface: const Color(0xFF191B1F),
          ),
          scaffoldBackgroundColor: const Color(0xFF101114),
          useMaterial3: true,
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF101114),
            foregroundColor: Colors.white,
            centerTitle: false,
          ),
        ),
        home: const BleDebugScreen(),
      );
}
