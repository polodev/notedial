import 'package:android_intent_plus/android_intent.dart';
import 'package:call_log/call_log.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart' hide Note, PermissionStatus;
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
  /// opens WhatsApp Business instead. Null when [opensChat] is false.
  String? intentUri(String digits) => switch (this) {
    whatsApp ||
    whatsAppBusiness => 'intent://send?phone=$digits#Intent;scheme=whatsapp;package=$package;end',
    telegram => 'intent://resolve?phone=$digits#Intent;scheme=tg;package=$package;end',
    // Widely used but not in Viber's own docs.
    viber => 'intent://chat?number=%2B$digits#Intent;scheme=viber;package=$package;end',
    imo || weChat || line => null,
  };
}

/// Everything that talks to the phone itself. Tests swap in a fake.
class Device {
  static const _phone = MethodChannel('notedial/phone');

  /// True while a call is going on, for the "Return to call" bar.
  final inCall = ValueNotifier(false);

  /// [onDial] gets numbers other apps want on the keypad ("" for none).
  Future<void> listen(void Function(String) onDial) async {
    _phone.setMethodCallHandler((call) async {
      if (call.method == 'dial') onDial(call.arguments as String);
      if (call.method == 'inCall') inCall.value = call.arguments as bool;
    });
    inCall.value = await _phone.invokeMethod<bool>('inCall') ?? false;
    final number = await _phone.invokeMethod<String>('takeDialRequest');
    if (number != null) onDial(number);
  }

  /// Lets the user choose where to save [text]. False if they went back.
  Future<bool> saveFile(String name, String text) async =>
      await _phone.invokeMethod<bool>('saveFile', {'name': name, 'text': text}) ?? false;

  /// The text of a file the user picks, or null if they went back.
  Future<String?> openFile() => _phone.invokeMethod<String>('openFile');

  Future<void> showCall() => _phone.invokeMethod('showCall');

  /// Calling and the call log. Google only allows reading the call log while
  /// this is the phone app, so it stops when the user picks another one.
  Future<bool> hasPhoneAccess() async =>
      (await _phone.invokeMethod<bool>('isPhoneApp') ?? false) && await Permission.phone.isGranted;

  Future<bool> hasContactsAccess() => Permission.contacts.isGranted;

  /// Asks to be the phone app, then for whatever that didn't already allow.
  /// Returns false if Android will no longer show a prompt, so the user has to
  /// be sent to Settings.
  Future<bool> requestPhoneAccess() async {
    if (!(await _phone.invokeMethod<bool>('becomePhoneApp') ?? false)) return true;
    // Notifications are how an incoming call shows while the phone is in use.
    final result = await [Permission.phone, Permission.contacts, Permission.notification].request();
    return result[Permission.phone] != PermissionStatus.permanentlyDenied;
  }

  Future<bool> requestContactsAccess() async =>
      !(await Permission.contacts.request()).isPermanentlyDenied;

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
    if (app.intentUri(digits) case final uri?) return AndroidIntent.parseAndLaunch(uri);
    await Clipboard.setData(ClipboardData(text: '+$digits'));
    await _phone.invokeMethod('openApp', {
      'package': app.package,
      'message': app == ChatApp.weChat
          ? 'Number copied. In WeChat, tap + then Add Contacts, and paste it.'
          : 'Number copied. Paste it in ${app.label} search.',
    });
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

  /// Calls straight away, or opens the phone app if this isn't it.
  Future<void> call(String number) async {
    if (await hasPhoneAccess()) return _phone.invokeMethod('call', {'number': number});
    await AndroidIntent(action: 'android.intent.action.DIAL', data: telUri(number)).launch();
  }

  Future<void> addContact(String number) => AndroidIntent(
    action: 'android.intent.action.INSERT',
    type: 'vnd.android.cursor.dir/contact',
    arguments: {'phone': number},
  ).launch();
}

/// Encodes '#', so codes like *121# are dialed whole.
String telUri(String number) => 'tel:${Uri.encodeComponent(number)}';
