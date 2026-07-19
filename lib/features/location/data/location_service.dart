/// Purpose: Lets Sophie know where the user is (city/region/country) so she can
/// be context-aware — weather, "near me", local plans. Requests the OS location
/// permission on demand, gets a position, and reverse-geocodes it to a place.
/// The result is cached so we don't hit GPS on every message.
/// Responsibilities: request permission; fetch + reverse-geocode; cache.
/// Dependencies: geolocator, geocoding, core Result.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/result/failure.dart';
import '../../../core/result/result.dart';

final locationServiceProvider =
    Provider<LocationService>((ref) => LocationService());

/// A resolved device location.
class DeviceLocation {
  const DeviceLocation({
    required this.latitude,
    required this.longitude,
    this.city,
    this.region,
    this.country,
  });

  final double latitude;
  final double longitude;
  final String? city;
  final String? region;
  final String? country;

  /// A short human description, e.g. "San Francisco, California, US".
  String get label => [city, region, country]
      .where((p) => p != null && p.isNotEmpty)
      .join(', ');
}

class LocationService {
  DeviceLocation? _cached;

  /// The last resolved location without touching GPS (null if never fetched).
  DeviceLocation? get cached => _cached;

  /// Requests permission if needed, gets the location, reverse-geocodes it, and
  /// caches the result. Surfaces a typed failure the UI can explain.
  Future<Result<DeviceLocation>> requestAndFetch() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return const Err(PermissionFailure(
          'Location services are off. Turn them on in Settings.'));
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return const Err(PermissionFailure(
          'Location access is off. Enable it for Sophie in Settings.'));
    }

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.low),
      );
      final location = await _resolve(pos.latitude, pos.longitude);
      _cached = location;
      return Success(location);
    } catch (e) {
      return Err(NetworkFailure('Could not get your location: $e'));
    }
  }

  /// Best-effort current location for background context (uses last-known first,
  /// so it's fast and doesn't block). Returns null if unavailable/denied.
  Future<DeviceLocation?> currentQuiet() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return _cached;
      }
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        _cached = await _resolve(last.latitude, last.longitude);
        return _cached;
      }
      return _cached;
    } catch (_) {
      return _cached;
    }
  }

  Future<DeviceLocation> _resolve(double lat, double lng) async {
    String? city, region, country;
    try {
      final marks = await placemarkFromCoordinates(lat, lng);
      if (marks.isNotEmpty) {
        final m = marks.first;
        city = m.locality?.isNotEmpty == true ? m.locality : m.subAdministrativeArea;
        region = m.administrativeArea;
        country = m.isoCountryCode;
      }
    } catch (_) {
      // Geocoding can fail offline — keep the coordinates.
    }
    return DeviceLocation(
      latitude: lat,
      longitude: lng,
      city: city,
      region: region,
      country: country,
    );
  }
}
