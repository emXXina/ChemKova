// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

/// One line of what presentation mode shows: keys pressed together, letters
/// typed one after another, keys held during a click or drag, or what a
/// file dialog did.
final class KeyStroke {
  KeyStroke._(
    this.id,
    this.keys,
    this.updated, {
    this.typed,
    this.pointer,
    this.done,
    this.chosen,
  });

  /// What a dialog the window's picture doesn't show did, such as
  /// "Opened", with [chosen] what was chosen in it, such as
  /// "aspirin.chemkova".
  final String? done;
  final String? chosen;

  bool get isDone => done != null;

  final int id;

  /// Keys pressed together, such as Ctrl and Z; empty for typed letters.
  List<String> keys;

  /// Letters typed one right after another, such as the B and r of Br, as
  /// the canvas reads them as one label and a field as one word.
  String? typed;

  /// What the pointer did while [keys] were held, such as "drag".
  String? pointer;

  /// How often the same keys came one right after another, as for an arrow
  /// key nudging a selection.
  int count = 1;

  DateTime updated;

  /// Modifiers still held without another key, which become part of what
  /// comes next, as Ctrl becomes Ctrl+Z.
  bool open = false;

  /// Whether its keys are still down, its click or drag still going on, or
  /// its letters still being typed; it's greyed out once they aren't, so a
  /// Shift let go of doesn't look held for as long as it's shown.
  bool held = true;

  bool get isTyping => typed != null;
}

/// What presentation mode shows of the keys and the clicks with keys held,
/// the newest last. Without Flutter, so the grouping can be tested alone.
final class KeyLog {
  KeyLog({
    this.pause = const Duration(milliseconds: 1200),
    this.linger = const Duration(milliseconds: 2500),
    this.limit = 4,
  });

  /// The longest wait between keys that still belong together.
  final Duration pause;

  /// How long a stroke stays after its last change.
  final Duration linger;

  final int limit;

  final strokes = <KeyStroke>[];
  var _nextId = 0;

  KeyStroke? get _last => strokes.isEmpty ? null : strokes.last;

  bool _isRecent(KeyStroke stroke, DateTime at) =>
      at.difference(stroke.updated) <= pause;

  /// A modifier went down while no other key did, such as Shift pressed
  /// alone, which snaps or frees what's dragged; [held] are all held now.
  void modifierDown(List<String> held, DateTime at) {
    final last = _last;
    if (last != null && last.open) {
      last.keys = held;
      last.updated = at;
      return;
    }
    _add(KeyStroke._(_nextId++, held, at)..open = true);
  }

  /// A modifier went up. Once none is held, modifiers that were pressed
  /// alone stay shown for a while, as any other stroke.
  void modifierUp(List<String> held, DateTime at) {
    final last = _last;
    if (held.isEmpty && last != null && last.open) {
      last.open = false;
      last.updated = at;
    }
  }

  /// A printable character typed without Ctrl, Alt or the Windows key, with
  /// or without Shift, joining the letters typed just before.
  void typed(String character, DateTime at) {
    _dropOpenModifiers();
    final last = _last;
    if (last != null && last.isTyping && _isRecent(last, at)) {
      last.typed = last.typed! + character;
      last.updated = at;
      return;
    }
    _add(KeyStroke._(_nextId++, const [], at, typed: character));
  }

  /// Backspace, shown as ⌫ in the word typed just before, so a corrected
  /// typo reads as one line, and otherwise as its own key.
  void backspace(DateTime at) {
    final last = _last;
    if (last != null && last.isTyping && _isRecent(last, at)) {
      last.typed = '${last.typed!}⌫';
      last.updated = at;
      return;
    }
    pressed(const ['Backspace'], at);
  }

  /// What a native dialog did, such as a file dialog, which viewers of a
  /// recording don't see: [done] what, such as "Opened", and [chosen] the
  /// file or folder chosen.
  void dialogDone(String done, String chosen, DateTime at) {
    _dropOpenModifiers();
    _add(KeyStroke._(_nextId++, const [], at, done: done, chosen: chosen));
  }

