import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'device.dart';
import 'models.dart';
import 'notes_db.dart';
import 'notes_file.dart';
import 'phone_utils.dart';

class AppState extends ChangeNotifier {
  AppState(this.device, this._db);

  final Device device;
  final NotesDb _db;

  bool ready = false;
  bool phoneAccess = false;
  bool contactsAccess = false;
  String? error;

  List<Call> _calls = [];
  List<Person> _people = [];
  List<Note> _notes = [];
  List<NumberFlags> _flags = [];

  /// Chat apps switched on in Settings.
  Set<ChatApp> chatApps = {ChatApp.whatsApp};

  /// Set only when the user picked a country; otherwise it is guessed.
  IsoCode? _chosenCountry;
  NumberMatcher matcher = NumberMatcher(IsoCode.US);

  // Derived in _rebuild.
  List<CallGroup> recents = [];
  List<Person> people = [];
  List<Person> favorites = [];
  Map<String, Person> _byKey = {};
  Map<String, NumberFlags> _flagsByKey = {};
  Map<String, List<Note>> _notesByKey = {};
  Map<String, List<Note>> _notesByCall = {};

  StreamSubscription<void>? _contactSub;
  Future<void>? _running;
  bool _again = false;

  Future<void> start() async {
    final prefs = await SharedPreferences.getInstance();
    _chosenCountry = _iso(prefs.getString('country'));
    if (prefs.getStringList('chatApps') case final saved?) {
      chatApps = {
        for (final app in ChatApp.values)
          if (saved.contains(app.name)) app,
      };
    }
    _notes = await _db.all();
    _flags = await _db.flags();
    await refresh();
  }

