import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';

// Matches the supplied ESP32 firmware: HTTP GET API on port 80.
enum LinkState { disconnected, connecting, connected }

class CarCommand {
  final String name, label;
  final IconData icon;
  const CarCommand(this.name, this.label, this.icon);
  static const stop = CarCommand('STOP', 'Emergency stop', Icons.stop_circle_rounded);
  static const modeIdle = CarCommand('MODE_IDLE', 'Stop / re-arm', Icons.pause_circle_rounded);
  static const modeManual = CarCommand('MODE_MANUAL', 'Manual mode', Icons.sports_esports_rounded);
  static const modeAuto = CarCommand('MODE_GPS', 'GPS mode', Icons.auto_mode_rounded);
  static const driveForward = CarCommand('DRIVE_FORWARD', 'Forward', Icons.arrow_upward_rounded);
  static const driveBackward = CarCommand('DRIVE_BACKWARD', 'Backward', Icons.arrow_downward_rounded);
  static const turnLeft = CarCommand('TURN_LEFT', 'Pivot left', Icons.arrow_back_rounded);
  static const turnRight = CarCommand('TURN_RIGHT', 'Pivot right', Icons.arrow_forward_rounded);
  static const gotoTarget = CarCommand('GOTO', 'Go to map point', Icons.flag_rounded);
  static const waypoints = CarCommand('WAYPOINTS', 'Waypoints', Icons.route_rounded);
  static const homeGo = CarCommand('HOME_GO', 'Return home', Icons.home_rounded);
  static const homeSetPhone = CarCommand('HOME_SET_PHONE', 'Home = phone', Icons.my_location_rounded);
  static const homeSetCar = CarCommand('HOME_SET_CAR', 'Home = car here', Icons.directions_car_rounded);
  static const calibStart = CarCommand('CALIB_COMPASS_START', 'Calibrate compass', Icons.explore_rounded);
  static const calibCancel = CarCommand('CALIB_COMPASS_CANCEL', 'Cancel calibration', Icons.explore_off_rounded);
  static const heartbeat = CarCommand('STATUS_POLL', 'Status poll', Icons.favorite_rounded);
}

class CarLink extends ChangeNotifier {
  static const int port = 80;
  static const int driveMax = 255;

  LinkState state = LinkState.disconnected;
  String deviceName = '';
  bool carOnline = false, latched = false;
  String mode = 'MANUAL';
  bool hasFix = false;
  double carLat = 0, carLon = 0, heading = 0;
  int sats = 0;
  bool avoiding = false, safetyStop = false;
  String safetyReason = 'NONE';
  int? distFront, distRight, distBack, distLeft;
  int batteryPct = 0;
  double batteryVolts = 0;
  bool lowBattAlert = false;
  DateTime? lastTelemetry;
  DateTime? _lastRx;
  final List<String> logs = [];

  final HttpClient _http = HttpClient()..connectionTimeout = const Duration(seconds: 4);
  Uri? _baseUri;
  Timer? _poll, _watch;
  bool _polling = false, _disposed = false;
  int _failedPolls = 0;

  bool get connected => state == LinkState.connected;

