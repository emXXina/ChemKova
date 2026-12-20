// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

/// [text] with every command for a symbol in [latexSymbols] written as that
/// symbol, as \mu-Cl is μ-Cl. What comes after a name stays, so \DeltaG is
/// ΔG.
String withSymbolCommands(String text) {
  if (!text.contains(r'\')) return text;
  final written = StringBuffer();
  var i = 0;
  while (i < text.length) {
    if (text[i] == r'\') {
      final name = latexSymbols.keys
          .where((name) => text.startsWith(name, i + 1))
          .firstOrNull;
      if (name != null) {
        written.write(latexSymbols[name]);
        i += 1 + name.length;
        continue;
      }
    }
    written.write(text[i]);
    i++;
  }
  return written.toString();
}

/// The symbols LaTeX's commands name, without the backslash: the Greek
/// letters, such as alpha for α or Delta for Δ, and the daggers, ‡ marking
/// a transition state and its activation energy, as in ΔG‡. LaTeX has no
/// commands for the capitals that look like Latin letters, such as A for
/// Alpha. \ddag and \dag, LaTeX's shorter names for the daggers, are left
/// out, as each starts the longer one and would be written before it's
/// complete.
///
/// LaTeX draws \epsilon and \phi in other shapes than \varepsilon and
/// \varphi, a distinction of math fonts: text fonts such as Arial draw the
/// Greek letters ε and φ in the shapes chemists write, so both get those.
const latexSymbols = {
  'alpha': 'α',
  'beta': 'β',
  'gamma': 'γ',
  'delta': 'δ',
  'epsilon': 'ε',
  'varepsilon': 'ε',
  'zeta': 'ζ',
  'eta': 'η',
  'theta': 'θ',
  'vartheta': 'ϑ',
  'iota': 'ι',
  'kappa': 'κ',
  'lambda': 'λ',
  'mu': 'μ',
  'nu': 'ν',
  'xi': 'ξ',
  'pi': 'π',
  'varpi': 'ϖ',
  'rho': 'ρ',
  'varrho': 'ϱ',
  'sigma': 'σ',
  'varsigma': 'ς',
  'tau': 'τ',
  'upsilon': 'υ',
  'phi': 'φ',
  'varphi': 'φ',
  'chi': 'χ',
  'psi': 'ψ',
  'omega': 'ω',
  'Gamma': 'Γ',
  'Delta': 'Δ',
  'Theta': 'Θ',
  'Lambda': 'Λ',
  'Xi': 'Ξ',
  'Pi': 'Π',
  'Sigma': 'Σ',
  'Upsilon': 'Υ',
  'Phi': 'Φ',
  'Psi': 'Ψ',
  'Omega': 'Ω',
  'dagger': '†',
  'ddagger': '‡',
};
