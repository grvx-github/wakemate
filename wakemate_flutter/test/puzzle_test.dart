import 'package:flutter_test/flutter_test.dart';
import 'package:wakemate/core/chess_position.dart';
import 'package:wakemate/core/puzzle_session.dart';
import 'package:wakemate/data/puzzle.dart';

/// Stub rules: every move is legal except "illegal"; "mate" is checkmate.
class Stub implements Position {
  final List<String> history;
  Stub([this.history = const []]);
  @override
  String get fen => history.join(',');
  @override
  bool isLegal(String uci) => uci != 'illegal';
  @override
  Position playing(String uci) => Stub([...history, uci]);
  @override
  bool get isCheckmate => history.isNotEmpty && history.last == 'mate';
}

void main() {
  test('correct line solves', () {
    final s = PuzzleSession(Stub(), ['setup', 'a', 'reply', 'b']);
    expect(s.submit('a'), const MoveVerdict(VerdictKind.correct, 'reply'));
    expect(s.submit('b'), const MoveVerdict(VerdictKind.solved));
    expect(s.isSolved, true);
  });

  test('wrong move counts and does not advance', () {
    final s = PuzzleSession(Stub(), ['setup', 'a', 'reply', 'b']);
    expect(s.submit('x'), const MoveVerdict(VerdictKind.incorrect));
    expect(s.wrongMoves, 1);
    expect(s.submit('a'), const MoveVerdict(VerdictKind.correct, 'reply'));
  });

  test('illegal move is not a mistake', () {
    final s = PuzzleSession(Stub(), ['setup', 'a']);
    expect(s.submit('illegal'), const MoveVerdict(VerdictKind.illegal));
    expect(s.wrongMoves, 0);
  });

  test('alternative mate accepted', () {
    final s = PuzzleSession(Stub(), ['setup', 'a', 'reply', 'b']);
    expect(s.submit('mate'), const MoveVerdict(VerdictKind.solved));
  });

  test('hint costs a hint and names the origin square', () {
    final s = PuzzleSession(Stub(), ['setup', 'e2e4']);
    expect(s.hint(), 'e2');
    expect(s.hintsUsed, 1);
  });

  test('CSV parser reads the samples and skips malformed rows', () {
    final p = SamplePuzzles.all();
    expect(p.length, 2);
    expect(p[1].moves.length, 4);
    expect(p[0].themes, contains('mateIn1'));
    expect(LichessCsv.parse('a,b,c\nx,y,z,notanumber,1,1,1,t,,'), isEmpty);
  });

  // Runs the hand-authored puzzles through the REAL chess engine, which also verifies my lines.
  test('sample puzzles solve on the real engine', () {
    for (final puzzle in SamplePuzzles.all()) {
      final start = ChessPosition.fromFen(puzzle.fen);
      expect(start, isNotNull, reason: puzzle.id);
      final s = PuzzleSession(start!, puzzle.moves);
      var verdict = const MoveVerdict(VerdictKind.illegal);
      for (var i = 1; i < puzzle.moves.length; i += 2) {
        verdict = s.submit(puzzle.moves[i]);
      }
      expect(verdict, const MoveVerdict(VerdictKind.solved), reason: puzzle.id);
    }
  });

  test('wrong and illegal moves are rejected on the real engine', () {
    final p = SamplePuzzles.all().first;
    final s = PuzzleSession(ChessPosition.fromFen(p.fen)!, p.moves);
    expect(s.submit('e1e2'), const MoveVerdict(VerdictKind.incorrect));
    expect(s.submit('e1d2'), const MoveVerdict(VerdictKind.illegal)); // a rook can't move diagonally
  });
}
