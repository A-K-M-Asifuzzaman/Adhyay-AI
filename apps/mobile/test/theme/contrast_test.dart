import 'package:adhyay/app/theme/palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG 2.x contrast ratio.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final (name, p) in [
    ('Forest Day', AdhyayPalette.light),
    ('Forest Night', AdhyayPalette.dark),
  ]) {
    group(name, () {
      test('text reaches 4.5:1 on every surface it is placed on', () {
        for (final bg in [p.canvas, p.surface, p.surfaceMuted]) {
          expect(contrast(p.textPrimary, bg), greaterThanOrEqualTo(4.5));
          expect(contrast(p.textSecondary, bg), greaterThanOrEqualTo(4.5));
          expect(
            contrast(p.danger, bg),
            greaterThanOrEqualTo(4.5),
            reason: 'error text',
          );
          expect(contrast(p.success, bg), greaterThanOrEqualTo(4.5));
        }
        for (final bg in [p.canvas, p.surface, p.surfaceMuted]) {
          expect(
            contrast(p.actionInk, bg),
            greaterThanOrEqualTo(4.5),
            reason: 'text buttons, links and glossary terms',
          );
        }
        expect(
          contrast(p.onSignal, p.signal),
          greaterThanOrEqualTo(4.5),
          reason: 'source number on its badge',
        );
        for (final bg in [p.canvas, p.surface]) {
          expect(
            contrast(p.signal, bg),
            greaterThanOrEqualTo(4.5),
            reason: 'reference marks in answer text',
          );
        }
        expect(
          contrast(p.textPrimary, p.highlight),
          greaterThanOrEqualTo(4.5),
          reason: 'cited passage on its highlight',
        );
        expect(
          contrast(p.onAction, p.action),
          greaterThanOrEqualTo(4.5),
          reason: 'filled button',
        );
        expect(
          contrast(p.textPrimary, p.actionSoft),
          greaterThanOrEqualTo(4.5),
          reason: 'selected',
        );
        expect(
          contrast(p.onHero, p.hero),
          greaterThanOrEqualTo(4.5),
          reason: 'text on a hero panel',
        );
        expect(
          contrast(p.accent, p.hero),
          greaterThanOrEqualTo(4.5),
          reason: 'marigold labels on a hero panel',
        );
        expect(
          contrast(p.onAccent, p.accent),
          greaterThanOrEqualTo(4.5),
          reason: 'demo badge and marigold buttons',
        );
      });

      test('component boundaries and icons reach 3:1', () {
        for (final bg in [p.canvas, p.surface]) {
          expect(contrast(p.outlineStrong, bg), greaterThanOrEqualTo(3));
        }
        expect(
          contrast(p.action, p.actionSoft),
          greaterThanOrEqualTo(3),
          reason: 'tinted icon',
        );
      });
    });
  }

  test('gold is too light for body text on Forest Day surfaces', () {
    // Documents the design rule: the gold accent is for fills, badges and marks on dark
    // grounds only; never text on light surfaces.
    for (final bg in [
      AdhyayPalette.light.canvas,
      AdhyayPalette.light.surface,
    ]) {
      expect(contrast(AdhyayPalette.light.accent, bg), lessThan(4.5));
    }
  });
}
