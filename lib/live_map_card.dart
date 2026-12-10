import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'app_theme.dart';
import 'car_link.dart';
import 'house_map.dart';
import 'gps_controller.dart';
import 'places_store.dart';

/// Live map. The car position comes from car GPS telemetry and the phone
/// position comes from the phone's location provider.
class LiveMapCard extends StatefulWidget {
  final CarLink link;
  final GpsController gps;
  final bool gpsMode;
  final double height;
  final bool showNavigationActions;
  final ValueChanged<LatLng>? onDestinationSelected;

  const LiveMapCard({
    super.key,
    required this.link,
    required this.gps,
    required this.gpsMode,
    this.height = 350,
    this.showNavigationActions = true,
    this.onDestinationSelected,
  });

  @override
  State<LiveMapCard> createState() => _LiveMapCardState();
}

class _LiveMapCardState extends State<LiveMapCard> {
  final MapController _map = MapController();
  StreamSubscription<Position>? _phoneSub;
  LatLng? _phone;
  LatLng? _destination;
  String _locationMessage = 'Getting phone location…';
  bool _mapReady = false;
  bool _didInitialCenter = false;
  static const double _focusZoom = 21;   // close zoom for a house-size map

  @override
  void initState() {
    super.initState();
    widget.link.addListener(_refresh);
    _startPhoneLocation();
  }

