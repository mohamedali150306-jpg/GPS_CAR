import 'dart:math' as math;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Your own map (picture) of the house, placed on the real world.
/// Edit only the 4 numbers below.
class HouseMap {
  static const asset = 'assets/house_map.png';   // your picture (north must be UP)

  // 1) GPS of the TOP-LEFT (north-west) corner of the picture
  static const double nwLat = 31.2001;
  static const double nwLon = 29.9187;

  // 2) Real size of the area the picture shows, in meters
  static const double widthM = 40;    // west to east
  static const double heightM = 30;   // north to south

  static LatLngBounds get bounds {
    final dLat = heightM / 111320.0;
    final dLon = widthM / (111320.0 * math.cos(nwLat * math.pi / 180));
    return LatLngBounds(
      LatLng(nwLat, nwLon),
      LatLng(nwLat - dLat, nwLon + dLon),
    );
  }

  static LatLng get center => bounds.center;
}
