// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'settings.dart';

/// What the Presenting and Recording panel sets, for one window: two
/// windows can record different series, so a change in one never reaches
/// the other. The window's session keeps it.
final class RecordingSetup {
  const RecordingSetup({
    this.area = RecordingArea.window,
    this.captionLine = '',
    this.title = '',
    this.keys = PresentationKeysPlace.bottomLeft,
    this.halo = true,
    this.resolution = RecordingResolution.p1080,
    this.hideTemplates = false,
    this.endCard = true,
  });

  /// What windows kept before the panel, when these were settings shared by
  /// every window, read once for a session without its own. Keys None
  /// showed the halo alone, which is Keys Off with the halo on.
  factory RecordingSetup.fromSettings(Settings settings) => RecordingSetup(
    area: settings.recordingArea,
    keys: settings.presentationKeysPlace,
    resolution: settings.recordingResolution,
    endCard: settings.endCardOnShorts,
  );

  /// The window's shape while the setup applies, or a frame on the canvas,
  /// which leaves the window as it is.
  final RecordingArea area;

  /// The caption strip's line above the title, and its title; an empty
  /// title shows no caption.
  final String captionLine;
  final String title;

  /// Where the keys pressed show, or [PresentationKeysPlace.none] for
  /// none.
  final PresentationKeysPlace keys;

  /// Whether the pointer shows a halo, with a ring at each click.
  final bool halo;
  final RecordingResolution resolution;

  /// Whether the Templates panel is hidden while the setup applies, without
  /// changing the setting that hides it otherwise.
  final bool hideTemplates;

  /// Whether a video in a Short's shape ends on the end card.
  final bool endCard;

  bool get showsKeys => keys != PresentationKeysPlace.none;

  RecordingSetup copyWith({
    RecordingArea? area,
    String? captionLine,
    String? title,
    PresentationKeysPlace? keys,
    bool? halo,
    RecordingResolution? resolution,
    bool? hideTemplates,
    bool? endCard,
  }) => RecordingSetup(
    area: area ?? this.area,
    captionLine: captionLine ?? this.captionLine,
    title: title ?? this.title,
    keys: keys ?? this.keys,
    halo: halo ?? this.halo,
    resolution: resolution ?? this.resolution,
    hideTemplates: hideTemplates ?? this.hideTemplates,
    endCard: endCard ?? this.endCard,
  );

  Map<String, Object?> toJson() => {
    'area': area.name,
    if (captionLine.isNotEmpty) 'captionLine': captionLine,
    if (title.isNotEmpty) 'title': title,
    'keys': keys.name,
    'halo': halo,
    'resolution': resolution.shorterSide,
    'hideTemplates': hideTemplates,
    'endCard': endCard,
  };

  /// Each field that can't be read takes its default, so a damaged or newer
  /// setup never loses the drawing's session.
  static RecordingSetup fromJson(Object? json) {
    const defaults = RecordingSetup();
    if (json is! Map<String, Object?>) return defaults;
    T pick<T>(String key, T fallback) => switch (json[key]) {
      final T value => value,
      _ => fallback,
    };
    final shorterSide = json['resolution'];
    return RecordingSetup(
      area:
          RecordingArea.values.asNameMap()[json['area']] ?? defaults.area,
      captionLine: pick('captionLine', defaults.captionLine),
      title: pick('title', defaults.title),
      keys:
          PresentationKeysPlace.values.asNameMap()[json['keys']] ??
          defaults.keys,
      halo: pick('halo', defaults.halo),
      resolution: RecordingResolution.values.firstWhere(
        (resolution) => resolution.shorterSide == shorterSide,
        orElse: () => defaults.resolution,
      ),
      hideTemplates: pick('hideTemplates', defaults.hideTemplates),
      endCard: pick('endCard', defaults.endCard),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RecordingSetup &&
      other.area == area &&
      other.captionLine == captionLine &&
      other.title == title &&
      other.keys == keys &&
      other.halo == halo &&
      other.resolution == resolution &&
      other.hideTemplates == hideTemplates &&
      other.endCard == endCard;

  @override
  int get hashCode => Object.hash(
    area,
    captionLine,
    title,
    keys,
    halo,
    resolution,
    hideTemplates,
    endCard,
  );
}
