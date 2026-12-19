// SPDX-FileCopyrightText: 2026 M. Pauline Peters
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:chemkova_core/chemkova_core.dart';

import 'acs_style.dart';

// Molecules use molfile coordinates, with y pointing up, so molfiles and the
// wedge-based stereo analysis work on them unchanged. Drawings use page
// coordinates in points, with y pointing down as in SVG and PDF.

/// RDKit and many molfiles draw bonds this long.
const double modelBondLength = 1.5;

const double _pointsPerModelUnit = AcsStyle.bondLength / modelBondLength;

Point2 modelToPage(Point2 model) =>
    Point2(model.x * _pointsPerModelUnit, -model.y * _pointsPerModelUnit);

Point2 pageToModel(Point2 page) =>
    Point2(page.x / _pointsPerModelUnit, -page.y / _pointsPerModelUnit);

/// A move by [shift] on the page as the move it is in a molecule.
Point2 pageShiftToModel(Point2 shift) =>
    Point2(shift.x / _pointsPerModelUnit, -shift.y / _pointsPerModelUnit);
