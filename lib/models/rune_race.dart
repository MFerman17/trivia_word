import 'dart:math';

class RuneWord {
  final String text;
  final String hint;
  const RuneWord(this.text, this.hint);
}

/// The lane index is the only source of truth for drawing and scoring.
class RuneRace {
  RuneRace(List<RuneWord> source, {this.expert = false, Random? random})
      : _random = random ?? Random() {
    final deck = List<RuneWord>.of(source)..shuffle(_random);
    words = deck.take(3).toList();
    if (words.length != 3 || words.any((w) => w.text.isEmpty)) {
      throw ArgumentError('Expected at least three non-empty words');
    }
    _gate();
  }

  final Random _random;
  final bool expert;
  late final List<RuneWord> words;
  int lane = 1, position = 0, lap = 0, streak = 0, score = 0;
  double lead = 100, progress = 0, distance = 0, wait = 1.5, boost = 0;
  late List<String> letters;
  String picked = '', expected = '';
  double feedback = 0;
  bool get won => lap == words.length;
  bool get ended => won || lead <= 0;
  RuneWord get current => words[won ? words.length - 1 : lap];
  String get target => current.text[position];
  void select(int value) {
    if (!ended && value >= 0 && value <= 2) lane = value;
  }

  void _gate() {
    final others = ('${current.text}AEIOURSTMNLPC'.split('').toSet()..remove(target))
        .toList()..shuffle(_random);
    letters = [target, ...others.take(2)]..shuffle(_random);
    progress = 0;
  }

  /// null means no gate, true means hit, false means mistake.
  bool? step(double dt) {
    if (ended || dt <= 0) return null;
    feedback -= dt;
    if (wait > 0) {
      wait -= dt;
      return null;
    }
    lead = max(0.0, lead - dt * (expert ? 3.5 : 2.6));
    if (ended) return null;
    final speed = 8.4 + lap * 1.1 + (expert ? 2.7 : 0) + (boost > 0 ? 2.3 : 0);
    distance += speed * dt;
    progress += speed * dt / 22;
    boost -= dt;
    if (progress < 1) return null;
    picked = letters[lane];
    expected = target;
    feedback = .9;
    final ok = picked == expected;
    if (ok) {
      score += 100 + 20 * min(5, streak);
      streak++;
      if (streak % 3 == 0) boost = 1.6;
      lead = min(100.0, lead + 5);
      position++;
      if (position == current.text.length) {
        lap++;
        position = 0;
        wait = 1.6;
        lead = min(100.0, lead + 12);
      }
    } else {
      streak = 0;
      boost = 0;
      lead = max(0.0, lead - (expert ? 22.0 : 18.0));
    }
    if (!ended) _gate();
    return ok;
  }
}
