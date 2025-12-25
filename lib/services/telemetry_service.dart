import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:mqtt_client/mqtt_browser_client.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import '../config/telemetry_config.dart';
import '../mock/mock_data.dart';

class TelemetryService {
  TelemetryService(this.config);

  final TelemetryConfig config;
  final _controller = StreamController<VibrationSample>.broadcast();
  MqttClient? _client;

  Stream<VibrationSample> get stream => _controller.stream;

  Future<void> connect() async {
    final path = config.websocketPath ?? '/mqtt';
    final wsPort = config.websocketPort ?? config.port;
    final wsUrl = 'ws://${config.broker}:$wsPort$path';
    final client = kIsWeb
      ? MqttBrowserClient(wsUrl, config.clientId)
      : MqttServerClient(config.broker, config.clientId);
    _client = client;
    client.port = kIsWeb ? wsPort : config.port;
    client.keepAlivePeriod = config.keepAliveSeconds;
    client.logging(on: false);
    client.onDisconnected = _onDisconnected;

    if (kIsWeb && config.websocketProtocols != null) {
      (client as MqttBrowserClient).websocketProtocols = config.websocketProtocols!;
    }

    if (config.username != null && config.password != null) {
      client.connectionMessage = MqttConnectMessage()
          .withClientIdentifier(config.clientId)
          .withWillQos(MqttQos.atLeastOnce)
          .authenticateAs(config.username!, config.password!);
    } else {
      client.connectionMessage = MqttConnectMessage()
          .withClientIdentifier(config.clientId)
          .withWillQos(MqttQos.atLeastOnce);
    }

    try {
      await client.connect();
    } catch (e) {
      _controller.addError('MQTT connect error: $e');
      client.disconnect();
      rethrow;
    }

    if (client.connectionStatus?.state != MqttConnectionState.connected) {
      _controller.addError(
        'MQTT failed: ${client.connectionStatus?.state.toString()}',
      );
      client.disconnect();
      return;
    }

    client.subscribe(config.topic, MqttQos.atLeastOnce);
    client.updates?.listen(_onMessage);
  }

  void _onMessage(List<MqttReceivedMessage<MqttMessage?>>? events) {
    if (events == null) return;
    for (final msg in events) {
      final payload = msg.payload as MqttPublishMessage;
      final bytes = payload.payload.message;
      final text = utf8.decode(bytes);
      try {
        final map = jsonDecode(text) as Map<String, dynamic>;
        final ts = map['ts'] as int?;
        final mag = (map['mag'] as num?)?.toDouble();
        if (ts == null || mag == null) continue;
        _controller.add(
          VibrationSample(
            timestamp: DateTime.fromMillisecondsSinceEpoch(ts),
            magnitude: mag,
          ),
        );
      } catch (e) {
        // Try to normalize unquoted keys to JSON (e.g., {ts:...,mag:...}).
        final normalized = _tryNormalizeToJson(text);
        if (normalized != null) {
          try {
            final map = jsonDecode(normalized) as Map<String, dynamic>;
            final ts = map['ts'] as int?;
            final mag = (map['mag'] as num?)?.toDouble();
            if (ts != null && mag != null) {
              _controller.add(
                VibrationSample(
                  timestamp: DateTime.fromMillisecondsSinceEpoch(ts),
                  magnitude: mag,
                ),
              );
              continue;
            }
          } catch (_) {}
        }
        // Last resort: relaxed parser.
        final loose = _tryParseLooseTelemetry(text);
        if (loose != null) {
          _controller.add(loose);
        } else {
          // Drop bad payloads quietly to avoid spamming the UI with snackbars.
          debugPrint('MQTT parse skip: $e | payload: $text');
        }
      }
    }
  }

  // Accepts relaxed payloads like {ts:1735030000000,mag:2.5}
  VibrationSample? _tryParseLooseTelemetry(String text) {
    final t = text.trim();
    if (!t.startsWith('{') || !t.endsWith('}')) return null;
    final inner = t.substring(1, t.length - 1);
    final parts = inner.split(',');
    final kv = <String, String>{};
    for (final p in parts) {
      final idx = p.indexOf(':');
      if (idx <= 0) return null;
      final key = p.substring(0, idx).trim();
      final val = p.substring(idx + 1).trim();
      kv[key] = val;
    }
    final tsStr = kv['ts'];
    final magStr = kv['mag'];
    if (tsStr == null || magStr == null) return null;
    final ts = int.tryParse(tsStr);
    final mag = double.tryParse(magStr);
    if (ts == null || mag == null) return null;
    return VibrationSample(
      timestamp: DateTime.fromMillisecondsSinceEpoch(ts),
      magnitude: mag,
    );
  }

  // Convert {ts:...,mag:...} into {"ts":...,"mag":...}
  String? _tryNormalizeToJson(String text) {
    final t = text.trim();
    if (!t.startsWith('{') || !t.endsWith('}')) return null;
    final re = RegExp(r'([\{,]\s*)([A-Za-z_][A-Za-z0-9_]*)\s*:\s*');
    final normalized = t.replaceAllMapped(re, (m) => '${m.group(1)}"${m.group(2)}": ');
    return normalized;
  }

  void _onDisconnected() {
    _controller.addError('MQTT disconnected');
  }

  Future<void> disconnect() async {
    _client?.disconnect();
    _client = null;
  }

  Future<void> dispose() async {
    await disconnect();
    await _controller.close();
  }
}
