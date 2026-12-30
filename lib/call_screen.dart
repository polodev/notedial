import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'call_controls.dart';
import 'models.dart';
import 'notes_db.dart';
import 'phone_utils.dart';
import 'theme.dart';
import 'widgets.dart';

class CallApp extends StatelessWidget {
  const CallApp({super.key, required this.controls, this.openNotes = NotesDb.open});
  final CallControls controls;
  final Future<NotesDb> Function() openNotes;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    home: CallScreen(controls: controls, openNotes: openNotes),
  );
}

/// Incoming, outgoing and current calls. Nothing here may stop the Answer and
/// End buttons from working, so notes and names are optional extras.
class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.controls, required this.openNotes});
  final CallControls controls;
  final Future<NotesDb> Function() openNotes;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  CallInfo? _info;

  /// Kept after the call is gone, to show "Call ended".
  Line? _line;
  bool _keypad = false;
  bool _alwaysThisSim = false;
  String _typed = '';

  List<Note> _notes = [];
  int? _notesForCall;
  NumberMatcher _matcher = NumberMatcher(IsoCode.US);

  /// The call the note being written is about.
  Line? _noteLine;
  final _noteText = TextEditingController();
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_line?.state == LineState.active) setState(() {});
    });
    unawaited(widget.controls.listen(_update));
  }

  @override
  void dispose() {
    _clock.cancel();
    _noteText.dispose();
    super.dispose();
  }

  void _update(CallInfo info) {
    if (!mounted) return;
    final line = info.lines.firstOrNull;
    if (line != null && line.id != _line?.id) {
      _keypad = false;
      _typed = '';
      _alwaysThisSim = false;
      // A menu left open must not cover a new call.
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
    setState(() {
      _info = info;
      if (line != null) _line = line;
    });
    if (line != null && line.id != _notesForCall) unawaited(_loadNotes(line));
  }

  Future<void> _loadNotes(Line line) async {
    _notesForCall = line.id;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload(); // This engine outlives changes made in Settings.
      final code = prefs.getString('country') ?? prefs.getString('lastCountry');
      final country = IsoCode.values.where((c) => c.name == code).firstOrNull ?? IsoCode.US;
      final matcher = NumberMatcher(country);
      final key = matcher.keyFor(line.number);
      final all = key.isEmpty ? <Note>[] : await (await widget.openNotes()).all();
      if (!mounted || _notesForCall != line.id) return;
      setState(() {
        _matcher = matcher;
        _notes = [
          for (final n in all)
            if (matcher.keyFor(n.number) == key) n,
        ];
      });
    } on Object catch (e) {
      debugPrint('notes: $e');
      if (mounted && _notesForCall == line.id) setState(() => _notes = []);
    }
  }

  void _send(String action, [Map<String, Object?> args = const {}]) {
    unawaited(
      widget.controls.send(action, {'id': _line?.id, ...args}).catchError((Object e) {
        debugPrint('$action: $e');
      }),
    );
  }

  void _startNote(Line line) {
    setState(() {
      _noteLine = line;
      _keypad = false;
    });
    // Keeps this screen open if the other person hangs up meanwhile.
    _send('keepOpen', {'on': true});
  }

  Future<void> _finishNote({required bool save}) async {
    final line = _noteLine!;
    final text = _noteText.text.trim();
    if (save && text.isNotEmpty) {
      try {
        final db = await widget.openNotes();
        await db.save(
          Note(number: line.number, body: text, time: DateTime.now(), callTime: line.createdAt),
        );
      } on Object catch (e) {
        debugPrint('save note: $e');
        return; // Leaves the text on the screen.
      }
    }
    if (!mounted) return;
    _noteText.clear();
    setState(() => _noteLine = null);
    if (_line case final l?) unawaited(_loadNotes(l));
    _send('keepOpen', {'on': false});
  }

  @override
  Widget build(BuildContext context) {
    final info = _info, line = _line;
    if (info == null || line == null) return const Scaffold();
    final ended = info.lines.isEmpty;
    final ringing = !ended && line.state == LineState.ringing;
    final other = info.lines.length > 1 ? info.lines[1] : null;
    final writing = _noteLine != null && !ringing;
    final light = Theme.of(context).brightness == Brightness.light;
    return AnnotatedRegion(
      value: light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              children: [
                // Scrolls when space is short, so the buttons below never leave
                // the screen.
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        if (other != null) _otherCall(line, other, ringing: ringing),
                        _who(context, line, ended: ended, small: writing || _keypad),
                        const SizedBox(height: 24),
                        ?switch (null) {
                          _ when writing => _noteEditor(),
                          _ when ended => null,
                          _ when line.state == LineState.chooseSim => _simChoice(info),
                          _ when _keypad => _tones(context),
                          _ => _noteList(context, locked: info.locked),
                        },
                      ],
                    ),
                  ),
                ),
                if (ringing)
                  _answerButtons(line)
                else if (!ended) ...[
                  if (!writing && line.state != LineState.chooseSim) _buttons(info, line),
                  const SizedBox(height: 20),
                  _BigButton(
                    icon: Icons.call_end,
                    label: 'End',
                    color: _red,
                    onPressed: () => _send('hangUp'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _red = Color(0xFFC5221F), _green = Color(0xFF137A3A);

  String _title(Line l) =>
      l.name ?? (l.number.isEmpty ? 'Private number' : _matcher.pretty(l.number));

  Widget _who(BuildContext context, Line line, {required bool ended, required bool small}) {
    final text = Theme.of(context).textTheme;
    final status = ended
        ? 'Call ended'
        : switch (line.state) {
            LineState.ringing => 'Incoming call',
            LineState.chooseSim => 'Which SIM?',
            LineState.dialing => 'Calling…',
            LineState.active => _elapsed(line.connectedAt),
            LineState.holding => 'On hold',
            LineState.ended => 'Call ended',
          };
    return Column(
      children: [
        const SizedBox(height: 16),
        Text([status, ?line.sim].join(' · '), style: text.titleMedium),
        const SizedBox(height: 8),
        Text(
          _title(line),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: text.headlineMedium,
        ),
        if (line.name != null && line.number.isNotEmpty)
          Text(_matcher.pretty(line.number), style: text.bodyLarge),
        if (!small) ...[
          const SizedBox(height: 20),
          PersonAvatar(name: line.name, photo: line.photo, radius: 48),
        ],
      ],
    );
  }

  static String _elapsed(DateTime? since) {
    if (since == null) return '00:00';
    final s = DateTime.now().difference(since).inSeconds.clamp(0, 1 << 31);
    String two(int n) => n.toString().padLeft(2, '0');
    final h = s ~/ 3600;
    return '${h > 0 ? '$h:' : ''}${two(s % 3600 ~/ 60)}:${two(s % 60)}';
  }

  Widget _otherCall(Line line, Line other, {required bool ringing}) => Card(
    child: ListTile(
      title: Text(_title(other), maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(other.state == LineState.holding ? 'On hold' : 'In call'),
      trailing: ringing
          ? null
          : Wrap(
              children: [
                if (line.canMerge)
                  TextButton(onPressed: () => _send('merge'), child: const Text('Merge')),
                if (other.state == LineState.holding)
                  TextButton(
                    onPressed: () => _send('hold', {'id': other.id, 'on': false}),
                    child: const Text('Swap'),
                  ),
              ],
            ),
    ),
  );

  /// Notes are private, so not on a locked phone.
  Widget? _noteList(BuildContext context, {required bool locked}) {
    if (_notes.isEmpty) return null;
    if (locked) return const Text('Unlock to see your notes');
    return Column(
      children: [
        for (final n in _notes.take(3))
          Card(
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.sticky_note_2_outlined, size: 20),
              title: Text(n.body, maxLines: 3, overflow: TextOverflow.ellipsis),
            ),
          ),
      ],
    );
  }

  Widget _noteEditor() => Column(
    children: [
      TextField(
        controller: _noteText,
        autofocus: true,
        minLines: 3,
        maxLines: 6,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Note on this call',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 8),
      OverflowBar(
        alignment: MainAxisAlignment.end,
        spacing: 8,
        children: [
          TextButton(onPressed: () => _finishNote(save: false), child: const Text('Cancel')),
          FilledButton(onPressed: () => _finishNote(save: true), child: const Text('Save')),
        ],
      ),
    ],
  );

  Widget _simChoice(CallInfo info) => Column(
    children: [
      for (final (i, sim) in info.sims.indexed)
        Card(
          child: ListTile(
            leading: const Icon(Icons.sim_card_outlined),
            title: Text(sim),
            onTap: () => _send('chooseSim', {'index': i, 'always': _alwaysThisSim}),
          ),
        ),
      CheckboxListTile(
        title: const Text('Always use this SIM'),
        value: _alwaysThisSim,
        onChanged: (v) => setState(() => _alwaysThisSim = v!),
      ),
    ],
  );

  Widget _tones(BuildContext context) => Column(
    children: [
      Text(_typed, maxLines: 1, style: Theme.of(context).textTheme.headlineSmall),
      for (final row in const ['123', '456', '789', '*0#'])
        Row(
          children: [
            for (final key in row.split(''))
              Expanded(
                child: InkWell(
                  onTap: () {
                    _send('tone', {'key': key});
                    setState(() => _typed += key);
                  },
                  child: SizedBox(
                    height: 56,
                    child: Center(
                      child: Text(key, style: Theme.of(context).textTheme.headlineSmall),
                    ),
                  ),
                ),
              ),
          ],
        ),
    ],
  );

  Widget _buttons(CallInfo info, Line line) {
    final holding = line.state == LineState.holding;
    final connected = holding || line.state == LineState.active;
    return Column(
      children: [
        Row(
          children: [
            _RoundButton(
              icon: Icons.mic_off_outlined,
              label: 'Mute',
              on: info.muted,
              onPressed: () => _send('mute', {'on': !info.muted}),
            ),
            _RoundButton(
              icon: Icons.dialpad,
              label: 'Keypad',
              on: _keypad,
              onPressed: () => setState(() => _keypad = !_keypad),
            ),
            _speaker(info),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _RoundButton(
              icon: Icons.pause,
              label: 'Hold',
              on: holding,
              onPressed: connected && line.canHold ? () => _send('hold', {'on': !holding}) : null,
            ),
            _RoundButton(
              icon: Icons.add_call,
              label: 'Add call',
              onPressed: connected ? () => _send('addCall') : null,
            ),
            _RoundButton(
              icon: Icons.note_add_outlined,
              label: 'Note',
              onPressed: line.number.isEmpty ? null : () => _startNote(line),
            ),
          ],
        ),
      ],
    );
  }

  Widget _speaker(CallInfo info) {
    if (info.routes & CallInfo.bluetooth == 0) {
      final on = info.route == CallInfo.speaker;
      return _RoundButton(
        icon: Icons.volume_up_outlined,
        label: 'Speaker',
        on: on,
        onPressed: () =>
            _send('route', {'route': on ? CallInfo.wiredOrEarpiece : CallInfo.speaker}),
      );
    }
    return _RoundButton(
      icon: info.route == CallInfo.bluetooth
          ? Icons.bluetooth_audio
          : info.route == CallInfo.speaker
          ? Icons.volume_up_outlined
          : Icons.phone_in_talk_outlined,
      label: 'Sound',
      on: info.route != CallInfo.earpiece,
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (route, icon, name) in const [
                (CallInfo.bluetooth, Icons.bluetooth_audio, 'Bluetooth'),
                (CallInfo.speaker, Icons.volume_up_outlined, 'Speaker'),
                (CallInfo.wiredOrEarpiece, Icons.phone_in_talk_outlined, 'Phone'),
              ])
                ListTile(
                  leading: Icon(icon),
                  title: Text(name),
                  trailing: info.route & route != 0 ? const Icon(Icons.check) : null,
                  onTap: () {
                    _send('route', {'route': route});
                    Navigator.pop(sheet);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _answerButtons(Line line) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      _BigButton(
        icon: Icons.call_end,
        label: 'Decline',
        color: _red,
        onPressed: () => _send('hangUp'),
      ),
      _BigButton(
        icon: Icons.call,
        label: 'Answer',
        color: _green,
        onPressed: () => _send('answer'),
      ),
    ],
  );
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      IconButton.filled(
        tooltip: label,
        style: IconButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          fixedSize: const Size.square(76),
          iconSize: 34,
        ),
        icon: Icon(icon),
        onPressed: onPressed,
      ),
      const SizedBox(height: 6),
      Text(label),
    ],
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.on = false,
  });

  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        IconButton.filledTonal(
          tooltip: label,
          isSelected: on,
          style: IconButton.styleFrom(
            fixedSize: const Size.square(60),
            iconSize: 26,
            backgroundColor: on ? Theme.of(context).colorScheme.primary : null,
            foregroundColor: on ? Theme.of(context).colorScheme.onPrimary : null,
          ),
          icon: Icon(icon),
          onPressed: onPressed,
        ),
        const SizedBox(height: 4),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    ),
  );
}
