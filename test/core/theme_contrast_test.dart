import 'dart:math';

import 'package:clash_of_words/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

void main() {
  // WCAG 2.1 AA: 4.5:1 para texto normal (RNF-10).
  final pairs = <String, (Color, Color)>{
    'title on background top': (AppColors.textPrimary, AppColors.backgroundTop),
    'title on panel': (AppColors.textPrimary, AppColors.panel),
    'secondary text on panel': (AppColors.lavender, AppColors.panel),
    'secondary text on background top': (
      AppColors.lavender,
      AppColors.backgroundTop,
    ),
    'secondary text on input': (AppColors.lavender, AppColors.input),
    'orange on panel': (AppColors.orange, AppColors.panel),
    'orange on background': (AppColors.orange, AppColors.backgroundBottom),
    'success on panel': (AppColors.success, AppColors.panel),
    'error on panel': (AppColors.error, AppColors.panel),
    'primary button, start': (AppColors.onPrimary, AppColors.primaryStart),
    'primary button, end': (AppColors.onPrimary, AppColors.primaryEnd),
    'secondary button, start': (AppColors.textPrimary, AppColors.accent),
    'secondary button, end': (AppColors.textPrimary, AppColors.magenta),
    'Game Rules button': (AppColors.onLavender, AppColors.lavender),
    'gift button': (AppColors.onPrimary, AppColors.gift),
  };

  for (final entry in pairs.entries) {
    test('${entry.key} has contrast of at least 4.5:1', () {
      final (foreground, background) = entry.value;
      expect(contrast(foreground, background), greaterThanOrEqualTo(4.5));
    });
  }
}
