import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:words_and_monsters/models/rune_race.dart';

void main() {
  for (final lang in ['es', 'en']) {
    final raw = File('assets/minigames/scramble_$lang.json').readAsStringSync();
    final list = (jsonDecode(raw)['words'] as List)
        .map((e) => RuneWord(e['word'] as String, e['hint'] as String)).toList();
    test('$lang: last input determines pickup, even at the gate', () {
      for (int seed = 0; seed < 50; seed++) {
        final game = RuneRace(list, expert: seed.isOdd, random: Random(seed));
        for (int n = 0; !game.ended && n < 8000; n++) {
          final lane = game.letters.indexOf(game.target);
          game.select((lane + 1) % 3);
          game.select(lane);
          final result = game.step(.05);
          if (result != null) {
            expect(result, isTrue);
            expect(game.picked, game.expected);
            expect(game.letters.toSet().length, 3);
          }
        }
        expect(game.won, isTrue);
        expect(game.step(.05), isNull);
      }
    });
    test('$lang: misses preserve the target and eventually lose', () {
      final game = RuneRace(list, random: Random(4));
      final first = game.target;
      for (int n = 0; n < 2000 && !game.ended; n++) {
        game.select((game.letters.indexOf(first) + 1) % 3);
        game.step(.05);
        expect(game.target, first);
      }
      expect(game.ended, isTrue);
      expect(game.won, isFalse);
      expect(game.score, 0);
    });
  }
}
