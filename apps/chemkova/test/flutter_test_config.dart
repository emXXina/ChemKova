// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:chemkova/src/ui/recording/mp4_sink.dart';

/// Run before every test file: takes are saved the same way on every
/// system (see [debugCanWriteMp4]).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  debugCanWriteMp4 = true;
  await testMain();
}
