import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../widgets.dart';

/// Contacts whose name or number contains [query]; all of them when empty.
/// With [includeCalls], also unsaved numbers from the call log.
List<Person> findPeople(AppState state, String query, {bool includeCalls = false}) {
  final q = query.trim().toLowerCase();
  final digits = RegExp(r'^[\d\s+()-]+$').hasMatch(q) ? q.replaceAll(RegExp(r'\D'), '') : '';
  bool hit(String name, String number) =>
      name.toLowerCase().contains(q) ||
      digits.isNotEmpty &&
          (number.replaceAll(RegExp(r'\D'), '').contains(digits) ||
              state.matcher.keyFor(number).contains(digits));
  return [
    for (final p in state.people)
      if (hit(p.name, p.number)) p,
    if (includeCalls && q.isNotEmpty)
      for (final g in {for (final g in state.recents) g.key: g}.values)
        if (g.key.isNotEmpty && state.person(g.latest.number) == null)
          if (hit(g.latest.cachedName ?? '', g.latest.number))
            Person(name: state.matcher.pretty(g.latest.number), number: g.latest.number),
  ];
}

class ContactList extends StatelessWidget {
  const ContactList({super.key, required this.state, required this.people});
  final AppState state;
  final List<Person> people;

  @override
  Widget build(BuildContext context) => people.isEmpty
      ? const EmptyMessage('Nobody found.')
      : ListView.builder(
          padding: const EdgeInsets.only(top: 4, bottom: 16),
          itemCount: people.length,
          itemBuilder: (_, i) => CardRow(
            first: i == 0,
            last: i == people.length - 1,
            child: ContactRow(state: state, person: people[i]),
          ),
        );
}
