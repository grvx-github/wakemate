import 'package:flutter/material.dart';
import '../services/chesscom.dart';
import 'app_env.dart';
import 'board_view.dart';
import 'theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _user = TextEditingController();
  String? _status;
  bool _init = false;

  @override
  void dispose() {
    _user.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final env = AppScope.of(context);
    try {
      final s = await env.chessCom.stats(_user.text);
      env.state.updateProfile((p) {
        p.chessComUsername = _user.text.trim().toLowerCase();
        final cat = RatingCategory.values.firstWhere((c) => c.name == p.category, orElse: () => RatingCategory.rapid);
        p.gameRating = s.rating(cat) ?? s.ratings.values.firstOrNull;
        p.lastRefresh = DateTime.now();
      });
      setState(() => _status = 'Updated.');
    } on ChessComException catch (e) {
      setState(() => _status = switch (e.error) {
            ChessComError.notFound => 'No account with that name.',
            ChessComError.rateLimited => 'Chess.com is busy. Try again shortly.',
            _ => "Couldn't reach Chess.com right now.",
          });
    }
  }

  @override
  Widget build(BuildContext context) {
    final env = AppScope.of(context);
    final s = env.state;
    if (!_init) {
      _user.text = s.profile?.chessComUsername ?? '';
      _init = true;
    }
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.bold))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text('Board', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'sunrise', label: Text('Sunrise')),
              ButtonSegment(value: 'midnight', label: Text('Midnight')),
              ButtonSegment(value: 'highContrast', label: Text('High contrast')),
            ],
            selected: {s.boardTheme},
            onSelectionChanged: (v) => s.setSettings(boardTheme: v.first),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            child: BoardView(fen: 'r3k3/6pp/8/1N6/8/8/5PPP/6K1 w - - 0 1', theme: BoardTheme.named(s.boardTheme), interactive: false),
          ),
          SwitchListTile(title: const Text('Haptics'), value: s.haptics, activeColor: WM.sunrise, onChanged: (v) => s.setSettings(haptics: v)),
          const Divider(),
          Text('Morning', style: Theme.of(context).textTheme.titleMedium),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Daily goal: ${s.dailyGoal} puzzles'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(onPressed: s.dailyGoal > 1 ? () => s.setSettings(dailyGoal: s.dailyGoal - 1) : null, icon: const Icon(Icons.remove_circle_outline)),
              IconButton(onPressed: s.dailyGoal < 20 ? () => s.setSettings(dailyGoal: s.dailyGoal + 1) : null, icon: const Icon(Icons.add_circle_outline)),
            ]),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.routineMinutes == 0 ? 'Routine timer: off' : 'Routine timer: ${s.routineMinutes} min'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(onPressed: s.routineMinutes > 0 ? () => s.setSettings(routineMinutes: s.routineMinutes - 5) : null, icon: const Icon(Icons.remove_circle_outline)),
              IconButton(onPressed: s.routineMinutes < 60 ? () => s.setSettings(routineMinutes: s.routineMinutes + 5) : null, icon: const Icon(Icons.add_circle_outline)),
            ]),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Soft background sound during puzzles'),
            value: s.ambient,
            activeColor: WM.sunrise,
            onChanged: (v) => s.setSettings(ambient: v),
          ),
          const Divider(),
          Text('Chess.com', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(controller: _user, autocorrect: false, decoration: const InputDecoration(labelText: 'Username', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: WMSoftButton('Save and refresh rating', onPressed: _user.text.trim().isEmpty ? null : _connect)),
          if (s.profile?.gameRating != null) Text('Game rating: ${s.profile!.gameRating}. Separate from your puzzle rating.', style: Theme.of(context).textTheme.bodySmall),
          if (_status != null) Text(_status!, style: Theme.of(context).textTheme.bodySmall),
          const Divider(height: 32),
          Text('About alarms', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          const Text(
              'WakeMate schedules exact alarms for the next 7 days, shows a full-screen screen, vibrates and fades the volume in. Open the app at least weekly so the schedule stays topped up. Android always lets you silence an alarm from its notification; WakeMate then sets a follow-up alarm until your puzzles are done, but cannot force you to finish. Battery optimisation settings on some phones can delay alarms: exempt WakeMate if that happens.',
              style: TextStyle(fontSize: 12)),
          const Divider(height: 32),
          Text('Puzzles: Lichess puzzle database (CC0) and hand-authored samples.', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Erase everything?'),
                  content: const Text('This deletes your alarms, history and profile.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Erase', style: TextStyle(color: WM.coral))),
                  ],
                ),
              );
              if (ok == true) {
                for (final a in [...s.alarms]) {
                  await env.alarms.removeAlarm(a.id);
                }
                await s.resetAll();
              }
            },
            child: const Text('Erase all data and start over', style: TextStyle(color: WM.coral)),
          ),
        ]),
      ),
    );
  }
}
