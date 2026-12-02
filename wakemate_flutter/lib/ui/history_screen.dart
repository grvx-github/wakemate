import 'package:flutter/material.dart';
import '../core/chess_position.dart';
import '../core/gamification.dart';
import '../data/models.dart';
import '../data/puzzle.dart';
import 'app_env.dart';
import 'board_view.dart';
import 'theme.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final env = AppScope.of(context);
    return ListenableBuilder(
      listenable: env.state,
      builder: (context, _) {
        final attempts = [...env.state.attempts]..sort((a, b) => b.date.compareTo(a.date));
        final groups = <DateTime, List<AttemptRecord>>{};
        for (final a in attempts) {
          groups.putIfAbsent(dayOf(a.date), () => []).add(a);
        }
        final keys = groups.keys.toList()..sort((a, b) => b.compareTo(a));
        return Scaffold(
          appBar: AppBar(title: const Text('History', style: TextStyle(fontWeight: FontWeight.bold))),
          body: attempts.isEmpty
              ? const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('No puzzles yet. Solved puzzles show up here so you can review them later.', textAlign: TextAlign.center)))
              : ListView(children: [
                  for (final k in keys) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                      child: Text('${k.day}/${k.month}/${k.year}', style: Theme.of(context).textTheme.titleSmall),
                    ),
                    for (final a in groups[k]!)
                      ListTile(
                        leading: Icon(a.solved ? Icons.check_circle : Icons.cancel, color: a.solved ? Colors.green : WM.coral),
                        title: Text(a.themes.isEmpty ? 'Puzzle' : ThemeGlossary.displayName(a.themes.first)),
                        subtitle: Text('Rated ${a.puzzleRating.round()} · ${a.seconds.round()} s · ${a.wrongMoves} mistake${a.wrongMoves == 1 ? '' : 's'}${a.hintsUsed > 0 ? ' · hint' : ''}'),
                        trailing: Text('${a.ratingAfter - a.ratingBefore >= 0 ? '+' : ''}${(a.ratingAfter - a.ratingBefore).round()}'),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReviewScreen(puzzleId: a.puzzleId, themes: a.themes))),
                      ),
                  ],
                ]),
        );
      },
    );
  }
}

/// Step through a puzzle's solution after the fact. Kept out of the alarm flow on purpose.
class ReviewScreen extends StatefulWidget {
  final String puzzleId;
  final List<String> themes;
  const ReviewScreen({super.key, required this.puzzleId, required this.themes});
  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  Puzzle? _puzzle;
  List<String> _frames = [];
  int _step = 1;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final env = AppScope.of(context);
    final p = await env.puzzles.byId(widget.puzzleId);
    var pos = p == null ? null : ChessPosition.fromFen(p.fen);
    if (p != null && pos != null) {
      final frames = <String>[pos.fen];
      Position cur = pos;
      for (final m in p.moves) {
        cur = cur.playing(m);
        frames.add(cur.fen);
      }
      _puzzle = p;
      _frames = frames;
    }
    if (mounted) setState(() => _loaded = true);
  }

  @override
  Widget build(BuildContext context) {
    final env = AppScope.of(context);
    final p = _puzzle;
    return Scaffold(
      appBar: AppBar(title: const Text('Review')),
      body: p == null || _frames.length < 2
          ? Center(child: _loaded ? const Padding(padding: EdgeInsets.all(24), child: Text("This puzzle isn't in your installed puzzle pack, so it can't be replayed.", textAlign: TextAlign.center)) : const CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12), children: [
              SizedBox(
                height: MediaQuery.of(context).size.width - 24,
                child: BoardView(
                  fen: _frames[_step],
                  theme: BoardTheme.named(env.state.boardTheme),
                  interactive: false,
                  whiteAtBottom: _frames[1].split(' ')[1] == 'w',
                ),
              ),
              const SizedBox(height: 12),
              Center(child: Text(_step == 1 ? 'Puzzle start' : 'Move ${_step - 1} of ${p.moves.length - 1}: ${p.moves[_step - 1]}', style: Theme.of(context).textTheme.titleMedium)),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                WMSoftButton('Back', onPressed: _step > 1 ? () => setState(() => _step--) : null),
                const SizedBox(width: 12),
                WMSoftButton('Next', onPressed: _step < _frames.length - 1 ? () => setState(() => _step++) : null),
              ]),
              const SizedBox(height: 12),
              for (final t in {...widget.themes, ...p.themes})
                if (ThemeGlossary.explain(t) != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: WMCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(ThemeGlossary.displayName(t), style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(ThemeGlossary.explain(t)!),
                      ]),
                    ),
                  ),
              Center(child: Text('Source: ${p.source} (${p.license})', style: Theme.of(context).textTheme.bodySmall)),
            ]),
    );
  }
}