  Future<void> connect(String host) async {
    if (connected) await disconnect();
    state = LinkState.connecting;
    notifyListeners();
    try {
      var raw = host.trim();
      if (raw.isEmpty) throw const FormatException('Enter the car IP address');
      if (!raw.contains('://')) raw = 'http://$raw';
      var uri = Uri.parse(raw);
      if (uri.host.isEmpty) throw const FormatException('Invalid car address');
      if (uri.port == 81) uri = uri.replace(port: 80);
      _baseUri = uri.replace(path: '', query: null, fragment: null);
      deviceName = uri.host + (uri.hasPort ? ':${uri.port}' : '');
      final status = await _request('/status').timeout(const Duration(seconds: 6));
      _parseStatus(status);
      state = LinkState.connected;
      carOnline = true;
      _failedPolls = 0;
      _addLog('ok', 'Connected to ESP32 HTTP API at $_baseUri');
      _poll?.cancel();
      // /status refreshes the firmware's 1-second command watchdog.
      _poll = Timer.periodic(const Duration(milliseconds: 350), (_) => _pollStatus());
      _watch?.cancel();
      _watch = Timer.periodic(const Duration(seconds: 1), (_) {
        final online = _lastRx != null && DateTime.now().difference(_lastRx!).inSeconds < 3;
        if (online != carOnline) {
          carOnline = online;
          _addLog(online ? 'ok' : 'warn', online ? 'Car responding' : 'Car not responding');
        }
      });
      notifyListeners();
    } catch (e) {
      state = LinkState.disconnected;
      carOnline = false;
      _baseUri = null;
      _addLog('warn', 'Connection failed: $e');
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    if (connected) {
      try { await _request('/stop').timeout(const Duration(seconds: 2)); } catch (_) {}
    }
    _poll?.cancel(); _poll = null;
    _watch?.cancel(); _watch = null;
    state = LinkState.disconnected;
    deviceName = '';
    carOnline = false;
    _baseUri = null;
    _lastRx = null;
    notifyListeners();
  }

  Future<Map<String, dynamic>> _request(String path, [Map<String, String>? params]) async {
    final base = _baseUri;
    if (base == null) throw StateError('Car is not connected');
    final uri = base.replace(path: path, queryParameters: params);
    final request = await _http.getUrl(uri).timeout(const Duration(seconds: 3));
    request.headers.set(HttpHeaders.acceptHeader, 'application/json, text/plain');
    final response = await request.close().timeout(const Duration(seconds: 3));
    final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 3));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('HTTP ${response.statusCode}: $body', uri: uri);
    }
    _lastRx = DateTime.now();
    _failedPolls = 0;
    if (body.trim().isEmpty || body.trim() == 'ok') return <String, dynamic>{};
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) throw const FormatException('Unexpected car response');
    return decoded;
  }

  Future<void> _pollStatus() async {
    if (!connected || _polling || _disposed) return;
    _polling = true;
    try {
      final data = await _request('/status');
      _parseStatus(data);
      if (!carOnline) { carOnline = true; notifyListeners(); }
    } catch (_) {
      _failedPolls++;
      if (_failedPolls >= 3 && carOnline) {
        carOnline = false;
        _addLog('warn', 'Car status unavailable; check Wi-Fi');
      }
    } finally { _polling = false; }
  }

  void _parseStatus(Map<String, dynamic> m) {
    final raw = '${m['mode'] ?? 'manual'}'.toLowerCase();
    mode = raw == 'gps' ? 'AUTO' : raw == 'cal' ? 'CAL' : 'MANUAL';
    hasFix = m['fix'] == 1 || m['fix'] == true;
    if (hasFix) {
      carLat = (m['lat'] as num?)?.toDouble() ?? carLat;
      carLon = (m['lon'] as num?)?.toDouble() ?? carLon;
    }
    sats = (m['sats'] as num?)?.toInt() ?? 0;
    heading = (m['heading'] as num?)?.toDouble() ?? 0;
    distFront = _cm(m['front']); distBack = _cm(m['rear']);
    distLeft = _cm(m['left']); distRight = _cm(m['right']);
    batteryVolts = (m['volts'] as num?)?.toDouble() ?? 0;
    // 3S LiPo estimate: 10.5 V low threshold and 12.6 V full.
    batteryPct = (((batteryVolts - 10.5) / 2.1) * 100).round().clamp(0, 100).toInt();
    lowBattAlert = m['low'] == 1 || m['low'] == true || (batteryVolts > 0 && batteryVolts <= 10.5);
    safetyReason = (m['obs_off'] == 1 || m['obs_off'] == true) ? 'OBSTACLE_OVERRIDE' : 'NONE';
    safetyStop = false;
    avoiding = false;
    latched = false;
    lastTelemetry = DateTime.now();
    carOnline = true;
    notifyListeners();
  }

  int? _cm(dynamic v) => v is num && v >= 0 ? v.round() : null;
  int _pwm(double v) => (v.clamp(-1.0, 1.0) * driveMax).round();

  Future<void> _send(String path, [Map<String, String>? params, String? label]) async {
    if (!connected) { _addLog('warn', 'Not connected'); return; }
    try {
      await _request(path, params);
      if (label != null) _addLog('info', 'TX -> $label');
    } catch (e) { _addLog('warn', 'Command failed ($label): $e'); }
  }

  // The L298N drives the left and right motor pairs as two skid-steer channels.
  // The firmware accepts throttle s and turn t, not independent wheel values.
  void drive(double speed, double turn) =>
      _send('/drive', {'s': '${_pwm(speed)}', 't': '${_pwm(turn)}'}, 'DRIVE');

  void driveRaw(int left, int right) {
    final l = left.clamp(-driveMax, driveMax), r = right.clamp(-driveMax, driveMax);
    final s = ((l + r) / 2).round(), t = ((l - r) / 2).round();
    _send('/drive', {'s': '$s', 't': '$t'}, 'DRIVE');
  }

  void stop() { mode = 'MANUAL'; _send('/stop', null, 'STOP'); notifyListeners(); }

  void setMode(String m) {
    if (m == 'MANUAL' || m == 'IDLE') {
      mode = 'MANUAL'; _send('/manual', null, 'MANUAL');
    } else if (m == 'AUTO' || m == 'GPS') {
      // GPS mode starts only when /go receives a target.
      mode = 'AUTO'; notifyListeners();
    } else { _addLog('warn', 'Unsupported mode: $m'); }
  }

  void goTo(double lat, double lon) {
    mode = 'AUTO';
    _send('/go', {'lat': lat.toStringAsFixed(7), 'lon': lon.toStringAsFixed(7)}, 'GOTO');
    notifyListeners();
  }

  void sendWaypoints(List<({double lat, double lon})> pts) =>
      _addLog('warn', 'Waypoint routes are not supported by this firmware.');
  void homeGo({bool log = true}) =>
      _addLog('warn', 'Stored HOME_GO is not supported; use a saved GPS place.');
  void homeSet([double? lat, double? lon, bool log = true]) =>
      _addLog('warn', 'Stored home points are not supported by this firmware.');

  // The firmware has no /home endpoint. The app can follow a moving phone
  // target by refreshing /go with the phone's latest coordinates.
  void home(double lat, double lon, {bool log = false, bool start = false}) => goTo(lat, lon);

  void calibrate() => _send('/cal', null, 'COMPASS_CALIBRATION');
  void calibrateCancel() => _send('/manual', null, 'CANCEL_COMPASS_CALIBRATION');

  void addExternalLog(String type, String msg) => _addLog(type, msg);

  void _addLog(String type, String msg) {
    final prefix = type == 'ok' ? '✓' : type == 'warn' ? '⚠' : '›';
    logs.add('$prefix $msg');
    if (logs.length > 30) logs.removeAt(0);
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel(); _watch?.cancel();
    _http.close(force: true);
    super.dispose();
  }
}