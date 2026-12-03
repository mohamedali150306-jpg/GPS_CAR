import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Link: phone (hotspot) <──Wi-Fi──> car ESP32  (WebSocket server, ws://<ip>:81)
//
// Protocol = firmware F10 (comms.cpp, proto v1). One JSON object per frame.
//
//   app -> car   {"type":"heartbeat","seq":n,"t":ms}        every 500 ms
//                {"type":"stop"}
//                {"type":"mode","mode":"IDLE|MANUAL|AUTO"}   (also re-arms a STOP latch)
//                {"type":"drive","left":-255..255,"right":-255..255}   refresh < 500 ms
//                {"type":"goto","lat":..,"lon":..}
//                {"type":"waypoints","points":[{"lat":..,"lon":..},...]}   1..20
//                {"type":"home","action":"go|set"[,"lat":..,"lon":..]}
//                {"type":"calibration","target":"compass","action":"start|cancel"}
//   car -> app   hello, heartbeat, heartbeat_ack, ack, error, event, telemetry
// ─────────────────────────────────────────────────────────────────────────────

enum LinkState { disconnected, connecting, connected }

/// Every instruction the app can send. [name] is the instruction name shown on
/// its button and written to the log; [json] is what really goes to the ESP.
class CarCommand {
  final String name;
  final String label;
  final IconData icon;
  const CarCommand(this.name, this.label, this.icon);

  static const stop = CarCommand('STOP', 'Emergency stop', Icons.stop_circle_rounded);
  static const modeIdle = CarCommand('MODE_IDLE', 'Idle / re-arm', Icons.pause_circle_rounded);
  static const modeManual = CarCommand('MODE_MANUAL', 'Manual mode', Icons.sports_esports_rounded);
  static const modeAuto = CarCommand('MODE_AUTO', 'Auto mode', Icons.auto_mode_rounded);
  static const driveForward = CarCommand('DRIVE_FORWARD', 'Forward', Icons.arrow_upward_rounded);
  static const driveBackward = CarCommand('DRIVE_BACKWARD', 'Backward', Icons.arrow_downward_rounded);
  static const turnLeft = CarCommand('TURN_LEFT', 'Pivot left', Icons.arrow_back_rounded);
  static const turnRight = CarCommand('TURN_RIGHT', 'Pivot right', Icons.arrow_forward_rounded);
  static const gotoTarget = CarCommand('GOTO', 'Go to map point', Icons.flag_rounded);
  static const waypoints = CarCommand('WAYPOINTS', 'Send route', Icons.route_rounded);
  static const homeGo = CarCommand('HOME_GO', 'Return home', Icons.home_rounded);
  static const homeSetPhone = CarCommand('HOME_SET_PHONE', 'Home = phone', Icons.my_location_rounded);
  static const homeSetCar = CarCommand('HOME_SET_CAR', 'Home = car here', Icons.directions_car_rounded);
  static const calibStart = CarCommand('CALIB_COMPASS_START', 'Calibrate compass', Icons.explore_rounded);
  static const calibCancel = CarCommand('CALIB_COMPASS_CANCEL', 'Cancel calibration', Icons.explore_off_rounded);
  static const heartbeat = CarCommand('HEARTBEAT', 'Heartbeat', Icons.favorite_rounded);
}

class CarLink extends ChangeNotifier {
  static const int port = 81;
  static const int driveMax = 255;

  // ── link state ────────────────────────────────────────────────────────────
  LinkState state      = LinkState.disconnected;
  String    deviceName = '';          // host we are connected to
  bool      carOnline  = false;       // heartbeat / telemetry seen in the last 3 s
  bool      latched    = false;       // car is stopped and needs a MODE command

  // ── telemetry from the car ────────────────────────────────────────────────
  String mode        = 'IDLE';        // IDLE | MANUAL | AUTO | AVOID | FAULT
  bool   hasFix      = false;
  double carLat      = 0;
  double carLon      = 0;
  int    sats        = 0;
  double heading     = 0;
  bool   avoiding    = false;         // mode == AVOID
  bool   safetyStop  = false;
  String safetyReason = 'NONE';
  int?   distFront;
  int?   distRight;
  int?   distBack;
  int?   distLeft;
  int    batteryPct   = 0;
  double batteryVolts = 0;
  bool   lowBattAlert = false;
  DateTime? lastTelemetry;
  DateTime? _lastRx;

  final List<String> logs = [];

  WebSocketChannel? _ch;
  StreamSubscription? _sub;
  Timer? _heartbeat;
  Timer? _watch;
  int _seq = 0;
  final Stopwatch _clock = Stopwatch()..start();

  bool get connected => state == LinkState.connected;

  // ── connect / disconnect ──────────────────────────────────────────────────
  Future<void> connect(String host) async {
    if (state != LinkState.disconnected) await disconnect();
    state = LinkState.connecting;
    notifyListeners();
    try {
      final ch = WebSocketChannel.connect(Uri.parse('ws://$host:$port'));
      await ch.ready.timeout(const Duration(seconds: 6));
      _ch = ch;
      deviceName = host;
      state = LinkState.connected;
      _addLog('ok', 'Connected to ws://$host:$port');
      _sub = ch.stream.listen(_onFrame, onError: (_) {
        _addLog('warn', 'Link error');
        _handleDisconnect();
      }, onDone: () {
        _addLog('warn', 'Link closed');
        _handleDisconnect();
      });

      // Car stops by itself if it hears no heartbeat for 1.5 s.
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (connected) {
          _tx({'type': 'heartbeat', 'seq': ++_seq, 't': _clock.elapsedMilliseconds},
              CarCommand.heartbeat, log: false);
        }
      });
      _watch?.cancel();
      _watch = Timer.periodic(const Duration(seconds: 1), (_) {
        final r = _lastRx;
        final on = r != null && DateTime.now().difference(r).inMilliseconds < 3000;
        if (on != carOnline) {
          carOnline = on;
          _addLog(on ? 'ok' : 'warn', on ? 'Car online' : 'Car not responding');
        }
      });
      notifyListeners();
    } catch (e) {
      state = LinkState.disconnected;
      _addLog('warn', 'Failed to connect: $e');
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    if (connected) stop();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    _handleDisconnect();
  }

  void _handleDisconnect() {
    _heartbeat?.cancel();
    _heartbeat = null;
    _watch?.cancel();
    _watch = null;
    _sub?.cancel();
    _sub = null;
    _ch?.sink.close();
    _ch = null;
    state = LinkState.disconnected;
    deviceName = '';
    carOnline = false;
    latched = false;
    mode = 'IDLE';
    hasFix = false;
    avoiding = false;
    safetyStop = false;
    lowBattAlert = false;
    batteryPct = 0;
    batteryVolts = 0;
    distFront = distRight = distBack = distLeft = null;
    _lastRx = null;
    lastTelemetry = null;
    notifyListeners();
  }

  // ── sending ───────────────────────────────────────────────────────────────
  void _tx(Map<String, dynamic> msg, CarCommand cmd, {bool log = true}) {
    final ch = _ch;
    if (!connected || ch == null) {
      if (log) _addLog('warn', 'Not connected');
      return;
    }
    try {
      ch.sink.add(jsonEncode(msg));
      if (log) _addLog('info', 'TX → ${cmd.name}');
    } catch (_) {
      _addLog('warn', 'Send failed');
    }
  }

  int _pwm(double v) => (v.clamp(-1.0, 1.0) * driveMax).round();

  /// Manual driving. speed/turn in -1..1, turn > 0 = right. Call every 100 ms
  /// while a button is held (the car stops by itself after 500 ms of silence).
  void drive(double speed, double turn) {
    final l = _pwm(speed + turn);
    final r = _pwm(speed - turn);
    final cmd = (speed > 0)
        ? CarCommand.driveForward
        : (speed < 0)
            ? CarCommand.driveBackward
            : (turn < 0 ? CarCommand.turnLeft : CarCommand.turnRight);
    _tx({'type': 'drive', 'left': l, 'right': r}, cmd, log: false);
  }

  /// Raw left/right in -255..255 (for sliders or a joystick).
  void driveRaw(int left, int right) => _tx(
      {'type': 'drive', 'left': left.clamp(-driveMax, driveMax), 'right': right.clamp(-driveMax, driveMax)},
      CarCommand.driveForward, log: false);

  void stop() => _tx({'type': 'stop'}, CarCommand.stop);

  void setMode(String m) {
    final cmd = m == 'MANUAL' ? CarCommand.modeManual : m == 'AUTO' ? CarCommand.modeAuto : CarCommand.modeIdle;
    _tx({'type': 'mode', 'mode': m}, cmd);
  }

  void goTo(double lat, double lon) => _tx(
      {'type': 'goto', 'lat': double.parse(lat.toStringAsFixed(7)), 'lon': double.parse(lon.toStringAsFixed(7))},
      CarCommand.gotoTarget);

  void sendWaypoints(List<({double lat, double lon})> pts) => _tx({
        'type': 'waypoints',
        'points': [for (final p in pts) {'lat': double.parse(p.lat.toStringAsFixed(7)), 'lon': double.parse(p.lon.toStringAsFixed(7))}],
      }, CarCommand.waypoints);

  /// Start going home (to the stored home point).
  void homeGo({bool log = true}) =>
      _tx({'type': 'home', 'action': 'go'}, CarCommand.homeGo, log: log);

  /// Store a home point. With lat/lon = that position; without = where the car is now.
  void homeSet([double? lat, double? lon, bool log = true]) {
    final m = <String, dynamic>{'type': 'home', 'action': 'set'};
    if (lat != null && lon != null) {
      m['lat'] = double.parse(lat.toStringAsFixed(7));
      m['lon'] = double.parse(lon.toStringAsFixed(7));
    }
    _tx(m, lat == null ? CarCommand.homeSetCar : CarCommand.homeSetPhone, log: log);
  }

  /// Compatibility wrapper used by the "return to phone" logic: update the
  /// home point to the phone position, optionally start the trip.
  void home(double lat, double lon, {bool log = false, bool start = false}) {
    homeSet(lat, lon, log);
    if (start) homeGo(log: log);
  }

  void calibrate() => _tx({'type': 'calibration', 'target': 'compass', 'action': 'start'}, CarCommand.calibStart);
  void calibrateCancel() => _tx({'type': 'calibration', 'target': 'compass', 'action': 'cancel'}, CarCommand.calibCancel);

  // ── receiving ─────────────────────────────────────────────────────────────
  int? _cm(dynamic v) => (v is num && v >= 0) ? v.round() : null;

  void _onFrame(dynamic data) {
    if (data is! String) return;
    _lastRx = DateTime.now();
    if (!carOnline) { carOnline = true; notifyListeners(); }
    Map<String, dynamic> m;
    try {
      final j = jsonDecode(data);
      if (j is! Map<String, dynamic>) return;
      m = j;
    } catch (_) {
      return;
    }
    switch (m['type']) {
      case 'telemetry':
        _parseTelemetry(m);
        break;
      case 'hello':
        latched = m['latched'] == true;
        _addLog('ok', 'Car firmware ${m['fw']} (proto ${m['proto']})${latched ? ' — stopped, send a MODE' : ''}');
        notifyListeners();
        break;
      case 'heartbeat':
        latched = m['latched'] == true;
        notifyListeners();
        break;
      case 'ack':
        if (m['for'] != 'drive' && m['for'] != 'heartbeat') _addLog('ok', 'ACK ← ${m['for']}');
        break;
      case 'error':
        _addLog('warn', 'Car rejected ${m['for']}: ${m['msg']} (${m['code']})');
        break;
      case 'event':
        _parseEvent('${m['name']}', '${m['detail'] ?? m['reason'] ?? ''}');
        break;
    }
  }

  void _parseTelemetry(Map<String, dynamic> m) {
    final g = m['gps'];
    if (g is Map) {
      hasFix = g['fix'] == true;
      sats = (g['sats'] as num?)?.toInt() ?? sats;
      if (hasFix) {
        carLat = (g['lat'] as num?)?.toDouble() ?? carLat;
        carLon = (g['lon'] as num?)?.toDouble() ?? carLon;
      }
    }
    heading = (m['heading'] as num?)?.toDouble() ?? heading;
    final b = m['battery'];
    if (b is Map) {
      batteryVolts = (b['v'] as num?)?.toDouble() ?? batteryVolts;
      batteryPct = ((b['pct'] as num?)?.toInt() ?? batteryPct).clamp(0, 100).toInt();
      lowBattAlert = b['low'] == true;
    }
    final d = m['dist'];
    if (d is Map) {
      distFront = _cm(d['front']);
      distBack  = _cm(d['rear']);
      distLeft  = _cm(d['left']);
      distRight = _cm(d['right']);
    }
    mode = '${m['mode'] ?? mode}';
    avoiding = mode == 'AVOID';
    final s = m['safety'];
    if (s is Map) {
      final r = '${s['reason'] ?? 'NONE'}';
      if (r != safetyReason && r != 'NONE') _addLog('warn', 'Safety: $r');
      safetyStop = s['stop'] == true;
      safetyReason = r;
    }
    final l = m['link'];
    if (l is Map) latched = l['latched'] == true;
    carOnline = true;
    lastTelemetry = DateTime.now();
    notifyListeners();
  }

  void _parseEvent(String name, String reason) {
    switch (name) {
      case 'failsafe':
        _addLog('warn', 'Failsafe: $reason — send a MODE to re-arm');
        latched = true;
        break;
      case 'drive_timeout':
        _addLog('warn', 'Drive not refreshed — car stopped');
        break;
      default:
        _addLog('info', 'EVENT ← $name $reason');
    }
    notifyListeners();
  }

  // ── log ───────────────────────────────────────────────────────────────────
  void _addLog(String type, String msg) {
    final prefix = type == 'ok' ? '✓' : type == 'warn' ? '⚠' : '›';
    logs.add('$prefix $msg');
    if (logs.length > 30) logs.removeAt(0);
    notifyListeners();
  }

  void addExternalLog(String type, String msg) => _addLog(type, msg);

  @override
  void dispose() {
    _heartbeat?.cancel();
    _watch?.cancel();
    _sub?.cancel();
    _ch?.sink.close();
    super.dispose();
  }
}
