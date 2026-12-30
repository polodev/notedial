import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../note_actions.dart';
import '../widgets.dart';

/// Every note in one searchable list.
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key, required this.state});
  final AppState state;

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  String _query = '';

  String _who(Note n) =>
      widget.state.contactName(n.number) ?? widget.state.matcher.pretty(n.number);

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  static String _count(int n) => n == 1 ? '1 note' : '$n notes';

  Future<void> _export() async {
    final count = widget.state.allNotes.length;
    final day = DateFormat('yyyy-MM-dd').format(DateTime.now());
    try {
      final saved = await widget.state.device.saveFile(
        'NoteDial notes $day.json',
        widget.state.exportNotes(),
      );
      if (saved) _say('${_count(count)} saved. Open the file on your new phone with Import notes.');
    } on PlatformException {
      _say('Could not save the file.');
    }
  }

  Future<void> _import() async {
    try {
      final text = await widget.state.device.openFile();
      if (text == null) return;
      final added = await widget.state.importNotes(text);
      _say(added == 0 ? 'No new notes in this file.' : '${_count(added)} added.');
    } on PlatformException {
      _say('Could not open the file.');
    } on FormatException {
      _say('That is not a NoteDial notes file.');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Notes'),
        actions: [
          PopupMenuButton<void>(
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: widget.state.allNotes.isNotEmpty,
                onTap: _export,
                child: const Text('Export notes'),
              ),
              PopupMenuItem(onTap: _import, child: const Text('Import notes')),
            ],
          ),
        ],
      ),
      body: _body(context),
    ),
  );

  Widget _body(BuildContext context) {
    final state = widget.state;
    final q = _query.trim().toLowerCase();
    if (state.allNotes.isEmpty) {
      return EmptyMessage(
        'No notes yet.\n\nTap + next to a call or a contact to add one.',
        button: 'Import notes',
        onPressed: _import,
      );
    }
    final found = [
      for (final n in state.allNotes)
        if ('${n.body}\n${_who(n)}\n${n.number}'.toLowerCase().contains(q)) n,
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: const InputDecoration(
              hintText: 'Search notes',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        Expanded(
          child: found.isEmpty
              ? const EmptyMessage('No matching notes.')
              : ListView.builder(
                  itemCount: found.length,
                  itemBuilder: (context, i) => NoteTile(
                    state: state,
                    note: found[i],
                    subtitle: '${_who(found[i])} · ${noteWhen(context, found[i])}',
                    onTap: () => openPerson(context, state, found[i].number),
                  ),
                ),
        ),
      ],
    );
  }
}
