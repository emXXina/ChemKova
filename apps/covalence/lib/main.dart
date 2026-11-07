import 'package:flutter/material.dart';

import 'src/ui/editor_screen.dart';

void main() {
  runApp(const CovalenceApp());
}

class CovalenceApp extends StatelessWidget {
  const CovalenceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'Covalence',
      debugShowCheckedModeBanner: false,
      home: EditorScreen(),
    );
  }
}
