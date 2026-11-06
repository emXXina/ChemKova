# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project status

Pre-code: the repository has no commits and contains only `ideas.txt`, the original project brief. No Flutter project has been scaffolded, so there are no build, lint, or test commands yet. Add them here, along with an architecture section, once they exist.

## What Covalence is

Covalence is a chemical structure drawing app, planned as an alternative to ChemSketch for a university chemistry faculty. ChemSketch is being integrated into ChemDraw and becoming very expensive.

Name: "Covalence"
Motivation for the name: "Ein Programm für die Chemie, das wir miteinander teilen, um besser arbeiten zu können."

## Product requirements

- **Workflow first:** keep most of ChemSketch's features, but prioritise a seamless, easy-to-use workflow. Users should be able to start drawing right away.
- **Keyboard shortcuts:** these speed up the workflow but stay optional, so everything must also work without them.
- **Export formats:** PDF, vector graphics, PNG, JPG, and SMILES (for use from Python).
- **Platforms:** all devices, using a single Flutter (Dart) codebase.

## Business model

The potential revenue sources are feature sponsoring, service and support contracts, and dual licensing. No license has been chosen yet. Check with the user before adding dependencies or accepting outside code that could limit dual licensing.
