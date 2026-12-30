import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'device.dart';
import 'models.dart';
import 'note_actions.dart';
import 'screens/person_screen.dart';

/// Runs a phone action and says so if Android refuses it.
Future<void> tryAction(BuildContext context, Future<void> Function() action) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
  } on PlatformException {
    messenger.showSnackBar(const SnackBar(content: Text('That did not work on this phone.')));
  }
}

/// Coloured chat bubble: a phone for WhatsApp, a letter for the others.
class ChatIcon extends StatelessWidget {
  const ChatIcon(this.app, {super.key});
  final ChatApp app;

  @override
  Widget build(BuildContext context) {
    final (color, letter) = switch (app) {
      ChatApp.whatsApp => (const Color(0xFF1FA855), null),
      ChatApp.whatsAppBusiness => (const Color(0xFF1FA855), 'B'),
      ChatApp.telegram => (const Color(0xFF229ED9), 'T'),
      ChatApp.imo => (const Color(0xFF1555B0), 'i'),
      ChatApp.weChat => (const Color(0xFF455A64), 'W'),
      ChatApp.viber => (const Color(0xFF7360F2), 'V'),
      ChatApp.line => (const Color(0xFF06A94D), 'L'),
    };
    return SizedBox.square(
      dimension: 28,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.chat_bubble, size: 28, color: color),
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: letter == null
                ? const Icon(Icons.phone, size: 14, color: Colors.white)
                : Text(
                    letter,
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      height: 1,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// One button per chat app that is switched on. Empty for numbers that can't
/// have a chat account, such as short codes.
class ChatButtons extends StatelessWidget {
  const ChatButtons({super.key, required this.state, required this.number});
  final AppState state;
  final String number;

  @override
  Widget build(BuildContext context) {
    final digits = state.matcher.chatDigits(number);
    return Wrap(
      children: [
        if (digits != null)
          for (final app in state.chatApps)
            IconButton(
              tooltip: 'Chat on ${app.label}',
              icon: ChatIcon(app),
              onPressed: () => _open(context, app, digits),
            ),
      ],
    );
  }

  Future<void> _open(BuildContext context, ChatApp app, String digits) async {
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));
    try {
      await state.device.openChat(app, digits);
      if (!app.opensChat) say('Number copied. Paste it in ${app.label} search.');
    } on PlatformException {
      if (context.mounted) await tryAction(context, () => state.device.openPlayStore(app));
    }
  }
}

class CallButton extends StatelessWidget {
  const CallButton({super.key, required this.state, required this.number});
  final AppState state;
  final String number;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Call',
    icon: const Icon(Icons.call),
    onPressed: () => tryAction(context, () => state.device.call(number)),
  );
}

/// Photo, coloured initial, plain person, or red spam sign.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, this.name, this.photo, this.spam = false, this.radius = 20});
  final String? name;
  final Uint8List? photo;
  final bool spam;
  final double radius;

  static const _colors = [
    (Color(0xFFFFAEE4), Color(0xFF5C0A46)),
    (Color(0xFFFBBC04), Color(0xFF4A2C00)),
    (Color(0xFFA8DAB5), Color(0xFF0B3D1B)),
    (Color(0xFFAECBFA), Color(0xFF0B2F6B)),
    (Color(0xFFFDCFA0), Color(0xFF5A2A00)),
    (Color(0xFFD7AEFB), Color(0xFF3C0F66)),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initial = name?.trim().characters.firstOrNull;
    if (spam) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: scheme.surfaceContainerHighest,
        child: Icon(Icons.report, color: scheme.error, size: radius * 1.2, semanticLabel: 'Spam'),
      );
    }
    if (photo case final bytes?) {
      return CircleAvatar(radius: radius, backgroundImage: MemoryImage(bytes));
    }
    if (initial == null || !RegExp(r'\p{L}', unicode: true).hasMatch(initial)) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: scheme.surfaceContainerHighest,
        child: Icon(Icons.person, color: scheme.onSurfaceVariant, size: radius * 1.2),
      );
    }
    final (back, front) = _colors[name!.codeUnits.fold(0, (a, b) => a + b) % _colors.length];
    return CircleAvatar(
      radius: radius,
      backgroundColor: back,
      child: Text(
        initial.toUpperCase(),
        textScaler: TextScaler.noScaling,
        style: TextStyle(color: front, fontSize: radius * 1.1),
      ),
    );
  }
}

/// A row inside a rounded card. Only the first and last rows get big corners.
class CardRow extends StatelessWidget {
  const CardRow({super.key, required this.child, this.first = true, this.last = true});
  final Widget child;
  final bool first, last;

  @override
  Widget build(BuildContext context) {
    const big = Radius.circular(20), small = Radius.circular(3);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 2),
      child: Material(
        color: scheme.brightness == Brightness.light
            ? scheme.surfaceBright
            : scheme.surfaceContainerHigh,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.vertical(top: first ? big : small, bottom: last ? big : small),
        child: child,
      ),
    );
  }
}

/// The one list row used everywhere: who, details, SIM, newest note, actions,
/// and a line of chat buttons that starts at the left edge of the card.
class PersonRow extends StatelessWidget {
  const PersonRow({
    super.key,
    required this.state,
    required this.number,
    required this.title,
    required this.details,
    this.suffix = '',
    this.sim,
    this.callTime,
    this.callNotes = const [],
    this.spam = false,
  });

  final AppState state;
  final String number;
  final String title;

