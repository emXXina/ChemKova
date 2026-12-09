// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/build_info.dart';
import 'copyable_area.dart';

/// The Visual C++ runtime's terms, which `tool/build-windows-release.ps1`
/// puts beside `chemkova.exe` with the DLLs. Flutter's NOTICES can't hold
/// them, as the DLLs come from Visual Studio, not from a package.
const visualCppLicenseFile = 'visual-cpp-runtime-license.txt';

/// Material Icons' credit and CC BY 4.0 terms, which Flutter leaves out of
/// its NOTICES although the icon font ships with every build.
const materialIconsLicenseAsset = 'assets/licenses/material-icons-license.txt';

/// Adds licenses that Flutter doesn't collect to the Licenses page.
void registerExtraLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Material Icons',
    ], await rootBundle.loadString(materialIconsLicenseAsset));
  });
  if (!Platform.isWindows) return;
  final file = File(
    '${File(Platform.resolvedExecutable).parent.path}'
    '${Platform.pathSeparator}$visualCppLicenseFile',
  );
  LicenseRegistry.addLicense(() async* {
    if (!await file.exists()) return;
    yield LicenseEntryWithLineBreaks([
      'Visual C++ runtime',
    ], await file.readAsString());
  });
}

void showLicenses(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => CopyableArea(
      child: LicensePage(
        applicationName: 'ChemKova',
        applicationVersion: versionWithNote(debug: kDebugMode),
        applicationLegalese:
            '© 2026 M. Pauline Peters\n'
            'Licensed under the GNU General Public License, '
            'version 3 or later.',
      ),
    ),
  ),
);
