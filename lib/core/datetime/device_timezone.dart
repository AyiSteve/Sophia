/// Purpose: Resolve the device's IANA timezone name (e.g. "America/Vancouver")
/// so events are stored in the user's real zone rather than UTC.
/// Responsibilities: Fetch + cache the local timezone id; fall back to 'UTC'.
/// Dependencies: flutter_timezone.
library;

import 'package:flutter_timezone/flutter_timezone.dart';

class DeviceTimezone {
  String? _cached;

  /// The local IANA timezone id, fetched once and cached. Returns 'UTC' if the
  /// platform lookup fails for any reason.
  Future<String> name() async {
    final cached = _cached;
    if (cached != null) return cached;
    try {
      return _cached = await FlutterTimezone.getLocalTimezone();
    } catch (_) {
      return _cached = 'UTC';
    }
  }
}
