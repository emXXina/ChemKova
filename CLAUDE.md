# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project status

Pre-code: the repository contains only this file and Claude Code settings. No Flutter project has been scaffolded, so there are no build, lint, or test commands yet. Add them here, along with an architecture section, once they exist.

Keep this file up to date as decisions are made and the project changes.

## What Covalence is

Covalence is a chemical structure drawing app, planned as an alternative to ChemSketch for a university chemistry faculty. ChemSketch is being integrated into ChemDraw and becoming very expensive.

Name: "Covalence"
Motivation for the name: "Ein Programm für die Chemie, das wir miteinander teilen, um besser arbeiten zu können."

## Product requirements

- **Workflow first:** keep most of ChemSketch's features, but prioritise a seamless, easy-to-use workflow. Users should be able to start drawing right away.
- **Keyboard shortcuts:** these speed up the workflow but stay optional, so everything must also work without them.
- **Export formats:** PDF, vector graphics, PNG, JPG, and SMILES (for use from Python).
- **Platforms:** all devices eventually, using a single Flutter (Dart) codebase. Windows comes first.
- **Touch support:** comes later, but design for it now. Don't make hover or right-click the only way to do something, and keep tool logic independent of the input device.
- **Drawing style:** use the American Chemical Society (ACS) style for chemical structures. These starting values are the widely used ACS Document 1996 settings, noted from memory, so verify them against an authoritative source before implementing: bond length 14.4 pt, line width 0.6 pt, bold width 2 pt, bond spacing 18% of bond length, hash spacing 2.5 pt, margin width 1.6 pt, chain angle 120°, and Arial or Helvetica labels at 10 pt.

## Code style

- **Comments:** don't write comments for obvious things. Assume the reader can read code, and only explain what it can't show, such as a non-obvious reason, a format quirk, or a chemistry rule.

## Business model

Covalence is a personal project, and the user owns the code. The potential revenue sources are feature sponsoring, service and support contracts, and dual licensing. No license has been chosen yet.

## Dependency and licensing rules

- **Shipped dependencies:** MIT, BSD, and Apache 2.0 packages can be added without asking. Confirm the license first, including for packages they depend on, and list each one under "Approved dependencies" below.
- **Any other license:** check with the user first, including LGPL, MPL, GPL, AGPL, and unclear or missing licenses.
- **Development-only tools:** tools that don't ship with the app, such as RDKit for tests, don't count as shipped dependencies. Keep them out of the app and its distributed builds.
- **Outside code:** check with the user before accepting any, because dual licensing requires the right to relicense all of the code.

### Approved dependencies

None yet.
