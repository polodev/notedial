import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'models.dart';
import 'widgets.dart';

/// Adds a note about [number], or about one call when [callTime] is given.
/// With [askWhere] the user picks between the two, starting at the number.
Future<void> addNote(
  BuildContext context,
  AppState state, {
  required String number,
  DateTime? callTime,
  bool askWhere = false,
}) async {
  final choose = askWhere && callTime != null;
  final written = await showDialog<_Written>(
    context: context,
    builder: (_) => _NoteDialog(
      title: callTime == null || choose ? 'Add note' : 'Note on this call',
      who: state.contactName(number) ?? state.matcher.pretty(number),
      chooseCall: choose,
    ),
  );
  if (written == null || written.text.isEmpty) return;
  await state.saveNote(
    Note(
      number: number,
      body: written.text,
      time: DateTime.now(),
      callTime: choose && !written.onCall ? null : callTime,
    ),
  );
}

Future<void> editNote(BuildContext context, AppState state, Note note) async {
  final written = await showDialog<_Written>(
    context: context,
    builder: (_) => _NoteDialog(title: 'Edit note', initial: note.body),
  );
  final text = written?.text ?? '';
  if (text.isEmpty || text == note.body) return;
  await state.saveNote(
    Note(
      id: note.id,
      number: note.number,
      body: text,
      time: DateTime.now(),
      callTime: note.callTime,
    ),
  );
}

Future<void> deleteNote(BuildContext context, AppState state, Note note) async {
  final messenger = ScaffoldMessenger.of(context);
  await state.deleteNote(note);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: const Text('Note deleted'),
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => state.saveNote(
            Note(number: note.number, body: note.body, time: note.time, callTime: note.callTime),
          ),
        ),
      ),
    );
}

/// A note with its details and a delete button.
class NoteTile extends StatelessWidget {
  const NoteTile({
    super.key,
    required this.state,
    required this.note,
    this.subtitle,
    this.onTap,
    this.indent = 16,
  });

  final AppState state;
  final Note note;
  final String? subtitle;

  /// Edits the note unless given.
  final VoidCallback? onTap;
  final double indent;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.only(left: indent, right: 4),
    title: Text(note.body),
    subtitle: subtitle == null ? null : Text(subtitle!),
    onTap: onTap ?? () => editNote(context, state, note),
    trailing: IconButton(
      tooltip: 'Delete note',
      icon: const Icon(Icons.delete_outline),
      onPressed: () => deleteNote(context, state, note),
    ),
  );
}

/// "Call on 12 Dec 10:32 AM" for call notes, otherwise when it was written.
String noteWhen(BuildContext context, Note note) => switch (note.callTime) {
  final t? => 'Call: ${formatWhen(context, t)}',
  null => formatWhen(context, note.time),
};

typedef _Written = ({String text, bool onCall});

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.title, this.who, this.initial, this.chooseCall = false});
  final String title;
  final String? who;
  final String? initial;

  /// Offers "This number" and "This call".
  final bool chooseCall;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _text = TextEditingController(text: widget.initial);
  bool _onCall = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.who case final who?) ...[Text(who), const SizedBox(height: 12)],
        TextField(
          controller: _text,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        if (widget.chooseCall) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final (label, onCall) in const [('This number', false), ('This call', true)])
                ChoiceChip(
                  label: Text(label),
                  selected: _onCall == onCall,
                  onSelected: (_) => setState(() => _onCall = onCall),
                ),
            ],
          ),
        ],
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        onPressed: () => Navigator.pop(context, (text: _text.text.trim(), onCall: _onCall)),
        child: const Text('Save'),
      ),
    ],
  );
}
