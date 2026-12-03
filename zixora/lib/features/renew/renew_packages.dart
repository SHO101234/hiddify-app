import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:hiddify/core/http_client/http_client_provider.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One Zixora Premium package, as listed in zixora/packages.json.
/// Prices are RETAIL only — reseller prices never appear here or in the JSON.
class RenewPackage {
  const RenewPackage({
    required this.name,
    required this.data,
    required this.devices,
    required this.duration,
    required this.priceKs,
  });
  final String name;
  final String data;
  final int devices;
  final String duration;
  final int priceKs;

  /// Null when the entry is not a well-formed package; bad entries are
  /// skipped, never shown half-filled.
  static RenewPackage? fromJson(dynamic json) {
    if (json is! Map<String, dynamic>) return null;
    final name = json['name'];
    final data = json['data'];
    final devices = json['devices'];
    final duration = json['duration'];
    final priceKs = json['priceKs'];
    if (name is! String || name.isEmpty) return null;
    if (data is! String || data.isEmpty) return null;
    if (devices is! int || devices < 1) return null;
    if (duration is! String || duration.isEmpty) return null;
    if (priceKs is! int || priceKs <= 0) return null;
    return RenewPackage(name: name, data: data, devices: devices, duration: duration, priceKs: priceKs);
  }
}

/// The packages list, fetched from the repo on first use (Home watches this
/// provider at launch, so the fetch starts with the app), with a cached
/// copy and a baked-in fallback: the Renew sheet always has the retail
/// packages even offline, and the owner edits prices in
/// zixora/packages.json without an app update. Same pattern as the app's
/// other raw.githubusercontent.com lists (auto-selection, geo rules).
final renewPackagesProvider = FutureProvider<List<RenewPackage>>((ref) async {
  // 1. Remote, fresh from the repo.
  try {
    final response = await ref.read(httpClientProvider).get<String>(_packagesUrl, responseType: ResponseType.plain);
    if (response.statusCode == 200 && response.data != null) {
      final parsed = _parsePackages(response.data!);
      if (parsed.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefsKey, response.data!);
        return parsed;
      }
    }
  } catch (_) {
    // Fall through to the cache, then the baked-in list.
  }
  // 2. The last good copy, cached on disk.
  try {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_prefsKey);
    if (cached != null) {
      final parsed = _parsePackages(cached);
      if (parsed.isNotEmpty) return parsed;
    }
  } catch (_) {
    // Fall through to the baked-in list.
  }
  // 3. Baked-in fallback — identical to zixora/packages.json.
  return renewFallbackPackages;
});

/// The baked-in retail packages, for the rare case the provider errors.
List<RenewPackage> get renewFallbackPackages => _parsePackages(_fallbackJson);

List<RenewPackage> _parsePackages(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return const [];
    final list = decoded['packages'];
    if (list is! List) return const [];
    return list.map(RenewPackage.fromJson).whereType<RenewPackage>().toList();
  } catch (_) {
    return const [];
  }
}

const _packagesUrl = 'https://raw.githubusercontent.com/SHO101234/hiddify-app/main/zixora/packages.json';
const _prefsKey = 'zixora_renew_packages_json';

/// Byte-identical in content to zixora/packages.json (only the layout
/// differs): the sheet never opens empty, even on first launch offline.
const _fallbackJson = '''
{
  "packages": [
    {
      "name": "Basic",
      "data": "120 GB",
      "devices": 1,
      "duration": "1 Month",
      "priceKs": 5000
    },
    {
      "name": "Standard",
      "data": "250 GB",
      "devices": 1,
      "duration": "1 Month",
      "priceKs": 8000
    },
    {
      "name": "Unlimited",
      "data": "Unlimited",
      "devices": 1,
      "duration": "1 Month",
      "priceKs": 15000
    }
  ]
}
''';
