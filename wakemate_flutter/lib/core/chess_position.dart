import 'package:chess/chess.dart' as ch;

/// Rules come from the `chess` package; we never hand-write chess rules.
/// Moves are UCI strings ("e2e4", "e7e8q"). Positions are immutable (stored as FEN).
abstract class Position {
  String get fen;
  bool isLegal(String uci);
  Position playing(String uci);
  bool get isCheckmate;
}

class ChessPosition implements Position {
  @override
  final String fen;
  const ChessPosition._(this.fen);

  static ChessPosition? fromFen(String fen) {
    try {
      ch.Chess.fromFEN(fen);
      return ChessPosition._(fen);
    } catch (_) {
      return null;
    }
  }

  static Map<String, String>? _parse(String uci) {
    if (uci.length != 4 && uci.length != 5) return null;
    final m = <String, String>{'from': uci.substring(0, 2), 'to': uci.substring(2, 4)};
    if (uci.length == 5) m['promotion'] = uci[4];
    return m;
  }

  ChessPosition? _tryMove(String uci) {
    final m = _parse(uci);
    if (m == null) return null;
    try {
      final g = ch.Chess.fromFEN(fen);
      final ok = g.move(m);
      return ok ? ChessPosition._(g.fen) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  bool isLegal(String uci) => _tryMove(uci) != null;

  @override
  Position playing(String uci) => _tryMove(uci) ?? this;

  @override
  bool get isCheckmate {
    try {
      return ch.Chess.fromFEN(fen).in_checkmate;
    } catch (_) {
      return false;
    }
  }
}
