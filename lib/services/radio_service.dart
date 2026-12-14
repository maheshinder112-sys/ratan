import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../plans.dart';

/// Team walkie-talkie. Everyone on the same team joins one Agora voice
/// channel; the mic is only sent while the Talk button is held down.
/// The Agora App ID lives in Firestore (config/app.agoraAppId) so the admin
/// can add or change it without a new APK.
class TeamRadio {
  TeamRadio._();
  static final TeamRadio instance = TeamRadio._();

  RtcEngine? _engine;
  String? _channel;
  bool _starting = false;

  /// Agora uids of people talking right now.
  final talking = ValueNotifier<Set<int>>({});
  final ready = ValueNotifier<bool>(false);
  final talkingMe = ValueNotifier<bool>(false);
  final speakerOn = ValueNotifier<bool>(true);
  String? error;

  /// Stable number for a Firebase uid (FNV-1a, 31 bits).
  static int agoraUid(String uid) {
    var h = 0x811c9dc5;
    for (final c in uid.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xffffffff;
    }
    final v = h & 0x7fffffff;
    return v == 0 ? 1 : v;
  }

  static Future<String> appId() async {
    try {
      final d = (await appConfigRef.get()).data() ?? {};
      return ((d['agoraAppId'] ?? '') as String).trim();
    } catch (_) {
      return '';
    }
  }

  /// Joins [channel] (leaves any other channel first).
  Future<void> join(String channel, String myUid) async {
    if (_channel == channel || _starting) return;
    _starting = true;
    try {
      if (_channel != null) await leave();
      final cfg = (await appConfigRef.get()).data() ?? {};
      if (cfg['radioOff'] == true) {
        error = 'Team radio is turned off right now.';
        return;
      }
      final id = ((cfg['agoraAppId'] ?? '') as String).trim();
      if (id.isEmpty) {
        error = 'Radio is not set up yet. The admin needs to add the Agora App ID.';
        return;
      }
      final mic = await Permission.microphone.request();
      if (!mic.isGranted) {
        error = 'Allow the microphone to use the radio.';
        return;
      }
      final e = createAgoraRtcEngine();
      await e.initialize(RtcEngineContext(
        appId: id,
        channelProfile: ChannelProfileType.channelProfileCommunication,
      ));
      e.registerEventHandler(RtcEngineEventHandler(
        onJoinChannelSuccess: (_, __) => ready.value = true,
        onLeaveChannel: (_, __) => ready.value = false,
        onError: (err, msg) => debugPrint('radio error $err $msg'),
        onAudioVolumeIndication: (_, speakers, __, ___) {
          final now = <int>{};
          for (final s in speakers) {
            final u = s.uid ?? 0;
            if (u != 0 && (s.volume ?? 0) > 20) now.add(u);
          }
          if (!setEquals(now, talking.value)) talking.value = now;
        },
      ));
      await e.enableAudio();
      await e.setAudioProfile(
        profile: AudioProfileType.audioProfileSpeechStandard,
        scenario: AudioScenarioType.audioScenarioChatroom,
      );
      await e.enableAudioVolumeIndication(interval: 300, smooth: 3, reportVad: false);
      await e.setDefaultAudioRouteToSpeakerphone(true);
      await e.joinChannel(
        token: '',
        channelId: channel,
        uid: agoraUid(myUid),
        options: ChannelMediaOptions(
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          publishMicrophoneTrack: true,
          autoSubscribeAudio: true,
        ),
      );
      await e.muteLocalAudioStream(true);
      await e.muteAllRemoteAudioStreams(!speakerOn.value);
      _engine = e;
      _channel = channel;
      error = null;
    } catch (e) {
      error = 'Radio could not connect.';
      debugPrint('radio join failed: $e');
    } finally {
      _starting = false;
    }
  }

  Future<void> talk(bool on) async {
    final e = _engine;
    if (e == null) return;
    talkingMe.value = on;
    try {
      await e.muteLocalAudioStream(!on);
    } catch (_) {}
  }

  Future<void> toggleSpeaker() async {
    speakerOn.value = !speakerOn.value;
    try {
      await _engine?.muteAllRemoteAudioStreams(!speakerOn.value);
    } catch (_) {}
  }

  Future<void> leave() async {
    final e = _engine;
    _engine = null;
    _channel = null;
    ready.value = false;
    talkingMe.value = false;
    talking.value = {};
    if (e == null) return;
    try {
      await e.leaveChannel();
      await e.release();
    } catch (_) {}
  }
}
