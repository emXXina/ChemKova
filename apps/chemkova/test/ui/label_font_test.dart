// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova/src/ui/label_font.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names the commands that install Arial or Liberation Sans', () {
    const apt = (
      arial: 'sudo apt install ttf-mscorefonts-installer',
      liberation: 'sudo apt install fonts-liberation',
    );
    expect(
      fontInstallCommands('NAME="Ubuntu"\nID=ubuntu\nID_LIKE=debian\n'),
      apt,
    );
    expect(fontInstallCommands('ID=linuxmint\nID_LIKE="ubuntu debian"\n'), apt);
    expect(fontInstallCommands('ID="fedora"\n'), (
      arial: null,
      liberation: 'sudo dnf install liberation-sans-fonts',
    ));
    expect(fontInstallCommands('ID=manjaro\nID_LIKE=arch\n'), (
      arial: null,
      liberation: 'sudo pacman -S ttf-liberation',
    ));
    expect(fontInstallCommands('ID=gentoo\n'), isNull);
  });

  test('the warning says how to fix it', () {
    expect(
      labelFontMessage('ID=debian\n'),
      endsWith(
        'then restart ChemKova: sudo apt install ttf-mscorefonts-installer '
        'for Arial, or sudo apt install fonts-liberation for Liberation Sans.',
      ),
    );
    expect(
      labelFontMessage('ID=fedora\n'),
      contains(
        'restart ChemKova: sudo dnf install liberation-sans-fonts for '
        'Liberation Sans. This system doesn\'t offer Arial itself, because '
        'Microsoft\'s license',
      ),
    );
    expect(
      labelFontMessage('ID=gentoo\n'),
      contains(
        'then restart ChemKova. Many Linux systems don\'t offer Arial '
        'themselves',
      ),
    );
    expect(labelFontMessage(null), startsWith('Arial (or another font'));
    expect(
      labelFontMessage(null, windows: true),
      endsWith('Install Arial, then restart ChemKova.'),
    );
  });

  testWidgets('the test font has other widths than Arial', (tester) async {
    expect(checkLabelFont(), isNotNull);
  });
}
