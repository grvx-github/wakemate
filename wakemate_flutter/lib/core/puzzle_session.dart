import 'chess_position.dart';

enum VerdictKind { illegal, incorrect, correct, solved }

class MoveVerdict {
  final VerdictKind kind;
  final String? opponentReply;
  const MoveVerdict(this.kind, [this.opponentReply]);
  @override
  bool operator ==(Object other) =>
      other is MoveVerdict && other.kind == kind && other.opponentReply == opponentReply;
  @override
  int get hashCode => Object.hash(kind, opponentReply);
  @override
  String toString() => 'MoveVerdict($kind, $opponentReply)';
}

/// Lichess puzzle format: moves[0] is the opponent's move that creates the puzzle; the player
/// then moves on odd indices. Any move that delivers mate is accepted even if it differs from the
/// stored line (matches Lichess behaviour).
class PuzzleSession {
  Position position;
  final List<String> _solution;
  int _index = 0;
  int wrongMoves = 0;
  int hintsUsed = 0;

  PuzzleSession(Position start, List<String> moves)
      : assert(moves.length >= 2, 'A puzzle needs a setup move and at least one solution move'),
        position = start.playing(moves[0]),
        _solution = moves.sublist(1);

  bool get isSolved => _index >= _solution.length;

  /// Origin square of the expected move. Costs a hint.
  String? hint() {
    if (isSolved) return null;
    hintsUsed++;
    return _solution[_index].substring(0, 2);
  }

  MoveVerdict submit(String uci) {
    if (isSolved || !position.isLegal(uci)) return const MoveVerdict(VerdictKind.illegal);
    final after = position.playing(uci);
    if (uci != _solution[_index] && !after.isCheckmate) {
      wrongMoves++;
      return const MoveVerdict(VerdictKind.incorrect);
    }
    position = after;
    _index = after.isCheckmate ? _solution.length : _index + 1;
    if (isSolved) return const MoveVerdict(VerdictKind.solved);
    final reply = _solution[_index];
    position = position.playing(reply);
    _index++;
    return isSolved ? const MoveVerdict(VerdictKind.solved) : MoveVerdict(VerdictKind.correct, reply);
  }
}
