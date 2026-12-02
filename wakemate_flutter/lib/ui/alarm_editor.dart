import 'package:flutter/material.dart';
import '../core/engine.dart';
import '../data/models.dart';
import 'app_env.dart';
import 'theme.dart';

class AlarmEditor extends StatefulWidget {
  final AlarmModel? alarm;
  const AlarmEditor({super.key, this.alarm});
  @override
  State<AlarmEditor> createState() => _AlarmEditorState();
}

class _AlarmEditorState extends State<AlarmEditor> {
  late TimeOfDay _time;
  late TextEditingController _label;
  late Set<int> _days;
  late int _puzzles, _snooze, _maxSnoozes;
  late MorningDifficulty _mode;

  @override
  void initState() {
    super.initState();
    final a = widget.alarm;
    _time = a == null ? const TimeOfDay(hour: 7, minute: 0) : TimeOfDay(hour: a.hour, minute: a.minute);
    _label = TextEditingController(text: a?.label ?? '');
    _days = (a?.weekdays ?? [2, 3, 4, 5, 6]).toSet();
    _puzzles = a?.puzzleCount ?? 3;
    _snooze = a?.snoozeMinutes ?? 5;
    _maxSnoozes = a?.maxSnoozes ?? 3;
    _mode = a?.difficulty ?? MorningDifficulty.balanced;
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final env = AppScope.of(context);
    final a = widget.alarm ?? AlarmModel(id: env.state.nextAlarmId());
    final days = _days.toList()..sort();
    a
      ..hour = _time.hour
      ..minute = _time.minute
      ..label = _label.text.trim()
      ..weekdays = days
      ..puzzleCount = _puzzles
      ..snoozeMinutes = _snooze
      ..maxSnoozes = _maxSnoozes
      ..difficulty = _mode
      ..enabled = true;
    env.state.upsertAlarm(a);
    await env.alarms.requestPermissions();
    await env.alarms.syncAll(env.state.alarms);
    if (mounted) Navigator.of(context).pop();
  }

  Widget _stepper(String label, int value, int min, int max, ValueChanged<int> onChanged) => Row(children: [
        Expanded(child: Text('$label: $value')),
        IconButton(onPressed: value > min ? () => setState(() => onChanged(value - 1)) : null, icon: const Icon(Icons.remove_circle_outline)),
        IconButton(onPressed: value < max ? () => setState(() => onChanged(value + 1)) : null, icon: const Icon(Icons.add_circle_outline)),
      ]);

  @override
  Widget build(BuildContext context) {
    const letters = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    const names = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.alarm == null ? 'New alarm' : 'Edit alarm'),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        WMCard(
          child: InkWell(
            onTap: () async {
              final t = await showTimePicker(context: context, initialTime: _time);
              if (t != null) setState(() => _time = t);
            },
            child: Center(
              child: Text(_time.format(context), style: const TextStyle(fontSize: 56, fontWeight: FontWeight.bold, color: WM.sunrise)),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(controller: _label, decoration: const InputDecoration(labelText: 'Label (optional)', border: OutlineInputBorder())),
        const SizedBox(height: 16),
        Text('Repeat', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var d = 1; d <= 7; d++)
            Semantics(
              label: names[d - 1],
              selected: _days.contains(d),
              button: true,
              child: GestureDetector(
                onTap: () => setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d)),
                child: CircleAvatar(
                  radius: 21,
                  backgroundColor: _days.contains(d) ? WM.sunrise : Colors.grey.withOpacity(0.25),
                  child: Text(letters[d - 1], style: TextStyle(color: _days.contains(d) ? Colors.white : null, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
        ]),
        if (_days.isEmpty) const Padding(padding: EdgeInsets.only(top: 6), child: Text('No days selected: rings once.')),
        const SizedBox(height: 20),
        Text('Puzzles', style: Theme.of(context).textTheme.titleMedium),
        _stepper('Puzzles to solve', _puzzles, 1, 10, (v) => _puzzles = v),
        const SizedBox(height: 8),
        SegmentedButton<MorningDifficulty>(
          segments: [for (final m in MorningDifficulty.values) ButtonSegment(value: m, label: Text(m.label))],
          selected: {_mode},
          onSelectionChanged: (s) => setState(() => _mode = s.first),
        ),
        const SizedBox(height: 6),
        Text("Gentle starts easier, so it stays manageable when you're tired.", style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 16),
        Text('Snooze', style: Theme.of(context).textTheme.titleMedium),
        _stepper('Snooze minutes', _snooze, 1, 15, (v) => _snooze = v),
        _stepper('Max snoozes', _maxSnoozes, 0, 5, (v) => _maxSnoozes = v),
        const SizedBox(height: 12),
        const Text('The alarm volume fades in gradually and vibrates. Android always lets you silence an alarm from its notification; WakeMate then rings again 3 minutes later until your puzzles are done.',
            style: TextStyle(fontSize: 12)),
        if (widget.alarm != null) ...[
          const SizedBox(height: 16),
          TextButton(
            onPressed: () async {
              final env = AppScope.of(context);
              env.state.deleteAlarm(widget.alarm!.id);
              await env.alarms.removeAlarm(widget.alarm!.id);
              if (mounted) Navigator.of(context).pop();
            },
            child: const Text('Delete alarm', style: TextStyle(color: WM.coral)),
          ),
        ],
      ]),
    );
  }
}
