import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../countries.dart';
import '../models.dart';
import '../widgets.dart';
import 'pick_contact_screen.dart';

enum CallFilter {
  all('All', 'No calls yet.'),
  missed('Missed', 'No missed calls.'),
  contacts('Contacts', 'No calls with your contacts.'),
  nonSpam('Non-spam', 'No calls yet.'),
  spam('Spam', 'No spam.\n\nTo mark a number, tap it, then ⋮ and "Mark as spam".');

  const CallFilter(this.label, this.emptyText);
  final String label;
  final String emptyText;

  bool allows(AppState state, CallGroup g) => switch (this) {
    all => true,
    missed => g.latest.kind == CallKind.missed,
    contacts => state.person(g.latest.number) != null,
    nonSpam => !state.isSpamGroup(g),
    spam => state.isSpamGroup(g),
  };
}

/// Filters, favorites, then calls grouped by day.
class CallsTab extends StatefulWidget {
  const CallsTab({super.key, required this.state});
  final AppState state;

  @override
  State<CallsTab> createState() => _CallsTabState();
}

class _CallsTabState extends State<CallsTab> {
  CallFilter _filter = CallFilter.all;
  bool _showFavorites = true;

  AppState get state => widget.state;

  static String _day(CallGroup g) => switch (daysAgo(g.latest.time)) {
    <= 0 => 'Today',
    1 => 'Yesterday',
    _ => 'Older',
  };

  @override
  Widget build(BuildContext context) {
    final calls = [
      for (final g in state.recents)
        if (_filter.allows(state, g)) g,
    ];
    return RefreshIndicator(
      onRefresh: state.refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _filters()),
          if (_filter == CallFilter.all) SliverToBoxAdapter(child: _favorites(context)),
          if (calls.isEmpty)
            SliverFillRemaining(hasScrollBody: false, child: EmptyMessage(_filter.emptyText))
          else
            SliverList.builder(
              itemCount: calls.length,
              itemBuilder: (context, i) {
                final day = _day(calls[i]);
                final first = i == 0 || _day(calls[i - 1]) != day;
                final last = i == calls.length - 1 || _day(calls[i + 1]) != day;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (first) SectionTitle(day),
                    CardRow(first: first, last: last, child: _call(context, calls[i])),
                  ],
                );
              },
            ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 16)),
        ],
      ),
    );
  }

  Widget _filters() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Row(
      children: [
        for (final f in CallFilter.values)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(f.label),
              showCheckmark: false,
              selected: f == _filter,
              onSelected: (_) => setState(() => _filter = f),
            ),
          ),
      ],
    ),
  );

  Widget _favorites(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _showFavorites = !_showFavorites),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 14, 4, 14),
                child: Text(
                  'Favorites',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(color: primary),
                ),
              ),
              Icon(
                _showFavorites ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                color: primary,
                size: 20,
              ),
              const SizedBox(width: 12),
            ],
          ),
        ),
        if (_showFavorites)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final p in state.favorites) _favorite(context, p),
                _circle(
                  context,
                  label: 'Add',
                  avatar: CircleAvatar(
                    radius: 26,
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: const Icon(Icons.person_add_alt),
                  ),
                  onTap: () async {
                    final picked = await Navigator.of(context).push(
                      MaterialPageRoute<Person>(builder: (_) => PickContactScreen(state: state)),
                    );
                    if (picked != null) await state.setFavorite(picked.number, true);
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _favorite(BuildContext context, Person p) {
    final scheme = Theme.of(context).colorScheme;
    return _circle(
      context,
      label: p.name,
      onTap: () => tryAction(context, () => state.device.call(p.number)),
      onLongPress: () => openPerson(context, state, p.number),
      avatar: Stack(
        clipBehavior: Clip.none,
        children: [
          PersonAvatar(name: p.contactId == null ? null : p.name, photo: p.photo, radius: 26),
          Positioned(
            right: -2,
            bottom: -2,
            child: CircleAvatar(
              radius: 10,
              backgroundColor: scheme.surfaceContainerLowest,
              child: Icon(Icons.call_outlined, size: 12, color: scheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }

  Widget _circle(
    BuildContext context, {
    required String label,
    required Widget avatar,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: onTap,
    onLongPress: onLongPress,
    child: SizedBox(
      width: 74,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          children: [
            avatar,
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _call(BuildContext context, CallGroup group) {
    final call = group.latest;
    final person = state.person(call.number);
    final cached = call.cachedName ?? '';
    final spam = state.isSpamGroup(group);
    final missed = call.kind == CallKind.missed;
    final color = missed ? Theme.of(context).colorScheme.error : null;
    final (icon, label) = describeCall(call);
    final country = countryNames[state.matcher.countryOf(call.number)?.name];
    final about = spam ? 'Spam' : person?.label ?? country ?? '';
    return PersonRow(
      state: state,
      number: call.number,
      title: call.number.isEmpty
          ? 'Private number'
          : person?.name ?? (cached.isNotEmpty ? cached : state.matcher.pretty(call.number)),
      suffix: group.calls.length > 1 ? ' (${group.calls.length})' : '',
      spam: spam,
      sim: call.sim,
      callTime: call.time,
      callNotes: [...group.calls.expand(state.notesForCall)],
      details: Row(
        children: [
          Icon(
            icon,
            size: 16,
            color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
            semanticLabel: label,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              [if (about.isNotEmpty) about, formatAgo(context, call.time)].join(' • '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
