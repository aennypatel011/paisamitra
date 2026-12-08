import 'package:flutter/material.dart';
import 'screens.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PaisaMitraApp());
}

class PaisaMitraApp extends StatelessWidget {
  const PaisaMitraApp({super.key});

  ThemeData _theme(Brightness b) => ThemeData(
        useMaterial3: true,
        brightness: b,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF101828),
          secondary: const Color(0xFF16A34A),
          brightness: b,
        ),
        scaffoldBackgroundColor:
            b == Brightness.light ? const Color(0xFFF8FAFC) : null,
      );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PaisaMitra',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: ThemeMode.system,
      home: const HomeShell(),
    );
  }
}
