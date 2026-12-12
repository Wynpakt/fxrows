import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../features/convert/currency_catalog.dart';

/// Mobile-network country (MCC), not GPS and not the SIM home country.
///
/// Android: `TelephonyManager.getNetworkCountryIso`, the ISO country of the
/// registered operator or a nearby cell. No location permission.
///
/// Other platforms return null. iOS has no replacement for this: `CTCarrier`
/// was the SIM home country (wrong while roaming) and returns `"--"` from
/// iOS 16 on.
class PlatformNetworkCountry {
  const PlatformNetworkCountry();

  static const channel = MethodChannel('com.wynpakt.fxrows/network_country');

  Future<String?> read() async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final raw = await channel.invokeMethod<String>('getNetworkCountryIso');
      return normalizeCountryIso(raw);
    } catch (_) {
      return null;
    }
  }
}
