import 'dart:typed_data';

enum CallKind { incoming, outgoing, missed, rejected, blocked, other }

class Call {
  const Call({
    required this.number,
    required this.kind,
    required this.time,
    this.seconds = 0,
    this.cachedName,
    this.sim,
  });

  final String number;
  final CallKind kind;
  final DateTime time;
  final int seconds;

  /// Name the phone saved at the time of the call.
  final String? cachedName;
  final String? sim;
}

/// One phone number of one contact.
class Person {
  const Person({
    required this.name,
    required this.number,
    this.contactId,
    this.label = '',
    this.photo,
    this.starred = false,
  });

  final String name;
  final String number;
  final String? contactId;

  /// "Mobile", "Work", …
  final String label;
  final Uint8List? photo;

  /// Starred in the phone's own contacts.
  final bool starred;
}

/// What the user decided about a number inside this app.
class NumberFlags {
  const NumberFlags({required this.number, this.favorite, this.spam = false});
  final String number;

  /// Null means "same as in the phone's contacts".
  final bool? favorite;
  final bool spam;
}

class Note {
  const Note({
    this.id,
    required this.number,
    required this.body,
    required this.time,
    this.callTime,
  });

  final int? id;
  final String number;

  /// Start of the call this note is about, or null for a note about the
  /// person. Android's own call ids can change, the start time doesn't.
  final DateTime? callTime;
  final String body;
  final DateTime time;
}

/// Back-to-back calls with the same number on the same day, shown as one row.
class CallGroup {
  CallGroup(this.key, this.calls);
  final String key;
  final List<Call> calls;
  Call get latest => calls.first;
}
