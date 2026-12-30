import 'dart:convert';

import 'models.dart';

/// The file made by "Export notes": readable JSON, so notes are never locked in.
String notesToFile(Iterable<Note> notes) => const JsonEncoder.withIndent('  ').convert({
  'app': 'NoteDial',
  'version': 1,
  'notes': [
    for (final n in notes)
      {
        'number': n.number,
        'note': n.body,
        'written': n.time.toUtc().toIso8601String(),
        if (n.callTime case final t?) 'call': t.toUtc().toIso8601String(),
      },
  ],
});

/// Throws a FormatException for anything that isn't such a file.
List<Note> notesFromFile(String text) {
  if (jsonDecode(text) case {'app': 'NoteDial', 'version': 1, 'notes': final List<Object?> list}) {
    return [
      for (final n in list)
        switch (n) {
          {
            'number': final String number,
            'note': final String body,
            'written': final String time,
          } =>
            Note(
              number: number,
              body: body,
              time: DateTime.parse(time).toLocal(),
              callTime: switch (n['call']) {
                null => null,
                final String t => DateTime.parse(t).toLocal(),
                _ => throw const FormatException('call'),
              },
            ),
          _ => throw const FormatException('note'),
        },
    ];
  }
  throw const FormatException('not a NoteDial file');
}
