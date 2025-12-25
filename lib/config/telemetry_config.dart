class TelemetryConfig {
  const TelemetryConfig({
    required this.broker,
    required this.port,
    required this.clientId,
    required this.topic,
    this.username,
    this.password,
    this.useTls = false,
    this.keepAliveSeconds = 30,
    this.websocketPort,
    this.websocketPath,
    this.websocketProtocols,
  });

  final String broker;
  final int port;
  final String clientId;
  final String topic;
  final String? username;
  final String? password;
  final bool useTls;
  final int keepAliveSeconds;
  final int? websocketPort;
  final String? websocketPath;
  final List<String>? websocketProtocols;
}

/// Local/dev defaults. Replace with real broker values when you meet the
/// electrical engineer.
const defaultTelemetryConfig = TelemetryConfig(
  broker: '192.168.229.200', // LAN broker IP
  port: 1883, // 8883 for TLS
  clientId: 'seismic-app-client',
  topic: 'devices/quake01/telemetry',
  username: null, // set if broker requires auth
  password: null, // set if broker requires auth
  useTls: false,
  keepAliveSeconds: 30,
  websocketPort: 8081, // required for Flutter web (WebSocket port)
  websocketPath: '/', // mosquitto default path
  websocketProtocols: ['mqtt'],
);