  /// Keys pressed together, such as Ctrl, Shift and S, or Enter alone. The
  /// same keys again right after count up rather than repeat.
  void pressed(List<String> keys, DateTime at) {
    _dropOpenModifiers();
    final last = _last;
    if (last != null &&
        last.pointer == null &&
        !last.isTyping &&
        _sameKeys(last.keys, keys) &&
        _isRecent(last, at)) {
      last.count++;
      last.updated = at;
      return;
    }
    _add(KeyStroke._(_nextId++, keys, at));
  }

  /// A click, drag or scroll ([what]) while [held] were held, such as
  /// Shift + drag. A click that turns into a drag changes its stroke
  /// rather than adding one.
  void pointer(String what, List<String> held, DateTime at) {
    _dropOpenModifiers();
    final last = _last;
    if (last != null &&
        last.pointer != null &&
        _sameKeys(last.keys, held) &&
        _isRecent(last, at) &&
        (last.pointer == what ||
            (_becomes[last.pointer]?.contains(what) ?? false))) {
      last.pointer = what;
      last.updated = at;
      return;
    }
    _add(KeyStroke._(_nextId++, held, at, pointer: what));
  }

  /// Sets which strokes are [KeyStroke.held], with [down] the names of the
  /// keys down now and [pressing] whether a mouse button is. Returns whether
  /// any changed.
  bool settle(
    Set<String> down, {
    required bool pressing,
    required DateTime now,
  }) {
    KeyStroke? lastPointer;
    for (final stroke in strokes) {
      if (stroke.pointer != null) lastPointer = stroke;
    }
    var changed = false;
    for (final stroke in strokes) {
      final held = stroke.isTyping || stroke.isDone
          ? _isRecent(stroke, now)
          : stroke.pointer == null || stroke.pointer == 'scroll'
          ? stroke.keys.any(down.contains)
          : pressing &&
                identical(stroke, lastPointer) &&
                stroke.keys.every(down.contains);
      if (held != stroke.held) {
        stroke.held = held;
        changed = true;
      }
    }
    return changed;
  }

  /// When letters typed last stop being typed, or a dialog's line stops
  /// being new, for [settle], or null if none is due.
  DateTime? get nextSettle {
    DateTime? next;
    for (final stroke in strokes) {
      if (!(stroke.isTyping || stroke.isDone) || !stroke.held) continue;
      final at = stroke.updated.add(pause);
      if (next == null || at.isBefore(next)) next = at;
    }
    return next;
  }

  /// Takes out strokes shown longer than [linger] by [now].
  bool expire(DateTime now) {
    final before = strokes.length;
    strokes.removeWhere(
      (stroke) => !stroke.open && now.difference(stroke.updated) > linger,
    );
    return strokes.length != before;
  }

  /// When the next stroke is due to go, or null if none is.
  DateTime? get nextExpiry {
    DateTime? next;
    for (final stroke in strokes) {
      if (stroke.open) continue;
      final at = stroke.updated.add(linger);
      if (next == null || at.isBefore(next)) next = at;
    }
    return next;
  }

  /// Modifiers become part of the key, click or letter that follows, and
  /// Shift held for a capital isn't a stroke of its own.
  void _dropOpenModifiers() {
    final last = _last;
    if (last != null && last.open) strokes.removeLast();
  }

  void _add(KeyStroke stroke) {
    strokes.add(stroke);
    while (strokes.length > limit) {
      strokes.removeAt(0);
    }
  }

  /// What a click turns into when the pointer moves, a click held long
  /// enough to pick something up into a long drag.
  static const _becomes = {
    'click': {'drag', 'long drag'},
    'right-click': {'right-drag'},
    'middle-click': {'middle-drag'},
  };

  static bool _sameKeys(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
