// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

/// The LaTeX command for a Greek letter that ends at [end] in [text], such
/// as \alpha, with where its backslash is and the letter it stands for, α;
/// or null when none ends there. No letter's name starts another's, so the
/// command can be written as soon as its name is complete.
({int start, String letter})? greekCommandBefore(String text, int end) {
  if (end < 2) return null;
  final start = text.lastIndexOf(r'\', end - 2);
  if (start < 0) return null;
  final letter = greekLetters[text.substring(start + 1, end)];
  return letter == null ? null : (start: start, letter: letter);
}

/// The Greek letters LaTeX's commands name, without the backslash, such as
/// alpha for α or Delta for Δ. LaTeX has no commands for the capitals that
/// look like Latin letters, such as A for Alpha.
///
/// LaTeX draws \epsilon and \phi in other shapes than \varepsilon and
/// \varphi, a distinction of math fonts: text fonts such as Arial draw the
/// Greek letters ε and φ in the shapes chemists write, so both get those.
const greekLetters = {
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
};
