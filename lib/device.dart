import 'package:android_intent_plus/android_intent.dart';
import 'package:call_log/call_log.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart' hide Note;
import 'package:permission_handler/permission_handler.dart';

import 'models.dart';

/// Chat apps that can be switched on in Settings.
enum ChatApp {
  whatsApp('WhatsApp', 'com.whatsapp', opensChat: true),
  whatsAppBusiness('WhatsApp Business', 'com.whatsapp.w4b', opensChat: true),
  telegram('Telegram', 'org.telegram.messenger', opensChat: true),
  imo('imo', 'com.imo.android.imoim', opensChat: false),
  weChat('WeChat', 'com.tencent.mm', opensChat: false),
  viber('Viber', 'com.viber.voip', opensChat: true),
  line('LINE', 'jp.naver.line.android', opensChat: false);

  const ChatApp(this.label, this.package, {required this.opensChat});
  final String label;
  final String package;

  /// False for apps with no link that opens a chat by phone number. For those
  /// the number is copied and the app is opened, ready to paste into search.
  final bool opensChat;

  /// An `intent:` link tied to this exact app, so a missing WhatsApp never
  /// opens WhatsApp Business instead.
  String intentUri(String digits) => switch (this) {
    whatsApp ||
    whatsAppBusiness => 'intent://send?phone=$digits#Intent;scheme=whatsapp;package=$package;end',
    telegram => 'intent://resolve?phone=$digits#Intent;scheme=tg;package=$package;end',
    // Widely used but not in Viber's own docs.
    viber => 'intent://chat?number=%2B$digits#Intent;scheme=viber;package=$package;end',
    imo || weChat || line =>
      'intent:#Intent;action=android.intent.action.MAIN;'
          'category=android.intent.category.LAUNCHER;'
          'launchFlags=0x10000000;package=$package;end',
  };
}

/// Everything that talks to the phone itself. Tests swap in a fake.
class Device {
  /// Covers calling and reading the call log.
  Future<bool> hasPhoneAccess() => Permission.phone.isGranted;
  Future<bool> hasContactsAccess() => Permission.contacts.isGranted;

  /// Asks for access. Returns false if Android will no longer show the prompt,
  /// so the user has to be sent to Settings.
  Future<bool> requestAccess() async {
    final result = await [Permission.phone, Permission.contacts].request();
    return !result.values.any((s) => s.isPermanentlyDenied);
  }

  Future<void> openSettings() => openAppSettings();

  Future<List<Call>> calls() async => [
    for (final e in await CallLog.get())
      Call(
        number: e.number ?? '',
        kind: switch (e.callType) {
          CallType.incoming ||
          CallType.wifiIncoming ||
          CallType.answeredExternally => CallKind.incoming,
          CallType.outgoing || CallType.wifiOutgoing => CallKind.outgoing,
          CallType.missed => CallKind.missed,
          CallType.rejected => CallKind.rejected,
          CallType.blocked => CallKind.blocked,
          _ => CallKind.other,
        },
        time: DateTime.fromMillisecondsSinceEpoch(e.timestamp ?? 0),
        seconds: e.duration ?? 0,
        cachedName: e.name,
        sim: e.simDisplayName,
      ),
  ];

  Future<List<Person>> people() async {
    final contacts = await FlutterContacts.getAll(
      properties: {
        ContactProperty.name,
        ContactProperty.phone,
        ContactProperty.photoThumbnail,
        ContactProperty.favorite,
      },
    );
    return [
      for (final c in contacts)
        for (final p in c.phones)
          Person(
            name: c.displayName ?? p.number,
            number: p.number,
            contactId: c.id,
            label: _labelText(p.label),
            photo: c.photo?.thumbnail,
            starred: c.android?.isFavorite ?? false,
          ),
    ];
  }

  /// PhoneLabel.workMobile -> "Work mobile".
  static String _labelText(Label<PhoneLabel> label) {
    if (label.customLabel case final custom? when custom.isNotEmpty) return custom;
    final words = label.label.name.replaceAllMapped(
      RegExp('[A-Z]'),
      (m) => ' ${m[0]!.toLowerCase()}',
    );
    return words[0].toUpperCase() + words.substring(1);
  }

  /// Fires when contacts change.
  Stream<void> get contactChanges => FlutterContacts.onDatabaseChange;

  /// Throws a PlatformException when the app isn't installed.
  Future<void> openChat(ChatApp app, String digits) async {
    if (!app.opensChat) await Clipboard.setData(ClipboardData(text: '+$digits'));
    await AndroidIntent.parseAndLaunch(app.intentUri(digits));
  }

  Future<void> openPlayStore(ChatApp app) async {
    try {
      await openLink('market://details?id=${app.package}');
    } on PlatformException {
      // No Play Store on this phone.
      await openLink('https://play.google.com/store/apps/details?id=${app.package}');
    }
  }

  Future<void> openLink(String url) =>
      AndroidIntent(action: 'android.intent.action.VIEW', data: url).launch();

  /// Calls straight away, or opens the phone's own dialer if not allowed to.
  Future<void> call(String number) async => AndroidIntent(
    action: await hasPhoneAccess() ? 'android.intent.action.CALL' : 'android.intent.action.DIAL',
    data: telUri(number),
  ).launch();

  Future<void> addContact(String number) => AndroidIntent(
    action: 'android.intent.action.INSERT',
    type: 'vnd.android.cursor.dir/contact',
    arguments: {'phone': number},
  ).launch();
}

/// Encodes '#', so codes like *121# are dialed whole.
String telUri(String number) => 'tel:${Uri.encodeComponent(number)}';
