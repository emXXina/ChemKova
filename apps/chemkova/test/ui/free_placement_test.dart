// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:chemkova/main.dart';
import 'package:chemkova/src/editor/editor.dart';
import 'package:chemkova/src/editor/settings.dart';
import 'package:chemkova/src/ui/drawing_canvas.dart';
import 'package:chemkova/src/ui/settings_store.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Semantics;

final class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore([this.settings = const Settings()]);

  Settings settings;

  @override
  Future<Settings> load() async => settings;

  @override
  Future<void> save(Settings settings) async => this.settings = settings;
}

const shiftHint = 'Hold Shift to place freely';
const touchHint = 'Hold here to place freely';

const learned = Settings(
  freePlacementsWithShift: freeHintUses,
  freePlacementsWithTouch: freeHintUses,
);

Editor editorOf(WidgetTester tester) =>
    tester.widget<DrawingCanvas>(find.byType(DrawingCanvas)).editor;

/// Opens ChemKova and places a methane carbon at the canvas's centre.
Future<Offset> placeAtom(
  WidgetTester tester, [
  MemorySettingsStore? store,
]) async {
  final settings = store ?? MemorySettingsStore();
  await tester.pumpWidget(
    ChemKovaApp(settings: settings.settings, settingsStore: settings),
  );
  final centre = tester.getCenter(find.byType(DrawingCanvas));
  await tester.tapAt(centre);
  await tester.pump();
  return centre;
}

/// Presses [kind] at [from] and drags a bond out from there, leaving it
/// pressed.
Future<TestGesture> dragFrom(
  WidgetTester tester,
  Offset from, {
  PointerDeviceKind kind = PointerDeviceKind.mouse,
  Duration at = Duration.zero,
  Offset by = const Offset(60, -10),
}) async {
  final gesture = await tester.createGesture(kind: kind);
  if (kind == PointerDeviceKind.mouse) {
    await gesture.addPointer(location: from, timeStamp: at);
  }
  await gesture.down(from, timeStamp: at);
  await gesture.moveTo(
    from + by / 2,
    timeStamp: at + const Duration(milliseconds: 50),
  );
  await gesture.moveTo(
    from + by,
    timeStamp: at + const Duration(milliseconds: 100),
  );
  await tester.pump();
  return gesture;
}

Future<void> letGo(
  WidgetTester tester,
  TestGesture gesture, {
  Duration at = const Duration(milliseconds: 200),
  PointerDeviceKind kind = PointerDeviceKind.mouse,
}) async {
  await gesture.up(timeStamp: at);
  if (kind == PointerDeviceKind.mouse) await gesture.removePointer();
  await tester.pump();
}

