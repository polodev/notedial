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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Notes')),
      body: _body(context),
    ),
  );

  Widget _body(BuildContext context) {
    final state = widget.state;
    final q = _query.trim().toLowerCase();
    if (state.allNotes.isEmpty) {
      return const EmptyMessage('No notes yet.\n\nTap a call or a contact to add one.');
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
