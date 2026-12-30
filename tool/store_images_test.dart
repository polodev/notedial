// Draws the store and website screenshots with made-up people.
//
//   flutter test tool/store_images_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:calling_app/app_state.dart';
import 'package:calling_app/device.dart';
import 'package:calling_app/main.dart';
import 'package:calling_app/models.dart';
import 'package:calling_app/notes_db.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class DemoDevice extends Device {
  final now = DateTime.now();
  DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));

  @override
  Future<void> listen(void Function(String) onDial) async {}
  @override
  Future<bool> hasPhoneAccess() async => true;
  @override
  Future<bool> hasContactsAccess() async => true;
  @override
  Stream<void> get contactChanges => const Stream.empty();

  @override
  Future<List<Call>> calls() async => [
    Call(number: '+12025550143', kind: CallKind.outgoing, time: ago(4), seconds: 185),
    Call(number: '+12025550178', kind: CallKind.missed, time: ago(26)),
    Call(number: '+12025550178', kind: CallKind.missed, time: ago(31)),
    Call(number: '+12025550121', kind: CallKind.incoming, time: ago(48), seconds: 64),
    Call(number: '+12025550143', kind: CallKind.incoming, time: ago(1500), seconds: 412),
    Call(number: '+12025550166', kind: CallKind.incoming, time: ago(1560), seconds: 9),
    Call(number: '+12025550143', kind: CallKind.missed, time: ago(4400)),
  ];

  @override
  Future<List<Person>> people() async => [
    for (final (i, (name, number, star)) in const [
      ('Maya Plumber', '+12025550143', false),
      ('Mum', '+12025550110', true),
      ('Omar', '+12025550132', true),
      ('Nina Office', '+12025550121', false),
    ].indexed)
      Person(name: name, number: number, contactId: '$i', label: 'Mobile', starred: star),
  ];
}

Future<void> loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await loader.load();
}

void main() {
  testWidgets('store images', (tester) async {
    final root = Platform.environment['FLUTTER_ROOT']!;
    final fonts = '$root/bin/cache/artifacts/material_fonts';
    await tester.runAsync(() async {
      await loadFont('Roboto', [
        for (final w in ['Regular', 'Medium', 'Bold']) '$fonts/Roboto-$w.ttf',
      ]);
      await loadFont('MaterialIcons', ['$fonts/MaterialIcons-Regular.otf']);
    });
    debugDisableShadows = false;
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    sqfliteFfiInit();
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    final device = DemoDevice();
    final db = await NotesDb.open(factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath);
    final state = AppState(device, db);
    await tester.runAsync(state.start);
    final calls = state.callsWith('+12025550143');
    for (final note in [
      Note(number: '+12025550143', body: 'Good price, arrives on time', time: device.ago(1400)),
      Note(
        number: '+12025550143',
        body: 'Coming Friday at 10 to fix the kitchen tap',
        time: device.ago(1),
        callTime: calls[0].time,
      ),
      Note(
        number: '+12025550143',
        body: 'Asked for photos of the leak',
        time: device.ago(1450),
        callTime: calls[1].time,
      ),
      Note(number: '+12025550121', body: 'Send the invoice before Monday', time: device.ago(40)),
    ]) {
      await state.saveNote(note);
    }
    await state.setSpam('+12025550166', true);

    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: CallingApp(state: state),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> save(String name, List<String> folders) async {
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2.625);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        for (final folder in folders) {
          File('$folder/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
        }
      });
    }

    await save('home', ['store', 'docs']);
    await tester.tap(find.text('Maya Plumber').first);
    await save('person', ['store', 'docs']);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notes'));
    await save('notes', ['store']);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.dialpad));
    await tester.pumpAndSettle();
    for (final d in ['6', '2']) {
      await tester.tap(find.text(d));
    }
    await save('keypad', ['store', 'docs']);
    debugDisableShadows = true;
    await db.close();
  });
}