void main() {
  testWidgets('a mouse drag names Shift until the drag ends', (tester) async {
    final atom = await placeAtom(tester);
    expect(find.text(shiftHint), findsNothing);

    final gesture = await dragFrom(tester, atom);
    expect(find.text(shiftHint), findsOneWidget);
    expect(find.text(touchHint), findsNothing);

    await letGo(tester, gesture);
    expect(find.text(shiftHint), findsNothing);
  });

  testWidgets('a rectangle selecting shows no hint, as it snaps nothing', (
    tester,
  ) async {
    final atom = await placeAtom(tester);

    final gesture = await dragFrom(tester, atom + const Offset(-150, 80));
    expect(find.text(shiftHint), findsNothing);
    await letGo(tester, gesture);
  });

  testWidgets('Shift held during a drag counts until the hint is learned', (
    tester,
  ) async {
    final store = MemorySettingsStore();
    final atom = await placeAtom(tester, store);

    for (var i = 0; i < freeHintUses; i++) {
      final gesture = await dragFrom(tester, atom);
      expect(find.text(shiftHint), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(editorOf(tester).snaps, isFalse);
      await letGo(tester, gesture);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }
    expect(store.settings.freePlacementsWithShift, freeHintUses);
    expect(store.settings.freePlacementsWithTouch, 0);

    // Far from where the undone drags started, so it isn't taken as trying
    // again.
    await tester.tapAt(atom + const Offset(-150, 80));
    await tester.pump();
    final mouse = await dragFrom(tester, atom + const Offset(-150, 80));
    expect(find.text(shiftHint), findsNothing);
    await letGo(tester, mouse);

    // Touch is learned apart.
    final finger = await dragFrom(
      tester,
      atom + const Offset(-150, 80),
      kind: PointerDeviceKind.touch,
    );
    expect(find.text(touchHint), findsOneWidget);
    await letGo(tester, finger, kind: PointerDeviceKind.touch);
  });

  for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.stylus]) {
    testWidgets('a drag by ${kind.name} offers the hint to hold', (
      tester,
    ) async {
      final store = MemorySettingsStore();
      final atom = await placeAtom(tester, store);

      final gesture = await dragFrom(tester, atom, kind: kind);
      expect(find.text(touchHint), findsOneWidget);
      expect(find.text(shiftHint), findsNothing);
      expect(editorOf(tester).snaps, isTrue);

      final thumb = await tester.startGesture(
        tester.getCenter(find.text(touchHint)),
      );
      await tester.pump();
      expect(editorOf(tester).snaps, isFalse);
      await thumb.up();
      await tester.pump();
      expect(editorOf(tester).snaps, isTrue);

      await letGo(tester, gesture, kind: kind);
      expect(store.settings.freePlacementsWithTouch, 1);
      expect(store.settings.freePlacementsWithShift, 0);
    });
  }

  testWidgets('a second finger on the canvas turns snapping off', (
    tester,
  ) async {
    final store = MemorySettingsStore(learned);
    final atom = await placeAtom(tester, store);

    final gesture = await dragFrom(
      tester,
      atom,
      kind: PointerDeviceKind.touch,
    );
    // Learned, the hint stays away, and the second finger still works.
    expect(find.text(touchHint), findsNothing);
    final bonds = editorOf(tester).molecule.bonds.length;

    final second = await tester.startGesture(atom + const Offset(-200, 100));
    await tester.pump();
    expect(editorOf(tester).snaps, isFalse);
    // Bond angle snapping off, the drawn end follows the finger.
    await gesture.moveTo(
      atom + const Offset(61, -7),
      timeStamp: const Duration(milliseconds: 150),
    );
    await tester.pump();
    await letGo(tester, gesture, kind: PointerDeviceKind.touch);
    await second.up();
    await tester.pump();

    final molecule = editorOf(tester).molecule;
    expect(molecule.bonds.length, bonds + 1);
    final [a, b] = molecule.atoms.values.map((atom) => atom.position).toList();
    final degrees = math.atan2(b.y - a.y, b.x - a.x) * 180 / math.pi;
    expect(degrees % 15, inInclusiveRange(1, 14));
    expect(editorOf(tester).snaps, isTrue);
  });

  testWidgets('lifting the second finger first turns snapping on again', (
    tester,
  ) async {
    final atom = await placeAtom(tester);
    final gesture = await dragFrom(
      tester,
      atom,
      kind: PointerDeviceKind.touch,
    );

    final second = await tester.startGesture(atom + const Offset(-200, 100));
    await tester.pump();
    expect(editorOf(tester).snaps, isFalse);
    await second.up();
    await tester.pump();
    expect(editorOf(tester).snaps, isTrue);

    await letGo(tester, gesture, kind: PointerDeviceKind.touch);
  });

  testWidgets('wobbling in one spot shows the hint even once learned', (
    tester,
  ) async {
    final atom = await placeAtom(tester, MemorySettingsStore(learned));
    final gesture = await dragFrom(tester, atom);
    expect(find.text(shiftHint), findsNothing);

    final spot = atom + const Offset(60, -10);
    var time = const Duration(milliseconds: 100);
    for (var i = 0; i < 20; i++) {
      time += const Duration(milliseconds: 100);
      await gesture.moveTo(
        spot + Offset(i.isEven ? 8 : -8, 0),
        timeStamp: time,
      );
    }
    await tester.pump();
    expect(find.text(shiftHint), findsOneWidget);

    await letGo(tester, gesture, at: time + const Duration(milliseconds: 50));
    expect(find.text(shiftHint), findsNothing);
  });

  testWidgets('a slow drag that keeps moving on shows no hint once learned', (
    tester,
  ) async {
    final atom = await placeAtom(tester, MemorySettingsStore(learned));
    final gesture = await dragFrom(tester, atom);

    var time = const Duration(milliseconds: 100);
    for (var i = 0; i < 20; i++) {
      time += const Duration(milliseconds: 100);
      await gesture.moveTo(
        atom + Offset(60.0 + 3 * i, -10),
        timeStamp: time,
      );
    }
    await tester.pump();
    expect(find.text(shiftHint), findsNothing);
    await letGo(tester, gesture, at: time + const Duration(milliseconds: 50));
  });

  testWidgets('dragging again what a drag undone moved shows the hint', (
    tester,
  ) async {
    final atom = await placeAtom(tester, MemorySettingsStore(learned));
    final first = await dragFrom(tester, atom);
    await letGo(tester, first);

    // Without undoing, a new drag from there is just a new drag.
    final again = await dragFrom(
      tester,
      atom,
      at: const Duration(seconds: 1),
      by: const Offset(-60, -10),
    );
    expect(find.text(shiftHint), findsNothing);
    await letGo(tester, again, at: const Duration(milliseconds: 1200));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(editorOf(tester).molecule.bonds, hasLength(1));

    final retry = await dragFrom(
      tester,
      atom,
      at: const Duration(seconds: 3),
      by: const Offset(-60, -10),
    );
    expect(find.text(shiftHint), findsOneWidget);
    await letGo(tester, retry, at: const Duration(milliseconds: 3200));
  });

  testWidgets('wobbling an arrow wider, as its snaps jump farther, shows it '
      'too', (tester) async {
    await tester.pumpWidget(
      ChemKovaApp(settings: learned, settingsStore: MemorySettingsStore(learned)),
    );
    final centre = tester.getCenter(find.byType(DrawingCanvas));
    await tester.tapAt(
      centre,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Reaction arrow (A)'));
    await tester.pump();
    expect(editorOf(tester).document.arrows, hasLength(1));

    final gesture = await dragFrom(
      tester,
      centre,
      kind: PointerDeviceKind.touch,
    );
    expect(find.text(touchHint), findsNothing);
    final spot = centre + const Offset(60, -10);
    var time = const Duration(milliseconds: 100);
    for (var i = 0; i < 20; i++) {
      time += const Duration(milliseconds: 100);
      await gesture.moveTo(
        spot + Offset(0, i.isEven ? 20 : -20),
        timeStamp: time,
      );
    }
    await tester.pump();
    expect(find.text(touchHint), findsOneWidget);
    await letGo(tester, gesture, kind: PointerDeviceKind.touch, at: time);
  });

  group('a ring dragged in from the Templates panel', () {
    final benzene = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == 'Benzene',
    );

    /// Drags benzene from the panel to the canvas's centre, leaving it
    /// pressed there.
    Future<TestGesture> dragBenzene(
      WidgetTester tester,
      PointerDeviceKind kind,
    ) async {
      final from = tester.getCenter(benzene);
      final to = tester.getCenter(find.byType(DrawingCanvas));
      final gesture = await tester.createGesture(kind: kind);
      if (kind == PointerDeviceKind.mouse) {
        await gesture.addPointer(location: from);
      }
      await gesture.down(from);
      for (var i = 1; i <= 10; i++) {
        await gesture.moveTo(
          Offset.lerp(from, to, i / 10)!,
          timeStamp: Duration(milliseconds: 50 * i),
        );
        await tester.pump();
      }
      return gesture;
    }

    testWidgets('names Shift when dragged with the mouse', (tester) async {
      final store = MemorySettingsStore();
      await tester.pumpWidget(ChemKovaApp(settingsStore: store));
      final gesture = await dragBenzene(tester, PointerDeviceKind.mouse);
      expect(find.text(shiftHint), findsOneWidget);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(editorOf(tester).snaps, isFalse);
      await gesture.up();
      await gesture.removePointer();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();

      expect(find.text(shiftHint), findsNothing);
      expect(editorOf(tester).molecule.atoms, hasLength(6));
      expect(store.settings.freePlacementsWithShift, 1);
    });

    testWidgets('turns snapping off for a second finger, which places '
        'nothing', (tester) async {
      final store = MemorySettingsStore();
      await tester.pumpWidget(ChemKovaApp(settingsStore: store));
      final gesture = await dragBenzene(tester, PointerDeviceKind.touch);
      expect(find.text(touchHint), findsOneWidget);
      expect(editorOf(tester).snaps, isTrue);

      final canvas = tester.getRect(find.byType(DrawingCanvas));
      final second = await tester.startGesture(
        canvas.topLeft + const Offset(80, 80),
      );
      await tester.pump();
      expect(editorOf(tester).snaps, isFalse);

      await gesture.up();
      await tester.pump();
      await second.up();
      await tester.pump();

      expect(editorOf(tester).molecule.atoms, hasLength(6));
      expect(editorOf(tester).snaps, isTrue);
      expect(store.settings.freePlacementsWithTouch, 1);
    });

    testWidgets('can be placed freely by holding the hint', (tester) async {
      await tester.pumpWidget(ChemKovaApp(settingsStore: MemorySettingsStore()));
      final gesture = await dragBenzene(tester, PointerDeviceKind.touch);

      final thumb = await tester.startGesture(
        tester.getCenter(find.text(touchHint)),
      );
      await tester.pump();
      expect(editorOf(tester).snaps, isFalse);
      await thumb.up();
      await tester.pump();
      expect(editorOf(tester).snaps, isTrue);

      await gesture.up();
      await tester.pump();
    });
  });
}