  /// Reloads calls and contacts. Never runs twice at once, because the call
  /// log plugin breaks on overlapping requests.
  Future<void> refresh() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _refreshLoop().whenComplete(() => _running = null);
  }

  Future<void> _refreshLoop() async {
    do {
      _again = false;
      await _load();
    } while (_again);
  }

  Future<void> _load() async {
    String? problem;
    _notes = await _db.all(); // The call screen adds notes too.
    phoneAccess = await device.hasPhoneAccess();
    if (!phoneAccess) _calls = [];
    contactsAccess = await device.hasContactsAccess();
    if (phoneAccess) {
      try {
        _calls = await device.calls();
      } on Object catch (e) {
        problem = 'Could not read the call log.';
        debugPrint('call log: $e');
      }
    }
    if (contactsAccess) {
      try {
        _people = await device.people();
        _contactSub ??= device.contactChanges.listen((_) => refresh());
      } on Object catch (e) {
        problem = 'Could not read contacts.';
        debugPrint('contacts: $e');
      }
    }
    error = problem;
    ready = true;
    _rebuild();
    // For the call screen, which has no contacts to guess from.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lastCountry', country.name);
  }

  void _rebuild() {
    final country =
        _chosenCountry ??
        mostCommonCountry([..._people.map((p) => p.number), ..._calls.map((c) => c.number)]) ??
        _iso(PlatformDispatcher.instance.locale.countryCode) ??
        IsoCode.US;
    if (country != matcher.country) matcher = NumberMatcher(country);

    _byKey = {};
    final seen = <String>{};
    people = [];
    for (final p in _people) {
      final key = matcher.keyFor(p.number);
      if (key.isEmpty) continue;
      _byKey.putIfAbsent(key, () => p);
      if (seen.add('$key|${p.name}')) people.add(p);
    }
    people.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    recents = [];
    for (final c in _calls) {
      final key = matcher.keyFor(c.number);
      if (recents.isNotEmpty &&
          recents.last.key == key &&
          _sameDay(recents.last.latest.time, c.time)) {
        recents.last.calls.add(c);
      } else {
        recents.add(CallGroup(key, [c]));
      }
    }

    _flagsByKey = {for (final f in _flags) matcher.keyFor(f.number): f};
    favorites = _findFavorites();

    _notesByKey = {};
    _notesByCall = {};
    for (final n in _notes) {
      final callTime = n.callTime;
      if (callTime == null) {
        _notesByKey.putIfAbsent(matcher.keyFor(n.number), () => []).add(n);
      } else {
        _notesByCall.putIfAbsent(_callKey(n.number, callTime), () => []).add(n);
      }
    }
    notifyListeners();
  }

  IsoCode get country => matcher.country;

  Future<void> setCountry(IsoCode code) async {
    _chosenCountry = code;
    _rebuild();
    await (await SharedPreferences.getInstance()).setString('country', code.name);
  }

  Future<void> setChatApp(ChatApp app, bool on) async {
    chatApps = {
      for (final a in ChatApp.values)
        if (a == app ? on : chatApps.contains(a)) a,
    };
    notifyListeners();
    await (await SharedPreferences.getInstance()).setStringList('chatApps', [
      for (final a in chatApps) a.name,
    ]);
  }

  /// Saved contact name, or null for a number that isn't in contacts.
  String? contactName(String number) => person(number)?.name;

  Person? person(String number) => _byKey[matcher.keyFor(number)];

  /// Contacts starred on the phone (first number only), then numbers added
  /// here, minus the ones removed here.
  List<Person> _findFavorites() {
    bool? choice(Person p) => _flagsByKey[matcher.keyFor(p.number)]?.favorite;
    final removed = {
      for (final p in people)
        if (choice(p) == false) p.contactId,
    };
    final result = <String, Person>{};
    final contactsDone = <String?>{};
    for (final p in people) {
      final starred = p.starred && !removed.contains(p.contactId) && contactsDone.add(p.contactId);
      if (starred || choice(p) == true) result.putIfAbsent(matcher.keyFor(p.number), () => p);
    }
    for (final f in _flags) {
      if (f.favorite != true) continue;
      result.putIfAbsent(
        matcher.keyFor(f.number),
        () => Person(name: matcher.pretty(f.number), number: f.number),
      );
    }
    return result.values.toList();
  }

  bool isFavorite(String number) {
    final key = matcher.keyFor(number);
    return favorites.any((p) => matcher.keyFor(p.number) == key);
  }

  Future<void> setFavorite(String number, bool on) => _setFlags(number, favorite: on);

  bool isSpam(String number) => _flagsByKey[matcher.keyFor(number)]?.spam ?? false;

  /// Marked as spam here, or blocked by Android.
  bool isSpamGroup(CallGroup g) => isSpam(g.latest.number) || g.latest.kind == CallKind.blocked;

  Future<void> setSpam(String number, bool on) => _setFlags(number, spam: on);

  Future<void> _setFlags(String number, {bool? favorite, bool? spam}) async {
    final old = _flagsByKey[matcher.keyFor(number)];
    await _db.saveFlags(
      NumberFlags(
        number: old?.number ?? number,
        favorite: favorite ?? old?.favorite,
        spam: spam ?? old?.spam ?? false,
      ),
    );
    _flags = await _db.flags();
    _rebuild();
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<Call> callsWith(String number) {
    final key = matcher.keyFor(number);
    return [
      for (final c in _calls)
        if (matcher.keyFor(c.number) == key) c,
    ];
  }

  /// Every note, newest first.
  List<Note> get allNotes => _notes;

  /// Notes about the person, not about one call.
  List<Note> notesFor(String number) => _notesByKey[matcher.keyFor(number)] ?? const [];

  List<Note> notesForCall(Call c) => _notesByCall[_callKey(c.number, c.time)] ?? const [];

  /// Notes on calls Android has since dropped from its log.
  List<Note> notesOnOldCalls(String number) {
    final key = matcher.keyFor(number);
    final current = {for (final c in callsWith(number)) _callKey(c.number, c.time)};
    return [
      for (final n in _notes)
        if (n.callTime case final t?)
          if (matcher.keyFor(n.number) == key && !current.contains(_callKey(n.number, t))) n,
    ];
  }

  String _callKey(String number, DateTime time) =>
      '${matcher.keyFor(number)}@${time.millisecondsSinceEpoch}';

  Future<void> saveNote(Note note) async {
    await _db.save(note);
    await _reloadNotes();
  }

  Future<void> deleteNote(Note note) async {
    await _db.delete(note.id!);
    await _reloadNotes();
  }

  /// Every note as text for a file. Full numbers get their country code, so
  /// they still match on a phone set to another country.
  String exportNotes() => notesToFile([
    for (final n in _notes)
      Note(
        number: switch (matcher.keyFor(n.number)) {
          final key when key.startsWith('+') => key,
          _ => n.number,
        },
        body: n.body,
        time: n.time,
        callTime: n.callTime,
      ),
  ]);

  /// Adds the notes from an exported file and keeps the ones already here.
  /// Returns how many were new. Throws a FormatException for other files.
  Future<int> importNotes(String text) async {
    String same(Note n) => [
      matcher.keyFor(n.number),
      n.time.millisecondsSinceEpoch,
      n.callTime?.millisecondsSinceEpoch,
      n.body,
    ].join('|');
    final found = notesFromFile(text);
    final seen = {for (final n in await _db.all()) same(n)};
    final added = [
      for (final n in found)
        if (seen.add(same(n))) n,
    ];
    await _db.addAll(added);
    await _reloadNotes();
    return added.length;
  }

  Future<void> _reloadNotes() async {
    _notes = await _db.all();
    _rebuild();
  }

  static IsoCode? _iso(String? code) => IsoCode.values.where((c) => c.name == code).firstOrNull;

  @override
  void dispose() {
    _contactSub?.cancel();
    super.dispose();
  }
}
