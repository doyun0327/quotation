/// Chance that comes out the same on every phone: a shuffler seeded with
/// text. Written out here because Dart's own hashes and random numbers may
/// change between versions, and friends must see the same.
class TogetherDraw {
  TogetherDraw(String seed) {
    for (final unit in seed.codeUnits) {
      _state = ((_state ^ unit) * 0x01000193) & 0xffffffff;
    }
  }

  var _state = 0x811c9dc5;

  /// 0 up to, not including, [below].
  int next(int below) {
    _state = (_state + 0x9e3779b9) & 0xffffffff;
    var v = _state;
    v = ((v ^ (v >> 16)) * 0x21f0aaad) & 0xffffffff;
    v = ((v ^ (v >> 15)) * 0x735a2d97) & 0xffffffff;
    return (v ^ (v >> 15)) % below;
  }

  List<T> shuffled<T>(Iterable<T> items) {
    final out = [...items];
    for (var i = out.length - 1; i > 0; i--) {
      final j = next(i + 1);
      final item = out[i];
      out[i] = out[j];
      out[j] = item;
    }
    return out;
  }

  /// About this many days before [turns] start over.
  static const _cycle = 60;

  /// Whose day it is, day by day. Drawn in rounds in which everyone has their
  /// turn once, so nobody waits for ever; from three people on also never
  /// two days in a row. [game] draws another order for the same people.
  static List<String> turns(Iterable<String> uids, {String game = ''}) {
    final people = uids.toSet().toList()..sort();
    if (people.isEmpty) return const [];
    final draw = TogetherDraw('$game${people.join(' ')}');
    final out = <String>[];
    while (out.length < _cycle) {
      final round = draw.shuffled(people);
      if (people.length > 2) {
        if (out.isNotEmpty && round.first == out.last) {
          round.add(round.removeAt(0));
        }
        // The last round meets the first one again.
        if (out.length + people.length >= _cycle && round.last == out.first) {
          round.insert(1, round.removeLast());
        }
      }
      out.addAll(round);
    }
    return out;
  }
}
