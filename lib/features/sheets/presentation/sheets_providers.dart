/// Purpose: Riverpod wiring for the sheets feature — exposes the gateway the
/// assistant orchestrator drives for Google Sheets tools.
/// Responsibilities: build the gateway from the shared Google client.
/// Dependencies: flutter_riverpod, google_providers, sheets data.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/google_providers.dart';
import '../data/google_sheets_gateway.dart';

/// The Google Sheets gateway (list/read/create/append/update).
final sheetsGatewayProvider = Provider<GoogleSheetsGateway>(
  (ref) => GoogleSheetsGateway(ref.watch(googleApiClientProvider)),
);
