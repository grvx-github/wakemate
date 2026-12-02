import 'package:flutter/services.dart' show rootBundle;
import '../core/engine.dart';

class Puzzle {
  final String id;
  final String fen; // position BEFORE the opponent's setup move
  final List<String> moves; // UCI; moves[0] is the setup move
  final double rating;
  final List<String> themes;
  final String source;
  final String license;
  const Puzzle({
    required this.id,
    required this.fen,
    required this.moves,
    required this.rating,
    required this.themes,
    required this.source,
    required this.license,
  });

  int get playerMoveCount => moves.length ~/ 2;

  /// Rough estimate: 10 s to read the position plus 12 s per player move.
  double get expectedSeconds => 10 + 12.0 * (playerMoveCount < 1 ? 1 : playerMoveCount);

  PuzzleDescriptor get descriptor =>
      PuzzleDescriptor(id: id, rating: rating, themes: themes, expectedSeconds: expectedSeconds);
}

/// Parses the Lichess puzzle CSV (CC0): database.lichess.org/#puzzles
/// Columns: PuzzleId,FEN,Moves,Rating,RatingDeviation,Popularity,NbPlays,Themes,GameUrl,OpeningTags
class LichessCsv {
  static List<Puzzle> parse(String csv,
      {String source = 'Lichess puzzle database', String license = 'CC0'}) {
    final out = <Puzzle>[];
    for (final raw in csv.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('PuzzleId')) continue;
      final f = line.split(',');
      if (f.length < 8) continue;
      final rating = double.tryParse(f[3]);
      final moves = f[2].split(' ').where((m) => m.isNotEmpty).toList();
      if (rating == null || moves.length < 2) continue;
      out.add(Puzzle(
        id: f[0],
        fen: f[1],
        moves: moves,
        rating: rating,
        themes: f[7].split(' ').where((t) => t.isNotEmpty).toList(),
        source: source,
        license: license,
      ));
    }
    return out;
  }
}

/// Hand-authored sample so the app works with zero setup. Two puzzles is NOT enough for real
/// use: run scripts/fetch_puzzles.py to bundle ~1900 real Lichess puzzles.
class SamplePuzzles {
  static const csv = '''PuzzleId,FEN,Moves,Rating,RatingDeviation,Popularity,NbPlays,Themes,GameUrl,OpeningTags
wm0001,6k1/p4ppp/8/8/8/8/5PPP/4R1K1 b - - 0 1,a7a6 e1e8,800,100,90,1000,backRankMate mate mateIn1 short,,
wm0002,r3k3/6pp/8/1N6/8/8/5PPP/6K1 b - - 0 1,h7h6 b5c7 e8d7 c7a8,1000,100,90,1000,fork advantage short,,
''';
  static List<Puzzle> all() =>
      LichessCsv.parse(csv, source: 'WakeMate sample (hand-authored)', license: 'Project-owned');
}

abstract class PuzzleSource {
  Future<List<Puzzle>> inRange(double lo, double hi);
  Future<Puzzle?> byId(String id);
}

/// Loads assets/puzzles.csv (replace it with a Lichess subset) and falls back to the samples.
class AssetPuzzleSource implements PuzzleSource {
  List<Puzzle>? _cache;

  Future<List<Puzzle>> _all() async {
    if (_cache != null) return _cache!;
    var parsed = <Puzzle>[];
    try {
      parsed = LichessCsv.parse(await rootBundle.loadString('assets/puzzles.csv'));
    } catch (_) {}
    if (parsed.isEmpty) parsed = SamplePuzzles.all();
    return _cache = parsed;
  }

  @override
  Future<List<Puzzle>> inRange(double lo, double hi) async {
    final all = await _all();
    final inRange = all.where((p) => p.rating >= lo && p.rating <= hi).toList();
    if (inRange.isNotEmpty) return inRange.length > 400 ? inRange.sublist(0, 400) : inRange;
    final mid = (lo + hi) / 2;
    final sorted = [...all]..sort((a, b) => (a.rating - mid).abs().compareTo((b.rating - mid).abs()));
    return sorted.take(20).toList();
  }

  @override
  Future<Puzzle?> byId(String id) async {
    for (final p in await _all()) {
      if (p.id == id) return p;
    }
    return null;
  }
}
