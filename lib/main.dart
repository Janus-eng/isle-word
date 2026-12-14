import 'package:flutter/material.dart';

import 'services/app_runtime.dart';
import 'screens/home_screen.dart';
import 'theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppRuntime.instance.boot();
  runApp(const IsleWordApp());
}

class IsleWordApp extends StatelessWidget {
  const IsleWordApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '孤岛单词 IsleWord',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const HomeScreen(),
    );
  }
}
