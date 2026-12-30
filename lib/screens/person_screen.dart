import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../note_actions.dart';
import '../phone_utils.dart';
import '../widgets.dart';

/// One number: actions, notes, and every call with its own notes.
class PersonScreen extends StatelessWidget {
  const PersonScreen({super.key, required this.state, required this.number});
  final AppState state;
  final String number;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) {
      final theme = Theme.of(context);
      final name = state.contactName(number);
      final notes = [...state.notesFor(number), ...state.notesOnOldCalls(number)];
      final calls = state.callsWith(number);
      final favorite = state.isFavorite(number);
      final spam = state.isSpam(number);
      return Scaffold(
        appBar: AppBar(
          title: Text(name ?? state.matcher.pretty(number)),
          actions: [
            if (name == null)
              IconButton(
                tooltip: 'Add to contacts',
                icon: const Icon(Icons.person_add_outlined),
                onPressed: () => tryAction(context, () => state.device.addContact(number)),
              ),
            IconButton(
              tooltip: favorite ? 'Remove from favorites' : 'Add to favorites',
              icon: Icon(favorite ? Icons.star : Icons.star_border),
              onPressed: () => state.setFavorite(number, !favorite),
            ),
            PopupMenuButton<void>(
              itemBuilder: (_) => [
                PopupMenuItem(
                  onTap: () => state.setSpam(number, !spam),
                  child: Text(spam ? 'Not spam' : 'Mark as spam'),
                ),
              ],
            ),
          ],
        ),
        body: CustomScrollView(
          slivers: [
            SliverList.list(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
                  child: Row(
                    children: [
                      PersonAvatar(name: name, photo: state.person(number)?.photo, spam: spam),
                      const SizedBox(width: 14),
                      Expanded(
                        child: SelectableText(
                          state.matcher.pretty(number),
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      CallButton(state: state, number: number),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: ChatButtons(state: state, number: number),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
                  child: Row(
                    children: [
                      Expanded(child: Text('Notes', style: theme.textTheme.titleMedium)),
                      TextButton.icon(
                        onPressed: () => addNote(context, state, number: number),
                        icon: const Icon(Icons.add),
                        label: const Text('Add note'),
                      ),
                    ],
                  ),
                ),
                if (notes.isEmpty) const _Hint('No notes for this number.'),
                for (final n in notes)
                  NoteTile(state: state, note: n, subtitle: noteWhen(context, n)),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text('Call log', style: theme.textTheme.titleMedium),
                ),
                if (calls.isEmpty) const _Hint('No calls with this number.'),
              ],
            ),
            SliverList.builder(
              itemCount: calls.length,
              itemBuilder: (context, i) => _call(context, calls[i]),
            ),
            const SliverPadding(padding: EdgeInsets.only(bottom: 80)),
          ],
        ),
      );
    },
  );

  Widget _call(BuildContext context, Call c) {
    final (icon, label) = describeCall(c);
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.only(left: 16, right: 4),
          leading: Icon(
            icon,
            color: c.kind == CallKind.missed ? Theme.of(context).colorScheme.error : null,
          ),
          title: Text(label),
          subtitle: Text(
            [
              formatWhen(context, c.time),
              if (c.seconds > 0) formatDuration(c.seconds),
              if (c.sim case final sim? when sim.isNotEmpty) sim,
            ].join(' · '),
          ),
          trailing: IconButton(
            tooltip: 'Add note to this call',
            icon: const Icon(Icons.note_add_outlined),
            onPressed: () => addNote(context, state, number: c.number, callTime: c.time),
          ),
        ),
        for (final n in state.notesForCall(c)) NoteTile(state: state, note: n, indent: 56),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text(text));
}
