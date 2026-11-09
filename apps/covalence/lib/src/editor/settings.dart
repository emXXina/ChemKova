import 'dart:convert';

/// The version [Settings.encode] writes. [Settings.decode] must keep reading
/// every earlier version.
const settingsFormatVersion = 1;

/// Preferences shared by every Covalence window of a user, unlike the
/// session, which each window has for itself.
final class Settings {
  const Settings({this.askAboutUnsavedChangesWhenClosing = false});

  /// Covalence normally closes without asking, because it reopens with the
  /// unsaved changes. Some people would rather decide themselves, and some
  /// computers lose the session, such as lab PCs that wipe the user's
  /// profile at logout.
  final bool askAboutUnsavedChangesWhenClosing;

  Settings copyWith({bool? askAboutUnsavedChangesWhenClosing}) => Settings(
    askAboutUnsavedChangesWhenClosing:
        askAboutUnsavedChangesWhenClosing ??
        this.askAboutUnsavedChangesWhenClosing,
  );

  @override
  bool operator ==(Object other) =>
      other is Settings &&
      other.askAboutUnsavedChangesWhenClosing ==
          askAboutUnsavedChangesWhenClosing;

  @override
  int get hashCode => askAboutUnsavedChangesWhenClosing.hashCode;

  String encode() => jsonEncode({
    'format': 'covalence-settings',
    'version': settingsFormatVersion,
    'askAboutUnsavedChangesWhenClosing': askAboutUnsavedChangesWhenClosing,
  });

  /// Throws a [FormatException] if [text] isn't Covalence settings or was
  /// written by a newer version. A missing or damaged setting keeps its
  /// default, so one bad entry doesn't reset the others.
  static Settings decode(String text) {
    final Object? document;
    try {
      document = jsonDecode(text);
    } on FormatException {
      throw const FormatException('Not Covalence settings');
    }
    if (document is! Map<String, Object?> ||
        document['format'] != 'covalence-settings') {
      throw const FormatException('Not Covalence settings');
    }
    final version = document['version'];
    if (version is! int || version < 1) {
      throw FormatException('Unknown settings version $version');
    }
    if (version > settingsFormatVersion) {
      throw FormatException(
        'They need a newer version of Covalence (settings version $version)',
      );
    }
    const defaults = Settings();
    return Settings(
      askAboutUnsavedChangesWhenClosing:
          switch (document['askAboutUnsavedChangesWhenClosing']) {
            final bool value => value,
            _ => defaults.askAboutUnsavedChangesWhenClosing,
          },
    );
  }
}
