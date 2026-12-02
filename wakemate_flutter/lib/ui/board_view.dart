import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme.dart';

/// Display-only FEN reader. All chess RULES live in the `chess` package; this only draws pieces.
class FenBoard {
  static const files = 'abcdefgh';
  static Map<String, String> pieces(String fen) {
    final out = <String, String>{};
    final placement = fen.split(' ').first.split('/');
    for (var i = 0; i < placement.length && i < 8; i++) {
      var file = 0;
      for (final ch in placement[i].split('')) {
        final n = int.tryParse(ch);
        if (n != null) {
          file += n;
        } else if (file < 8) {
          out['${files[file]}${8 - i}'] = ch;
          file++;
        }
      }
    }
    return out;
  }
}

/// Tap-select-tap or drag-and-drop. The player sits at the bottom (the board flips when Black
/// is to move). Pawn promotions auto-queen for speed.
class BoardView extends StatefulWidget {
  final String fen;
  final String? hintSquare;
  final BoardTheme theme;
  final bool interactive;
  final bool haptics;
  final bool? whiteAtBottom; // override auto-flip (solution review)
  final void Function(String uci)? onMove;

  const BoardView({
    super.key,
    required this.fen,
    this.hintSquare,
    this.theme = BoardTheme.sunrise,
    this.interactive = true,
    this.haptics = true,
    this.whiteAtBottom,
    this.onMove,
  });

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> {
  String? selected;
  String? dragFrom;
  Offset dragPos = Offset.zero;

  Map<String, String> get pieces => FenBoard.pieces(widget.fen);
  bool get whiteToMove {
    final p = widget.fen.split(' ');
    return p.length > 1 && p[1] == 'w';
  }

  bool get flipped => widget.whiteAtBottom != null ? !widget.whiteAtBottom! : !whiteToMove;

  @override
  void didUpdateWidget(covariant BoardView old) {
    super.didUpdateWidget(old);
    if (old.fen != widget.fen) {
      selected = null;
      dragFrom = null;
    }
  }

  String _sq(int col, int row) {
    final f = flipped ? 7 - col : col;
    final r = flipped ? row + 1 : 8 - row;
    return '${FenBoard.files[f]}$r';
  }

  String? _squareAt(Offset p, double cell) {
    final col = (p.dx / cell).floor(), row = (p.dy / cell).floor();
    if (p.dx < 0 || p.dy < 0 || col < 0 || col > 7 || row < 0 || row > 7) return null;
    return _sq(col, row);
  }

  bool _isMovers(String piece) => (piece == piece.toUpperCase()) == whiteToMove;

  void _tap(String? sq) {
    if (!widget.interactive || sq == null) return;
    final p = pieces[sq];
    setState(() {
      if (selected != null) {
        if (selected == sq) {
          selected = null;
        } else if (p != null && _isMovers(p)) {
          selected = sq;
        } else {
          final from = selected!;
          selected = null;
          _emit(from, sq);
        }
      } else if (p != null && _isMovers(p)) {
        selected = sq;
      }
    });
  }

  void _emit(String from, String to) {
    var uci = from + to;
    final p = pieces[from];
    if (p != null && p.toLowerCase() == 'p' && to.endsWith(whiteToMove ? '8' : '1')) uci += 'q';
    if (widget.haptics) HapticFeedback.lightImpact();
    widget.onMove?.call(uci);
  }

  String _glyph(String p) {
    const map = {'k': '♚', 'q': '♛', 'r': '♜', 'b': '♝', 'n': '♞', 'p': '♟'};
    return '${map[p.toLowerCase()] ?? '?'}\uFE0E'; // force text, not emoji, rendering
  }

  String _describe(String p) {
    const names = {'k': 'king', 'q': 'queen', 'r': 'rook', 'b': 'bishop', 'n': 'knight', 'p': 'pawn'};
    return '${p == p.toUpperCase() ? 'white' : 'black'} ${names[p.toLowerCase()] ?? 'piece'}';
  }

  Widget _piece(String p, double cell) {
    final white = p == p.toUpperCase();
    return Text(
      _glyph(p),
      style: TextStyle(
        fontSize: cell * 0.78,
        height: 1.0,
        color: white ? widget.theme.pieceLight : widget.theme.pieceDark,
        shadows: [Shadow(color: white ? Colors.black54 : Colors.white38, blurRadius: 1)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final map = pieces;
    return LayoutBuilder(builder: (context, c) {
      final side = min(c.maxWidth, c.maxHeight.isFinite ? c.maxHeight : c.maxWidth);
      final cell = side / 8;
      return Center(
        child: SizedBox(
          width: side,
          height: side,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 12, offset: Offset(0, 6))],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: widget.interactive ? (d) => _tap(_squareAt(d.localPosition, cell)) : null,
                onPanStart: widget.interactive
                    ? (d) {
                        final s = _squareAt(d.localPosition, cell);
                        final p = s == null ? null : map[s];
                        if (s != null && p != null && _isMovers(p)) {
                          setState(() {
                            dragFrom = s;
                            selected = null;
                            dragPos = d.localPosition;
                          });
                        }
                      }
                    : null,
                onPanUpdate: widget.interactive
                    ? (d) {
                        if (dragFrom != null) setState(() => dragPos = d.localPosition);
                      }
                    : null,
                onPanEnd: widget.interactive
                    ? (d) {
                        final from = dragFrom;
                        final end = _squareAt(dragPos, cell);
                        setState(() => dragFrom = null);
                        if (from != null && end != null && end != from) _emit(from, end);
                      }
                    : null,
                child: Stack(children: [
                  for (var i = 0; i < 64; i++) _square(i % 8, i ~/ 8, cell, map),
                  if (dragFrom != null && map[dragFrom!] != null)
                    Positioned(
                      left: dragPos.dx - cell / 2,
                      top: dragPos.dy - cell / 2,
                      width: cell,
                      height: cell,
                      child: IgnorePointer(child: Center(child: _piece(map[dragFrom!]!, cell))),
                    ),
                ]),
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _square(int col, int row, double cell, Map<String, String> map) {
    final sq = _sq(col, row);
    final dark = (col + row) % 2 == 1;
    final piece = map[sq];
    final highlighted = sq == selected || sq == widget.hintSquare;
    return Positioned(
      left: col * cell,
      top: row * cell,
      width: cell,
      height: cell,
      child: Semantics(
        button: true,
        label: '$sq, ${piece == null ? 'empty' : _describe(piece)}',
        onTap: () => _tap(sq),
        child: ExcludeSemantics(
          child: Container(
            color: dark ? widget.theme.dark : widget.theme.light,
            child: Container(
              color: highlighted ? widget.theme.highlight : null,
              alignment: Alignment.center,
              child: (piece != null && sq != dragFrom) ? _piece(piece, cell) : null,
            ),
          ),
        ),
      ),
    );
  }
}
