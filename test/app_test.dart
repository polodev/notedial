import 'package:calling_app/app_state.dart';
import 'package:calling_app/device.dart';
import 'package:calling_app/main.dart';
import 'package:calling_app/models.dart';
import 'package:calling_app/notes_db.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeDevice implements Device {
  bool access = true;
  Set<ChatApp> installed = {...ChatApp.values};
  bool logCleared = false;
  final log = <String>[];
  final now = DateTime.now();
  int loading = 0, maxLoading = 0;

  @override
  Future<bool> hasPhoneAccess() async => access;
  @override
  Future<bool> hasContactsAccess() async => access;
  @override
  final inCall = ValueNotifier(false);
  late void Function(String) onDial;
  @override
  Future<void> listen(void Function(String) onDial) async => this.onDial = onDial;
  @override
  Future<void> showCall() async => log.add('show call');
  @override
  Future<bool> requestPhoneAccess() async => access = true;
  @override
  Future<bool> requestContactsAccess() async => access = true;
  @override
  Future<void> openSettings() async => log.add('settings');
  @override
  Future<List<Call>> calls() async {
    loading++;
    if (loading > maxLoading) maxLoading = loading;
    await Future<void>.value();
    loading--;
    if (logCleared) return [];
    return [
      Call(number: '+8801712345678', kind: CallKind.missed, time: now),
      Call(number: '01712345678', kind: CallKind.incoming, time: now, seconds: 65),
      Call(number: '01911111111', kind: CallKind.outgoing, time: now),
      Call(number: '', kind: CallKind.incoming, time: now),
      Call(number: '121', kind: CallKind.outgoing, time: now),
    ];
  }

  @override
  Future<List<Person>> people() async => const [
    Person(
      name: 'Rahim',
      number: '+880 1712-345678',
      contactId: '1',
      label: 'Mobile',
      starred: true,
    ),
    Person(name: 'Rahim', number: '01712999999', contactId: '1', label: 'Work', starred: true),
    Person(name: 'Karim', number: '01812345678', contactId: '2'),
  ];
  @override
  Stream<void> get contactChanges => const Stream.empty();
  @override
  Future<void> openChat(ChatApp app, String digits) async {
    if (!installed.contains(app)) throw PlatformException(code: 'error');
    log.add('${app.package} $digits');
  }

  @override
  Future<void> openLink(String url) async => log.add(url);
  @override
  Future<void> openPlayStore(ChatApp app) async => log.add('store ${app.package}');
  @override
  Future<void> call(String number) async => log.add('call $number');
  @override
  Future<void> addContact(String number) async => log.add('add $number');
}

