import 'package:flutter/services.dart';

enum LineState { ringing, chooseSim, dialing, active, holding, ended }

/// One call, as described by Calls.kt.
class Line {
  Line.fromMap(Map<Object?, Object?> m)
    : id = m['id']! as int,
      state = LineState.values.byName(m['state']! as String),
      number = m['number'] as String? ?? '',
      name = m['name'] as String?,
      photo = m['photo'] as Uint8List?,
      sim = m['sim'] as String?,
      connectedAt = _time(m['connectedAt']),
      createdAt = _time(m['createdAt']),
      canHold = m['canHold'] == true,
      canMerge = m['canMerge'] == true;

  final int id;
  final LineState state;
  final String number;
  final String? name;
  final Uint8List? photo;
  final String? sim;
  final DateTime? connectedAt;

  /// The call's time in the call log. Null before Android 8.
  final DateTime? createdAt;
  final bool canHold, canMerge;

  static DateTime? _time(Object? ms) =>
      ms is int && ms > 0 ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
}

/// All current calls, the most important first.
class CallInfo {
  CallInfo.fromMap(Map<Object?, Object?> m)
    : locked = m['locked'] == true,
      muted = m['muted'] == true,
      route = m['route'] as int? ?? earpiece,
      routes = m['routes'] as int? ?? earpiece,
      sims = [for (final s in m['sims'] as List? ?? []) s as String],
      lines = [for (final c in m['calls'] as List? ?? []) Line.fromMap(c as Map)];

  final bool locked, muted;
  final int route, routes;
  final List<String> sims;
  final List<Line> lines;

  // Android's CallAudioState numbers.
  static const earpiece = 1, bluetooth = 2, wired = 4, speaker = 8, wiredOrEarpiece = 5;
}

/// Talks to the calls in Kotlin. Tests swap in a fake.
class CallControls {
  static const _channel = MethodChannel('notedial/calls');

  /// Reports the current calls now and on every change.
  Future<void> listen(void Function(CallInfo) onChange) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'state') onChange(CallInfo.fromMap(call.arguments as Map));
    });
    onChange(CallInfo.fromMap((await _channel.invokeMethod<Map>('state'))!));
  }

  Future<void> send(String action, [Map<String, Object?> args = const {}]) =>
      _channel.invokeMethod(action, args);
}
