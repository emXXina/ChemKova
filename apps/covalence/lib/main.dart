import 'dart:io';

import 'package:flutter/material.dart';

import 'src/editor/session.dart';
import 'src/ui/editor_screen.dart';
import 'src/ui/session_store.dart';
import 'src/ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final folder = FileSessionStore.folderForCurrentUser();
  final store = folder == null ? null : await FileSessionStore.claim(folder);
  Session? session;
  String? restoreError;
  try {
    session = await store?.load();
  } on FormatException catch (error) {
    restoreError = 'Couldn\'t reopen the last drawing: ${error.message}';
  } on FileSystemException catch (error) {
    restoreError = 'Couldn\'t reopen the last drawing: ${error.message}';
  }
  runApp(
    CovalenceApp(
      session: session,
      sessionStore: store,
      restoreError: restoreError,
    ),
  );
}

class CovalenceApp extends StatelessWidget {
  const CovalenceApp({
    super.key,
    this.session,
    this.sessionStore,
    this.restoreError,
  });

  final Session? session;
  final SessionStore? sessionStore;
  final String? restoreError;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Covalence',
      debugShowCheckedModeBanner: false,
      theme: covalenceTheme,
      home: EditorScreen(
        session: session,
        sessionStore: sessionStore,
        restoreError: restoreError,
      ),
    );
  }
}
