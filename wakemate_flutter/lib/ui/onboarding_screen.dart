import 'package:flutter/material.dart';
import '../core/engine.dart';
import '../data/models.dart';
import '../services/chesscom.dart';
import 'app_env.dart';
import 'puzzle_flow.dart';
import 'theme.dart';

enum LevelPath { chessCom, manual, assessment }

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;
  LevelPath? _path;
  final _user = TextEditingController();
  bool _checking = false;
  String? _error;
  ChessComProfile? _profile;
  ChessComStats? _stats;
  RatingCategory _cat = RatingCategory.rapid;
  double _manual = 1000;
  SkillEstimate? _assessed;
  TimeOfDay _wake = const TimeOfDay(hour: 7, minute: 0);
  final Set<int> _days = {2, 3, 4, 5, 6};
  int _puzzles = 3, _goal = 3;
  MorningDifficulty _mode = MorningDifficulty.balanced;
  bool _saving = false;

  @override
  void dispose() {
    _user.dispose();
    super.dispose();
  }

  Future<void> _lookUp() async {
    final env = AppScope.of(context);
    setState(() {
      _checking = true;
      _error = null;
      _profile = null;
      _stats = null;
    });
    try {
      final p = await env.chessCom.profile(_user.text);
      final s = await env.chessCom.stats(_user.text);
      final first = RatingCategory.values.where((c) => s.rating(c) != null).firstOrNull;
      if (first == null) {
        _error = 'No rated games found for that account. Try entering a rating instead.';
      } else {
        _profile = p;
        _stats = s;
        _cat = s.rating(RatingCategory.rapid) != null ? RatingCategory.rapid : first;
      }
    } on ChessComException catch (e) {
      _error = switch (e.error) {
        ChessComError.notFound => 'No Chess.com account with that name.',
        ChessComError.rateLimited => 'Chess.com is busy. Try again in a minute.',
        _ => "Couldn't reach Chess.com. You can enter a rating instead.",
      };
    }
    if (mounted) setState(() => _checking = false);
  }

  Future<void> _assess() async {
    final env = AppScope.of(context);
    final c = env.assessment();
    final skill = await Navigator.of(context).push<SkillEstimate>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (ctx) => Scaffold(body: PuzzleFlow(controller: c, kind: 'assessment', onFinished: () => Navigator.of(ctx).pop(c.skill))),
    ));
    if (skill != null && mounted) setState(() {
      _assessed = skill;
      _step = 2;
    });
  }

  Future<void> _finish() async {
    setState(() => _saving = true);
    final env = AppScope.of(context);
    final SkillEstimate skill = switch (_path) {
      LevelPath.chessCom => SkillEstimate(rating: seedRating(_stats?.rating(_cat) ?? 800), deviation: 250),
      LevelPath.assessment => _assessed ?? SkillEstimate(rating: 800, deviation: 350),
      _ => SkillEstimate(rating: seedRating(_manual.round()), deviation: 250),
    };
    final alarm = AlarmModel(
      id: 1,
      hour: _wake.hour,
      minute: _wake.minute,
      weekdays: _days.toList()..sort(),
      puzzleCount: _puzzles,
      difficulty: _mode,
    );
    env.state.setSettings(dailyGoal: _goal);
    env.state.upsertAlarm(alarm);
    await env.alarms.requestPermissions();
    await env.alarms.syncAll(env.state.alarms);
    // Last: this flips the app out of onboarding.
    env.state.setProfile(Profile(
      skill: skill,
      chessComUsername: _path == LevelPath.chessCom ? _user.text.trim().toLowerCase() : null,
      category: _cat.name,
      gameRating: _path == LevelPath.chessCom ? _stats?.rating(_cat) : null,
      lastRefresh: _path == LevelPath.chessCom ? DateTime.now() : null,
    ));
  }

  bool get _canContinue => switch (_step) {
        1 => false, // chosen by tapping a card
        2 => _path != LevelPath.chessCom || _stats != null,
        _ => true,
      };

  Widget _heading(String t, String s) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t, style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text(s),
      ]);

  Widget _choice(String t, String s, IconData icon, LevelPath p) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            setState(() => _path = p);
            if (p == LevelPath.assessment) {
              _assess();
            } else {
              setState(() => _step = 2);
            }
          },
          child: WMCard(
            child: Row(children: [
              Icon(icon, color: WM.sunrise, size: 30),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                  Text(s, style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
            ]),
          ),
        ),
      );

  Widget _content() {
    switch (_step) {
      case 0:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 110,
            height: 110,
            decoration: const BoxDecoration(gradient: WM.gradient, shape: BoxShape.circle),
            child: const Icon(Icons.wb_sunny, size: 52, color: Colors.white),
          ),
          const SizedBox(height: 24),
          _heading('Wake up to chess.',
              'An alarm that asks you to solve a few chess puzzles before it lets go. Puzzles adapt to your level, so mornings feel like a workout, not a punishment.'),
        ]);
      case 1:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _heading('Where are you at?', 'This only sets your starting point. It adjusts after every puzzle.'),
          _choice('Use my Chess.com account', 'We read your public ratings.', Icons.person_outline, LevelPath.chessCom),
          _choice('Enter my rating', 'Estimate it yourself.', Icons.tune, LevelPath.manual),
          _choice('Quick assessment', 'Five puzzles to calibrate.', Icons.extension, LevelPath.assessment),
        ]);
      case 2:
        return switch (_path) {
          LevelPath.chessCom => _chessCom(),
          LevelPath.assessment => _heading('Assessment done',
              'Starting estimate: about ${(_assessed?.rating ?? 800).round()}. It keeps refining as you solve.'),
          _ => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _heading('Your rating', 'A rough guess is fine.'),
              const SizedBox(height: 16),
              Text('${_manual.round()}', style: const TextStyle(fontSize: 56, fontWeight: FontWeight.bold, color: WM.sunrise)),
              Slider(value: _manual, min: 400, max: 2400, divisions: 40, activeColor: WM.sunrise, onChanged: (v) => setState(() => _manual = v)),
              Text(_manual < 900 ? 'Beginner' : _manual < 1400 ? 'Casual club player' : _manual < 1900 ? 'Strong club player' : 'Advanced'),
            ]),
        };
      default:
        return _prefs();
    }
  }

  Widget _chessCom() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _heading('Chess.com username',
            "Your game rating seeds your starting level. It isn't the same as puzzle strength, so we'll fine-tune it quickly."),
        const SizedBox(height: 16),
        TextField(
          controller: _user,
          autocorrect: false,
          textCapitalization: TextCapitalization.none,
          decoration: const InputDecoration(labelText: 'username', border: OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        SizedBox(width: double.infinity, child: WMButton(_checking ? 'Checking…' : 'Look up', onPressed: (_checking || _user.text.trim().isEmpty) ? null : _lookUp)),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: WM.coral))),
        if (_profile != null && _stats != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: WMCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_profile!.name ?? _profile!.username, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                const SizedBox(height: 8),
                SegmentedButton<RatingCategory>(
                  segments: [
                    for (final c in RatingCategory.values.where((c) => _stats!.rating(c) != null))
                      ButtonSegment(value: c, label: Text('${c.name} ${_stats!.rating(c)}')),
                  ],
                  selected: {_cat},
                  onSelectionChanged: (s) => setState(() => _cat = s.first),
                ),
              ]),
            ),
          ),
      ]);

  Widget _prefs() {
    const letters = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _heading('Your mornings', 'You can change all of this later.'),
      const SizedBox(height: 16),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Wake time'),
        trailing: Text(_wake.format(context), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: WM.sunrise)),
        onTap: () async {
          final t = await showTimePicker(context: context, initialTime: _wake);
          if (t != null) setState(() => _wake = t);
        },
      ),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (var d = 1; d <= 7; d++)
          GestureDetector(
            onTap: () => setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d)),
            child: CircleAvatar(
              radius: 20,
              backgroundColor: _days.contains(d) ? WM.sunrise : Colors.grey.withOpacity(0.25),
              child: Text(letters[d - 1], style: TextStyle(color: _days.contains(d) ? Colors.white : null)),
            ),
          ),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: Text('Puzzles per alarm: $_puzzles')),
        IconButton(onPressed: _puzzles > 1 ? () => setState(() => _puzzles--) : null, icon: const Icon(Icons.remove_circle_outline)),
        IconButton(onPressed: _puzzles < 10 ? () => setState(() => _puzzles++) : null, icon: const Icon(Icons.add_circle_outline)),
      ]),
      SegmentedButton<MorningDifficulty>(
        segments: [for (final m in MorningDifficulty.values) ButtonSegment(value: m, label: Text(m.label))],
        selected: {_mode},
        onSelectionChanged: (s) => setState(() => _mode = s.first),
      ),
      Row(children: [
        Expanded(child: Text('Daily goal: $_goal puzzles')),
        IconButton(onPressed: _goal > 1 ? () => setState(() => _goal--) : null, icon: const Icon(Icons.remove_circle_outline)),
        IconButton(onPressed: _goal < 20 ? () => setState(() => _goal++) : null, icon: const Icon(Icons.add_circle_outline)),
      ]),
      const SizedBox(height: 8),
      const Text(
          'WakeMate uses exact alarms with a full-screen screen and a gradual volume fade. Android always lets you silence an alarm from its notification; if puzzles are unfinished, WakeMate sets a follow-up alarm a few minutes later, but it cannot force you to finish.',
          style: TextStyle(fontSize: 12)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: LinearProgressIndicator(value: (_step + 1) / 4, color: WM.sunrise),
          ),
          Expanded(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: _content())),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Row(children: [
              if (_step > 0) ...[WMSoftButton('Back', onPressed: () => setState(() => _step--)), const SizedBox(width: 12)],
              Expanded(
                child: WMButton(
                  _step == 3 ? (_saving ? 'Setting up…' : 'Finish') : 'Continue',
                  onPressed: (!_canContinue || _saving) ? null : () => _step == 3 ? _finish() : setState(() => _step++),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