  @override
  void didUpdateWidget(covariant LiveMapCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.link != widget.link) {
      oldWidget.link.removeListener(_refresh);
      widget.link.addListener(_refresh);
    }
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {});
    _maybeCenterOnFirstFix();
  }

  void _maybeCenterOnFirstFix() {
    if (!_mapReady || _didInitialCenter) return;
    final target = _car ?? _phone;
    if (target == null) return;

    _didInitialCenter = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _mapReady) _map.move(target, _focusZoom);
    });
  }

  Future<void> _startPhoneLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) {
          setState(() => _locationMessage = 'Enable phone location to show phone marker');
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() => _locationMessage = 'Location permission required for phone marker');
        }
        return;
      }

      final current = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
      );
      if (mounted) {
        setState(() {
          _phone = LatLng(current.latitude, current.longitude);
          _locationMessage = 'Phone GPS active';
        });
        _maybeCenterOnFirstFix();
      }

      _phoneSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          distanceFilter: 2,
        ),
      ).listen((position) {
        if (!mounted) return;
        setState(() {
          _phone = LatLng(position.latitude, position.longitude);
          _locationMessage = 'Phone GPS active';
        });
        _maybeCenterOnFirstFix();
      }, onError: (_) {
        if (mounted) setState(() => _locationMessage = 'Phone GPS unavailable');
      });
    } catch (_) {
      if (mounted) setState(() => _locationMessage = 'Could not read phone location');
    }
  }

  LatLng? get _car {
    final link = widget.link;
    if (!link.hasFix ||
        link.carLat.abs() > 90 ||
        link.carLon.abs() > 180 ||
        (link.carLat == 0 && link.carLon == 0)) {
      return null;
    }
    return LatLng(link.carLat, link.carLon);
  }

  // The ESP32 compass reports 0° = north and increases clockwise.
  // Keep the map north-up and rotate only the car symbol.
  double get _carHeading {
    final raw = widget.link.heading;
    if (!raw.isFinite) return 0;
    return ((raw % 360) + 360) % 360;
  }

  String get _carHeadingLabel {
    final heading = _carHeading;
    const directions = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final index = ((heading + 22.5) / 45).floor() % 8;
    return '${heading.round()}° ${directions[index]}';
  }

  Widget _carMarker() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.rotate(
            angle: _carHeading * math.pi / 180,
            child: const Icon(
              Icons.navigation_rounded,
              color: AppTheme.blueLight,
              size: 30,
              shadows: [
                Shadow(color: Colors.black87, blurRadius: 5),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: AppTheme.bgPrimary.withOpacity(.9),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Text(
              'CAR',
              style: TextStyle(
                color: AppTheme.blueLight,
                fontSize: 8,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      );

  void _centerOnPhone() {
    final phone = _phone;
    if (!_mapReady || phone == null) return;
    _map.move(phone, _focusZoom);
  }

  void _centerOnCar() {
    if (!_mapReady) return;
    final car = _car;
    if (car == null) {
      final message = !widget.link.connected
          ? 'Connect to the ESP32 first.'
          : 'Car GPS fix unavailable (satellites: ${widget.link.sats}). Take the car outdoors and wait for GPS.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
      );
      return;
    }
    _map.move(car, _focusZoom);
  }

  List<Marker> _markers() {
    final result = <Marker>[];
    final car = _car;
    if (car != null) {
      result.add(Marker(
        point: car,
        width: 48,
        height: 48,
        child: _carMarker(),
      ));
    }
    if (_phone != null) {
      result.add(Marker(
        point: _phone!,
        width: 48,
        height: 48,
        child: _marker(Icons.phone_android, AppTheme.green, 'PHONE'),
      ));
    }
    if (_destination != null) {
      result.add(Marker(
        point: _destination!,
        width: 42,
        height: 48,
        child: _marker(Icons.location_on, AppTheme.red, 'DEST'),
      ));
    }
    return result;
  }

  Widget _marker(IconData icon, Color color, String label) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 28, shadows: const [
            Shadow(color: Colors.black87, blurRadius: 5),
          ]),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: AppTheme.bgPrimary.withOpacity(.9),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 8,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      );

  @override
  void dispose() {
    widget.link.removeListener(_refresh);
    _phoneSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final car = _car;
    return Container(
      height: widget.height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.borderBlue, width: .9),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              children: [
                const Icon(Icons.map_outlined, color: AppTheme.blueLight, size: 18),
                const SizedBox(width: 7),
                const Expanded(
                  child: Text(
                    'LIVE MAP',
                    style: TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                Icon(Icons.circle, size: 8, color: car != null ? AppTheme.green : AppTheme.yellow),
                const SizedBox(width: 5),
                Text(
                  car != null
                      ? 'Car GPS fix • ${widget.link.sats} sats'
                      : widget.link.connected
                          ? 'Waiting for GPS • ${widget.link.sats} sats'
                          : 'ESP32 not connected',
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 10),
                ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCameraFit: CameraFit.bounds(
                  bounds: HouseMap.bounds,
                  padding: const EdgeInsets.all(8),
                ),
                maxZoom: 23,
                backgroundColor: AppTheme.bgPrimary,
                cameraConstraint: CameraConstraint.containCenter(bounds: HouseMap.bounds),
                onMapReady: () {
                  if (!mounted) return;
                  setState(() => _mapReady = true);
                  _maybeCenterOnFirstFix();
                },
                onTap: (_, point) {
                  if (!widget.gpsMode) return;
                  setState(() => _destination = point);
                  widget.onDestinationSelected?.call(point);
                },
              ),
              children: [
                // Your own house map instead of the world map.
                OverlayImageLayer(
                  overlayImages: [
                    OverlayImage(
                      bounds: HouseMap.bounds,
                      imageProvider: const AssetImage(HouseMap.asset),
                    ),
                  ],
                ),
                if (car != null && _destination != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: [car, _destination!],
                        strokeWidth: 4,
                        color: AppTheme.blueLight,
                      ),
                    ],
                  ),
                MarkerLayer(markers: _markers()),
                Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _MapCenterButton(
                          icon: Icons.phone_android,
                          label: 'Phone',
                          tooltip: 'Center map on phone',
                          enabled: _mapReady && _phone != null,
                          onPressed: _centerOnPhone,
                        ),
                        const SizedBox(height: 6),
                        _MapCenterButton(
                          icon: Icons.directions_car_filled,
                          label: 'Car',
                          tooltip: 'Center map on car',
                          // Keep the button accessible so it can explain why
                          // the car cannot be centered when GPS has no fix.
                          enabled: _mapReady,
                          onPressed: _centerOnCar,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
                ),
              ],
            ),
          ),
          Container(
            color: AppTheme.bgDeep,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    car == null
                        ? 'Car: waiting for valid GPS telemetry'
                        : 'Car: ${car.latitude.toStringAsFixed(5)}, ${car.longitude.toStringAsFixed(5)}  •  Heading: $_carHeadingLabel',
                    style: const TextStyle(color: AppTheme.textPrimary, fontSize: 10),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                if (_phone != null)
                  const Text(
                    'Phone GPS ✓',
                    style: TextStyle(color: AppTheme.green, fontSize: 10),
                  )
                else
                  Flexible(
                    child: Text(
                      _locationMessage,
                      style: const TextStyle(color: AppTheme.yellow, fontSize: 9),
                      textAlign: TextAlign.end,
                    ),
                  ),
              ],
            ),
          ),
          if (widget.gpsMode && widget.showNavigationActions)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _destination == null
                          ? 'Tap the map to choose a destination'
                          : 'Destination: ${_destination!.latitude.toStringAsFixed(5)}, ${_destination!.longitude.toStringAsFixed(5)}',
                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 10),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _destination == null || !widget.link.connected
                        ? null
                        : () {
                            final point = _destination!;
                            widget.gps.goToPlace(
                              Place('Map destination', point.latitude, point.longitude),
                            );
                          },
                    icon: const Icon(Icons.navigation, size: 15),
                    label: const Text('TRAVEL'),
                  ),
                  IconButton(
                    tooltip: 'Return to phone',
                    onPressed: widget.link.connected ? widget.gps.goHome : null,
                    icon: const Icon(Icons.home_filled, color: AppTheme.blueLight),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MapCenterButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String tooltip;
  final bool enabled;
  final VoidCallback onPressed;

  const _MapCenterButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppTheme.bgPrimary.withOpacity(.94),
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(9),
          child: Opacity(
            opacity: enabled ? 1 : .45,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: AppTheme.blueLight, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
