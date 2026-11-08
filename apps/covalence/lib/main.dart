import 'package:flutter/material.dart';

import 'src/ui/editor_screen.dart';
import 'src/ui/theme.dart';

void main() {
  runApp(const CovalenceApp());
}

class CovalenceApp extends StatelessWidget {
  const CovalenceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Covalence',
      debugShowCheckedModeBanner: false,
      theme: covalenceTheme,
      home: const EditorScreen(),
    );
  }
}
