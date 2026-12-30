# NoteDial

Android dialer and call log with WhatsApp buttons and notes. Flutter, no server:
notes, favorites and spam marks stay on the phone.

## Run and test

    flutter run
    flutter analyze
    flutter test

## Release build

    flutter build apk --release --target-platform android-arm,android-arm64   # to share
    flutter build appbundle --release                                         # Play Store

Raise `version` in `pubspec.yaml` for every release.

**Back up `android/key.properties` and `android/app/release.jks`.** They are not in git.
Without them, nobody who installed the app can update it.

## Where things are

| File | What |
| --- | --- |
| `lib/device.dart` | Calls, contacts, chat apps, Play Store |
| `lib/app_state.dart` | Everything the screens show |
| `lib/phone_utils.dart` | Matches 017…, +88017… and 88017… as one number |
| `lib/notes_db.dart` | Notes, favorites, spam marks |
| `lib/screens/` | Screens |

## Before a public Play Store release

- Google allows call log access only for the phone's **default phone app**
  (https://support.google.com/googleplay/android-developer/answer/9047303).
  NoteDial isn't one yet: it still needs its own incoming and in-call screens.
- A privacy policy page and the Call Log permission declaration are required.

## Limits

- imo, WeChat and LINE have no known link that opens a chat by phone number. The number is
  copied and the app opened.
- Spam means numbers marked here, or calls Android blocked. Google's own spam list is not
  available to other apps.
