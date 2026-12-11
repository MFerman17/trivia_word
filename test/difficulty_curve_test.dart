// Curva de dificultad de las preguntas: sube poco a poco dentro de cada
// mundo y la dificultad 5 (adulto) no aparece antes del mundo 5.
//
// Ejecutar con:  flutter test test/difficulty_curve_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:words_and_monsters/config/world_map_config.dart';
import 'package:words_and_monsters/services/question_bank.dart';

void main() {
  test('dentro de cada mundo la dificultad nunca baja', () {
    for (var w = 1; w <= kWorldCount; w++) {
      var previous = 0;
      for (var c = 1; c <= kChaptersPerWorld; c++) {
        for (var l = 1; l <= kLevelsPerChapter; l++) {
          final d = QuestionBank.difficultyForLevel(w, c, l);
          expect(d, inInclusiveRange(1, 5));
          expect(d, greaterThanOrEqualTo(previous), reason: 'Mundo $w, capítulo $c, nivel $l');
          previous = d;
        }
      }
    }
  });

  test('el mundo 1 empieza en 1 y el 3 no pasa de 3', () {
    expect(QuestionBank.difficultyForLevel(1, 1, 1), 1);
    for (var c = 1; c <= kChaptersPerWorld; c++) {
      for (var l = 1; l <= kLevelsPerChapter; l++) {
        expect(QuestionBank.difficultyForLevel(3, c, l), lessThanOrEqualTo(3));
        expect(QuestionBank.difficultyForLevel(4, c, l), lessThanOrEqualTo(4));
      }
    }
  });
}