void main() {
  late FakeDevice device;
  late AppState state;
  late NotesDb db;

  setUp(() async {
    sqfliteFfiInit();
    SharedPreferences.setMockInitialValues({});
    device = FakeDevice();
    db = await NotesDb.open(factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath);
    state = AppState(device, db);
  });
  tearDown(() => db.close());

  Future<void> launch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(state.start);
    await tester.pumpWidget(CallingApp(state: state));
    await tester.pumpAndSettle();
  }

  Future<void> openFromMenu(WidgetTester tester, String item) async {
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(item));
    await tester.pumpAndSettle();
  }

  test('calls group across number formats and get the contact name', () async {
    await state.start();
    expect(state.country, IsoCode.BD);
    expect(state.recents.first.calls, hasLength(2));
    expect(state.contactName('01712345678'), 'Rahim');
    expect(state.callsWith('8801712345678'), hasLength(2));
  });

  test('a note follows the number however it is written, even after a country change', () async {
    await state.start();
    await state.saveNote(Note(number: '01712345678', body: 'Owes 500', time: DateTime(2026)));
    expect(state.notesFor('+8801712345678').single.body, 'Owes 500');
    await state.setCountry(IsoCode.US);
    expect(state.notesFor('01712345678').single.body, 'Owes 500');
    await state.setCountry(IsoCode.BD);
    expect(state.notesFor('+8801712345678').single.body, 'Owes 500');
  });

  test('overlapping refreshes never query the call log twice at once', () async {
    await Future.wait([state.start(), state.refresh(), state.refresh()]);
    expect(device.maxLoading, 1);
  });

  test('call notes stay with their call, and survive the log being cleared', () async {
    await state.start();
    final first = state.callsWith('01712345678').first;
    final other = state.callsWith('01911111111').single;
    await state.saveNote(
      Note(number: other.number, body: 'On call', time: DateTime(2026), callTime: other.time),
    );
    expect(state.notesForCall(other).single.body, 'On call');
    expect(state.notesForCall(first), isEmpty);
    expect(state.notesFor(other.number), isEmpty);
    expect(state.notesOnOldCalls(other.number), isEmpty);

    device.logCleared = true;
    await state.refresh();
    expect(state.notesOnOldCalls(other.number).single.body, 'On call');
    expect(state.allNotes, hasLength(1));
  });

  test('chat links are tied to one app', () {
    expect(
      ChatApp.whatsAppBusiness.intentUri('8801712345678'),
      'intent://send?phone=8801712345678#Intent;scheme=whatsapp;package=com.whatsapp.w4b;end',
    );
    expect(ChatApp.telegram.intentUri('88017'), contains('resolve?phone=88017#Intent;scheme=tg;'));
    expect(ChatApp.viber.intentUri('88017'), contains('number=%2B88017#Intent;scheme=viber'));
  });

  testWidgets('only WhatsApp is on by default; Settings adds others', (tester) async {
    await launch(tester);
    expect(find.text(' (2)'), findsOneWidget);
    expect(find.text('Private number'), findsOneWidget);
    // Rahim and the unsaved number; not the private caller or short code 121.
    expect(find.byTooltip('Chat on WhatsApp'), findsNWidgets(2));
    expect(find.byTooltip('Call'), findsNWidgets(3));
    for (final app in ChatApp.values.skip(1)) {
      expect(find.byTooltip('Chat on ${app.label}'), findsNothing);
    }

    await openFromMenu(tester, 'Settings');
    for (final app in ChatApp.values.skip(1)) {
      await tester.scrollUntilVisible(find.text(app.label), 80);
      await tester.tap(find.text(app.label));
    }
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    for (final app in ChatApp.values) {
      await tester.tap(find.byTooltip('Chat on ${app.label}').first);
    }
    await tester.tap(find.byTooltip('Call').first);
    expect(device.log, [
      for (final app in ChatApp.values) '${app.package} 8801712345678',
      'call +8801712345678',
    ]);

    // Remembered next time.
    final again = AppState(device, db);
    await tester.runAsync(again.start);
    expect(again.chatApps, ChatApp.values.toSet());
  });

  testWidgets('Settings links to the privacy policy and terms', (tester) async {
    await launch(tester);
    await openFromMenu(tester, 'Settings');
    for (final title in ['Privacy policy', 'Terms of service']) {
      await tester.scrollUntilVisible(
        find.text(title),
        80,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text(title));
    }
    expect(device.log, [
      'https://polodev.github.io/notedial/privacy.html',
      'https://polodev.github.io/notedial/terms.html',
    ]);
  });

  testWidgets('opens the Play Store when the chat app is missing', (tester) async {
    device.installed = {};
    await launch(tester);
    await tester.tap(find.byTooltip('Chat on WhatsApp').first);
    await tester.pumpAndSettle();
    expect(device.log, ['store com.whatsapp']);
  });

  testWidgets('note on a call shows in the list and in the Notes tab', (tester) async {
    await launch(tester);
    await tester.tap(find.text('+880 1911-111111'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add note to this call'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Wants a refund');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('No notes for this number.'), findsOneWidget);
    expect(find.text('Wants a refund'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Wants a refund'), findsOneWidget);

    await openFromMenu(tester, 'Notes');
    expect(find.text('Wants a refund'), findsOneWidget);
    expect(find.textContaining('+880 1911-111111 · Call: '), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'nothing like this');
    await tester.pumpAndSettle();
    expect(find.text('No matching notes.'), findsOneWidget);
  });

  test('favorites: starred contacts once, plus and minus the choices made here', () async {
    await state.start();
    List<String> names() => [for (final p in state.favorites) '${p.name} ${p.number}'];
    expect(names(), ['Rahim +880 1712-345678']);
    await state.setFavorite('+8801812345678', true);
    await state.setFavorite('01911111111', true);
    expect(names(), hasLength(3));
    await state.setFavorite('01712345678', false);
    expect(names(), ['Karim 01812345678', '+880 1911-111111 01911111111']);
    // Marking as spam must not disturb the favorite choice.
    await state.setSpam('01812345678', true);
    expect(state.isFavorite('01812345678'), isTrue);
  });

  testWidgets('mark as spam, then filter', (tester) async {
    await launch(tester);
    await tester.tap(find.text('+880 1911-111111'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<void>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as spam'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('Spam • '), findsOneWidget);

    await tester.ensureVisible(find.text('Non-spam'));
    await tester.tap(find.text('Non-spam'));
    await tester.pumpAndSettle();
    expect(find.text('+880 1911-111111'), findsNothing);
    expect(find.text('Rahim'), findsOneWidget);

    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Spam'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Spam'));
    await tester.pumpAndSettle();
    expect(find.text('+880 1911-111111'), findsOneWidget);
    expect(find.text('Rahim'), findsNothing);
  });

  testWidgets('search finds contacts and unsaved callers', (tester) async {
    await launch(tester);
    await tester.enterText(find.byType(TextField).first, 'kar');
    await tester.pumpAndSettle();
    expect(find.text('Karim'), findsOneWidget);
    expect(find.text('Today'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '01911');
    await tester.pumpAndSettle();
    expect(find.text('+880 1911-111111'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
  });

  testWidgets('add a note, see it in the list, delete and undo', (tester) async {
    await launch(tester);
    await tester.tap(find.text('Rahim').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Call after Eid');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Call after Eid'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete note'));
    await tester.pumpAndSettle();
    expect(find.text('Call after Eid'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Call after Eid'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Call after Eid'), findsOneWidget);
  });

  testWidgets('keypad types, deletes, matches and calls', (tester) async {
    await launch(tester);
    await tester.tap(find.byIcon(Icons.dialpad));
    await tester.pumpAndSettle();
    for (final d in ['5', '2', '7', '7']) {
      await tester.tap(find.text(d));
    }
    await tester.pump();
    await tester.tap(find.byIcon(Icons.backspace_outlined));
    await tester.pump();
    expect(find.text('527'), findsOneWidget);
    expect(find.text('Karim'), findsOneWidget); // K-A-R
    await tester.tap(find.byTooltip('Call').last);
    expect(device.log, ['call 527']);
  });

  testWidgets('asks for access first, then shows calls', (tester) async {
    device.access = false;
    await launch(tester);
    await tester.tap(find.text('Set as phone app'));
    await tester.pumpAndSettle();
    expect(find.text(' (2)'), findsOneWidget);
  });

  testWidgets('call log disappears when another phone app is chosen', (tester) async {
    await launch(tester);
    expect(state.recents, isNotEmpty);
    device.access = false;
    await tester.runAsync(state.refresh);
    await tester.pumpAndSettle();
    expect(state.recents, isEmpty);
    expect(find.text('Set as phone app'), findsOneWidget);
  });

  testWidgets('numbers from other apps land on the keypad', (tester) async {
    await launch(tester);
    await openFromMenu(tester, 'Settings');
    device.onDial('01812345678');
    await tester.pumpAndSettle();
    expect(find.text('01812345678'), findsOneWidget);
    await tester.tap(find.byTooltip('Call').last);
    expect(device.log, ['call 01812345678']);
  });

  testWidgets('shows the way back to a running call', (tester) async {
    await launch(tester);
    expect(find.text('Return to call'), findsNothing);
    device.inCall.value = true;
    await tester.pumpAndSettle();
    await tester.tap(find.text('Return to call'));
    expect(device.log, ['show call']);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await launch(tester);
    for (final app in ChatApp.values) {
      await state.setChatApp(app, true);
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.dialpad));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '01712345678');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
