import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'models.dart';
import 'widgets.dart';

/// Adds a note about [number], or about one call when [callTime] is given.
Future<void> addNote(
  BuildContext context,
  AppState state, {
  required String number,
  DateTime? callTime,
}) async {
  final text = await _askText(context, title: callTime == null ? 'Add note' : 'Note on this call');
  if (text == null) return;
  await state.saveNote(Note(number: number, body: text, time: DateTime.now(), callTime: callTime));
}

Future<void> editNote(BuildContext context, AppState state, Note note) async {
  final text = await _askText(context, title: 'Edit note', initial: note.body);
  if (text == null || text == note.body) return;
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

Future<String?> _askText(BuildContext context, {required String title, String? initial}) async {
  final text = await showDialog<String>(
    context: context,
    builder: (_) => _NoteDialog(title: title, initial: initial),
  );
  return text == null || text.isEmpty ? null : text;
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.title, this.initial});
  final String title;
  final String? initial;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _text,
      autofocus: true,
      minLines: 3,
      maxLines: 8,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(border: OutlineInputBorder()),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        onPressed: () => Navigator.pop(context, _text.text.trim()),
        child: const Text('Save'),
      ),
    ],
  );
}
