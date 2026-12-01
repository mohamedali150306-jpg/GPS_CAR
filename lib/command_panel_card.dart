import 'dart:async';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'app_theme.dart';
import 'car_link.dart';
import 'gps_controller.dart';

/// One button per instruction the car understands. Each button shows the
/// instruction NAME (e.g. MODE_MANUAL, GOTO, HOME_GO) so what you press is
/// exactly what is sent to the ESP32 — see CarCommand in car_link.dart.
class CommandPanelCard extends StatefulWidget {
  final CarLink link;
  final GpsController gps;
  final LatLng? mapPoint;        // point currently chosen on the map
  final VoidCallback onStop;
  const CommandPanelCard({super.key, required this.link, required this.gps, required this.mapPoint, required this.onStop});

  @override
  State<CommandPanelCard> createState() => _CommandPanelCardState();
}

class _CommandPanelCardState extends State<CommandPanelCard> {
  final List<LatLng> _route = [];
  double _speed = .6;
  Timer? _hold;

  CarLink get _l => widget.link;

  @override
  void initState() {
    super.initState();
    _l.addListener(_r);
  }

  void _r() { if (mounted) setState(() {}); }

  @override
  void dispose() {
    _hold?.cancel();
    _l.removeListener(_r);
    super.dispose();
  }

  void _say(String t) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  // press-and-hold driving: refresh DRIVE every 100 ms, STOP on release
  void _startHold(double speed, double turn) {
    _hold?.cancel();
    _l.drive(speed, turn);
    _hold = Timer.periodic(const Duration(milliseconds: 100), (_) => _l.drive(speed, turn));
  }

  void _endHold() {
    if (_hold == null) return;
    _hold!.cancel();
    _hold = null;
    _l.drive(0, 0);
  }

  Future<void> _homeSetPhone() async {
    final p = await widget.gps.phonePosition();
    if (p != null) _l.homeSet(p.latitude, p.longitude);
  }

  void _addWaypoint() {
    final p = widget.mapPoint;
    if (p == null) { _say('Tap the map to choose a point first.'); return; }
    if (_route.length >= 20) { _say('Route is full (20 points).'); return; }
    setState(() => _route.add(p));
  }

  @override
  Widget build(BuildContext context) {
    final on = _l.connected;
    final pt = widget.mapPoint;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.terminal_rounded, color: AppTheme.blueLight, size: 18),
          const SizedBox(width: 8),
          const Text('COMMANDS', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, letterSpacing: 1.2, fontSize: 13)),
          const Spacer(),
          if (_l.latched) _badge('STOPPED · send a MODE', AppTheme.yellow),
        ]),
        const SizedBox(height: 10),

        _section('SAFETY'),
        _btn(CarCommand.stop, on, widget.onStop, color: AppTheme.red, wide: true),

        _section('MODE'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _btn(CarCommand.modeIdle, on, () => _l.setMode('IDLE')),
          _btn(CarCommand.modeManual, on, () => _l.setMode('MANUAL')),
          _btn(CarCommand.modeAuto, on, () => _l.setMode('AUTO')),
        ]),

        _section('DRIVE  (hold)'),
        Row(children: [
          const Icon(Icons.speed_rounded, size: 16, color: AppTheme.blueLight),
          Expanded(
            child: Slider(
              value: _speed, min: .2, max: 1, divisions: 8,
              label: '${(_speed * 100).round()}%',
              onChanged: (v) => setState(() => _speed = v),
            ),
          ),
          Text('${(_speed * 100).round()}%', style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
        ]),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _hold_(CarCommand.driveForward, on, _speed, 0),
          _hold_(CarCommand.driveBackward, on, -_speed, 0),
          _hold_(CarCommand.turnLeft, on, 0, -_speed),
          _hold_(CarCommand.turnRight, on, 0, _speed),
        ]),

        _section('NAVIGATE'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _btn(CarCommand.gotoTarget, on && pt != null, () => _l.goTo(pt!.latitude, pt.longitude),
              sub: pt == null ? 'tap map first' : '${pt.latitude.toStringAsFixed(5)}, ${pt.longitude.toStringAsFixed(5)}'),
          _btn(const CarCommand('ADD_WAYPOINT', 'Add map point', Icons.add_location_alt_rounded), pt != null, _addWaypoint,
              sub: '${_route.length}/20 in route'),
          _btn(CarCommand.waypoints, on && _route.isNotEmpty,
              () => _l.sendWaypoints([for (final p in _route) (lat: p.latitude, lon: p.longitude)])),
          _btn(const CarCommand('CLEAR_WAYPOINTS', 'Clear route', Icons.delete_sweep_rounded), _route.isNotEmpty,
              () => setState(_route.clear)),
        ]),

        _section('HOME'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _btn(CarCommand.homeGo, on, () => _l.homeGo()),
          _btn(CarCommand.homeSetPhone, on, _homeSetPhone),
          _btn(CarCommand.homeSetCar, on, () => _l.homeSet()),
        ]),

        _section('COMPASS'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _btn(CarCommand.calibStart, on, _l.calibrate, sub: 'rotate car 15 s'),
          _btn(CarCommand.calibCancel, on, _l.calibrateCancel),
        ]),
      ]),
    );
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 6),
        child: Text(t, style: const TextStyle(color: AppTheme.textDim, fontSize: 10, letterSpacing: 1.3, fontWeight: FontWeight.w600)),
      );

  Widget _badge(String t, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: c.withOpacity(.15), borderRadius: BorderRadius.circular(8), border: Border.all(color: c)),
        child: Text(t, style: TextStyle(color: c, fontSize: 10, fontWeight: FontWeight.w700)),
      );

  Widget _face(CarCommand c, bool enabled, {Color? color, String? sub}) {
    final fg = enabled ? AppTheme.textPrimary : AppTheme.textDim;
    return Container(
      constraints: const BoxConstraints(minWidth: 104, minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: enabled ? (color ?? AppTheme.bgBlueDark) : AppTheme.bgDeep,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: enabled ? (color ?? AppTheme.borderBlue) : AppTheme.borderColor),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(c.icon, size: 20, color: fg),
        const SizedBox(width: 8),
        Flexible(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(c.name, style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
            Text(sub ?? c.label, style: TextStyle(color: enabled ? AppTheme.textMuted : AppTheme.textDim, fontSize: 10)),
          ]),
        ),
      ]),
    );
  }

  Widget _btn(CarCommand c, bool enabled, VoidCallback onTap, {Color? color, String? sub, bool wide = false}) {
    final w = InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: enabled ? onTap : null,
      child: _face(c, enabled, color: color, sub: sub),
    );
    return wide ? SizedBox(width: double.infinity, child: w) : w;
  }

  Widget _hold_(CarCommand c, bool enabled, double speed, double turn) => GestureDetector(
        onTapDown: enabled ? (_) => _startHold(speed, turn) : null,
        onTapUp: enabled ? (_) => _endHold() : null,
        onTapCancel: enabled ? _endHold : null,
        child: _face(c, enabled),
      );
}