  /// Kept visible when a long title is cut, e.g. " (2)".
  final String suffix;
  final Widget details;
  final String? sim;

  /// The call this row is about, so a note can be put on it.
  final DateTime? callTime;

  /// Notes on the calls in this row. Notes on the number are added to them.
  final List<Note> callNotes;
  final bool spam;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final light = scheme.brightness == Brightness.light;
    final notes = [...callNotes, ...state.notesFor(number)]
      ..sort((a, b) => b.time.compareTo(a.time));
    final person = state.person(number);
    final known = number.isNotEmpty;
    final canChat = state.chatApps.isNotEmpty && state.matcher.chatDigits(number) != null;
    final small = theme.textTheme.bodyMedium;
    final noteStyle = small?.copyWith(color: scheme.primary);
    return InkWell(
      onTap: known ? () => openPerson(context, state, number) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(14, 12, 4, canChat ? 0 : 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PersonAvatar(name: person?.name, photo: person?.photo, spam: spam),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                          if (suffix.isNotEmpty) Text(suffix, style: theme.textTheme.bodyLarge),
                        ],
                      ),
                      DefaultTextStyle.merge(
                        style: small?.copyWith(color: scheme.onSurfaceVariant),
                        child: details,
                      ),
                      if (sim case final sim? when sim.isNotEmpty)
                        Text(
                          sim,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: small?.copyWith(
                            color: light ? const Color(0xFF8A5300) : const Color(0xFFFFB95C),
                          ),
                        ),
                      if (notes.isNotEmpty)
                        Row(
                          children: [
                            Icon(Icons.sticky_note_2_outlined, size: 14, color: scheme.primary),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                notes.first.body.replaceAll('\n', ' '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: noteStyle,
                              ),
                            ),
                            if (notes.length > 1)
                              Text(
                                '  +${notes.length - 1} more',
                                style: noteStyle?.copyWith(fontWeight: FontWeight.w600),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
                if (known) ...[
                  IconButton(
                    tooltip: 'Add note',
                    icon: const Icon(Icons.add_box_outlined),
                    onPressed: () =>
                        addNote(context, state, number: number, callTime: callTime, askWhere: true),
                  ),
                  CallButton(state: state, number: number),
                ],
              ],
            ),
          ),
          if (canChat)
            Padding(
              // The buttons have their own space, so the first icon lines up
              // with the picture above it.
              padding: const EdgeInsets.fromLTRB(4, 0, 0, 2),
              child: ChatButtons(state: state, number: number),
            ),
        ],
      ),
    );
  }
}

/// A contact in a list: name, then number type and number.
class ContactRow extends StatelessWidget {
  const ContactRow({super.key, required this.state, required this.person});
  final AppState state;
  final Person person;

  @override
  Widget build(BuildContext context) => PersonRow(
    state: state,
    number: person.number,
    title: person.name,
    spam: state.isSpam(person.number),
    details: Text(
      [
        if (person.label.isNotEmpty) person.label, // An unsaved number is already the title.
        person.name == state.matcher.pretty(person.number)
            ? 'Not in contacts'
            : state.matcher.pretty(person.number),
      ].join(' • '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(28, 18, 16, 10),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

void openPerson(BuildContext context, AppState state, String number) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PersonScreen(state: state, number: number),
    ),
  );
}

(IconData, String) describeCall(Call c) => switch (c.kind) {
  CallKind.incoming => (Icons.call_received, 'Incoming'),
  CallKind.outgoing => (Icons.call_made, 'Outgoing'),
  CallKind.missed => (Icons.call_missed, 'Missed'),
  CallKind.rejected => (Icons.call_end, 'Declined'),
  CallKind.blocked => (Icons.block, 'Blocked'),
  CallKind.other => (Icons.call, 'Call'),
};

/// "10:32 AM", "Yesterday 10:32 AM" or "12 Dec 10:32 AM".
String formatWhen(BuildContext context, DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final time = _clock(context, t);
  final days = daysAgo(t, now: n);
  if (days == 0) return time;
  if (days == 1) return 'Yesterday $time';
  return '${DateFormat(t.year == n.year ? 'd MMM' : 'd MMM y').format(t)} $time';
}

/// Short form for the list: "15 min ago", "11:21 AM", "Tue 9:31 PM", "12 Dec".
String formatAgo(BuildContext context, DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final minutes = n.difference(t).inMinutes;
  if (minutes < 1) return 'Just now';
  if (minutes < 60) return '$minutes min ago';
  final days = daysAgo(t, now: n);
  final time = _clock(context, t);
  if (days == 0) return time;
  if (days < 7) return '${DateFormat.E().format(t)} $time';
  return DateFormat(t.year == n.year ? 'd MMM' : 'd MMM y').format(t);
}

/// Calendar days between [t] and now: 0 is today.
int daysAgo(DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  return DateTime.utc(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime.utc(t.year, t.month, t.day)).inDays;
}

String _clock(BuildContext context, DateTime t) => MediaQuery.alwaysUse24HourFormatOf(context)
    ? DateFormat.Hm().format(t)
    : DateFormat.jm().format(t);

class EmptyMessage extends StatelessWidget {
  const EmptyMessage(this.text, {super.key, this.button, this.onPressed});
  final String text;
  final String? button;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          if (button != null) ...[
            const SizedBox(height: 20),
            FilledButton(onPressed: onPressed, child: Text(button!)),
          ],
        ],
      ),
    ),
  );
}
