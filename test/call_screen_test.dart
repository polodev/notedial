import 'package:calling_app/call_controls.dart';
import 'package:calling_app/call_screen.dart';
import 'package:calling_app/models.dart';
import 'package:calling_app/notes_db.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeControls implements CallControls {
  late void Function(CallInfo) push;
  final log = <String>[];

  @override
  Future<void> listen(void Function(CallInfo) onChange) async => push = onChange;
  @override
  Future<void> send(String action, [Map<String, Object?> args = const {}]) async =>
      log.add('$action $args');
}

final started = DateTime(2026, 12, 30, 12, 34);

Map<String, Object?> line(
  String state, {
  int id = 1,
  String number = '+8801712345678',
  String? name,
}) => {
  'id': id,
  'state': state,
  'number': number,
  'name': name,
  'createdAt': started.millisecondsSinceEpoch,
  'connectedAt': 0,
  'canHold': true,
};

void main() {
  late FakeControls controls;
  late NotesDb db;

  setUp(() async {
    sqfliteFfiInit();
    SharedPreferences.setMockInitialValues({'lastCountry': 'BD'});
    controls = FakeControls();
    db = await NotesDb.open(factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath);
    await db.save(Note(number: '01712345678', body: 'Owes 500', time: DateTime(2026)));
  });
  tearDown(() => db.close());

  Future<void> show(
    WidgetTester tester,
    List<Map<String, Object?>> lines, {
    Map<String, Object?> extra = const {},
  }) async {
    controls.push(CallInfo.fromMap({'calls': lines, ...extra}));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> open(WidgetTester tester, {Future<NotesDb> Function()? openNotes}) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(CallApp(controls: controls, openNotes: openNotes ?? () async => db));
  }

  testWidgets('incoming call: name, notes, answer and decline', (tester) async {
    await open(tester);
    await show(tester, [line('ringing', name: 'Rahim')]);
    expect(find.text('Incoming call'), findsOneWidget);
    expect(find.text('Rahim'), findsOneWidget);
    expect(find.text('Owes 500'), findsOneWidget);
    await tester.tap(find.byTooltip('Answer'));
    await tester.tap(find.byTooltip('Decline'));
    expect(controls.log, ['answer {id: 1}', 'hangUp {id: 1}']);
  });

  testWidgets('notes stay hidden while the phone is locked', (tester) async {
    await open(tester);
    await show(tester, [line('ringing')], extra: {'locked': true});
    expect(find.text('Owes 500'), findsNothing);
    expect(find.text('Unlock to see your notes'), findsOneWidget);
    expect(find.byTooltip('Answer'), findsOneWidget);
  });

  testWidgets('answering still works when notes cannot be read', (tester) async {
    await open(tester, openNotes: () async => throw StateError('broken'));
    await show(tester, [line('ringing')]);
    await tester.tap(find.byTooltip('Answer'));
    expect(controls.log, ['answer {id: 1}']);
  });

  testWidgets('two SIMs: asks which one', (tester) async {
    await open(tester);
    await show(
      tester,
      [line('chooseSim')],
      extra: {
        'sims': ['airtel', 'Grameenphone'],
      },
    );
    await tester.tap(find.text('Always use this SIM'));
    await tester.pump();
    await tester.tap(find.text('Grameenphone'));
    expect(controls.log, ['chooseSim {id: 1, index: 1, always: true}']);
    expect(find.byTooltip('End'), findsOneWidget);
  });

  testWidgets('buttons during a call', (tester) async {
    await open(tester);
    await show(tester, [line('active')], extra: {'route': 1, 'routes': 9});
    for (final b in ['Mute', 'Speaker', 'Hold', 'Add call', 'Keypad']) {
      await tester.tap(find.byTooltip(b));
      await tester.pump();
    }
    await tester.tap(find.text('5'));
    await tester.tap(find.byTooltip('End'));
    expect(controls.log, [
      'mute {id: 1, on: true}',
      'route {id: 1, route: 8}',
      'hold {id: 1, on: true}',
      'addCall {id: 1}',
      'tone {id: 1, key: 5}',
      'hangUp {id: 1}',
    ]);
  });

  testWidgets('a note survives the other person hanging up, and is tied to the call', (
    tester,
  ) async {
    await open(tester);
    await show(tester, [line('active')]);
    await tester.tap(find.byTooltip('Note'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Pay on Friday');
    await show(tester, []);
    expect(find.text('Call ended'), findsOneWidget);
    expect(find.text('Pay on Friday'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(controls.log, ['keepOpen {id: 1, on: true}', 'keepOpen {id: 1, on: false}']);
    final note = (await tester.runAsync(db.all))!.first;
    expect(note.body, 'Pay on Friday');
    expect(note.callTime, started);
  });

  testWidgets('a second call can be answered while writing a note', (tester) async {
    await open(tester);
    await show(tester, [line('active')]);
    await tester.tap(find.byTooltip('Note'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Half a note');
    await show(tester, [line('ringing', id: 2, number: '01911111111'), line('active')]);
    await tester.tap(find.byTooltip('Answer'));
    expect(controls.log.last, 'answer {id: 2}');
    await show(tester, [line('active', id: 2, number: '01911111111'), line('holding')]);
    expect(find.text('Half a note'), findsOneWidget);
    await tester.tap(find.text('Swap'));
    expect(controls.log.last, 'hold {id: 1, on: false}');
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    await show(tester, [line('ringing', name: 'A very long name that needs two lines')]);
    expect(tester.takeException(), isNull);
    await show(tester, [line('active'), line('holding', id: 2)]);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.byTooltip('End')).bottom, lessThan(720));
    await tester.tap(find.byTooltip('Keypad'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
