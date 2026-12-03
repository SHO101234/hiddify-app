import 'package:flutter/material.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/features/proxy/model/proxy_entity.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// The world map on Home, with the connected server's country marked.
///
/// The asset is an equirectangular world map, 2550x1208 px: longitude -180..180
/// across the width, and 360 * 1208 / 2550 = ~170.5 degrees of latitude down the
/// height (about +85.25 at the top, -85.25 at the bottom — Antarctica and the
/// high Arctic are cut off). A country at (lat, lon) therefore sits at
/// x = (lon + 180) / 360, y = (85.25 - lat) / 170.5 of the panel. The panel
/// keeps the asset's own aspect ratio with BoxFit.fill, so those fractions are
/// exact — unlike the old full-screen background, which stretched the map with
/// BoxFit.cover and could not place anything on it.
///
/// No route line: where "you" are is not known (the app asks for no location),
/// so an arc would start from a made-up point. The marker alone says which
/// country the traffic leaves through.
class WorldMapPanel extends HookConsumerWidget {
  const WorldMapPanel({super.key});

  static const _latTop = 85.25;
  static const _latSpan = 170.5;

  static Offset _project(double lat, double lon) =>
      Offset((lon + 180) / 360, (_latTop - lat) / _latSpan);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final card = ref.watch(activeProxyCardProvider);
    final server = card?.server;
    final country = (server != null && server.hasIp)
        ? server.ipinfo.countryCode
        : null;
    final at = (country == null || country.isEmpty)
        ? null
        : _countryLatLon[country.toUpperCase()];
    final point = at == null ? null : _project(at.$1, at.$2);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: 2550 / 1208,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            return Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/world_map.png',
                    fit: BoxFit.fill,
                    // Zixora v1.0.4: the asset is colourful now — no srcIn
                    // tint (it would flatten every landmass to one colour).
                    // Dark mode only dims it a little, keeping the hues.
                    color: theme.brightness == Brightness.dark
                        ? Colors.black.withValues(alpha: .15)
                        : null,
                    colorBlendMode: BlendMode.srcATop,
                  ),
                ),
                if (point != null)
                  Positioned(
                    left: point.dx * w - 14,
                    top: point.dy * h - 14,
                    child: const SizedBox.square(
                      dimension: 28,
                      child: _MarkerPulse(),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A green dot with a ring that keeps leaving it, on the connected country.
class _MarkerPulse extends StatefulWidget {
  const _MarkerPulse();

  @override
  State<_MarkerPulse> createState() => _MarkerPulseState();
}

class _MarkerPulseState extends State<_MarkerPulse>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final p = _controller.value;
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 28 * (.6 + p),
              height: 28 * (.6 + p),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(
                    0xFF44a334,
                  ).withValues(alpha: .7 * (1 - p)),
                  width: 2,
                ),
              ),
            ),
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF44a334),
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Country centres, by ISO code, for the map marker. Only the countries a
/// server is likely to be in; an unknown code simply shows no marker.
const _countryLatLon = <String, (double, double)>{
  'AE': (24.3, 54.4),
  'AR': (-38.4, -63.6),
  'AT': (47.6, 14.1),
  'AU': (-25.3, 133.8),
  'BE': (50.5, 4.7),
  'BG': (42.7, 25.5),
  'BR': (-14.2, -51.9),
  'CA': (56.1, -106.35),
  'CH': (46.8, 8.2),
  'CL': (-35.7, -71.5),
  'CO': (4.6, -74.08),
  'CZ': (49.8, 15.5),
  'DE': (51.1, 10.4),
  'DK': (56.0, 10.0),
  'EE': (59.0, 25.0),
  'EG': (26.8, 30.8),
  'ES': (40.3, -3.7),
  'FI': (64.0, 26.0),
  'FR': (46.6, 2.4),
  'GB': (54.0, -2.0),
  'GR': (39.0, 22.0),
  'HK': (22.3, 114.17),
  'HR': (45.1, 15.2),
  'HU': (47.2, 19.5),
  'ID': (-2.5, 118.0),
  'IE': (53.2, -8.2),
  'IL': (31.0, 34.8),
  'IN': (21.1, 78.7),
  'IS': (65.0, -18.7),
  'IT': (42.8, 12.8),
  'JP': (36.2, 138.25),
  'KR': (35.9, 127.7),
  'LT': (55.2, 23.9),
  'LV': (56.9, 24.1),
  'MX': (23.6, -102.5),
  'MY': (4.21, 101.98),
  'NL': (52.2, 5.3),
  'NO': (64.5, 11.5),
  'NZ': (-41.8, 172.8),
  'PH': (12.88, 121.77),
  'PL': (52.0, 19.4),
  'PT': (39.6, -8.0),
  'RO': (45.9, 24.98),
  'RS': (44.0, 20.8),
  'RU': (61.5, 90.0),
  'SE': (62.0, 15.0),
  'SG': (1.35, 103.82),
  'SI': (46.15, 14.99),
  'SK': (48.7, 19.7),
  'TH': (15.87, 100.99),
  'TR': (38.96, 35.24),
  'TW': (23.7, 120.96),
  'UA': (49.0, 32.0),
  'US': (39.8, -98.6),
  'VN': (14.06, 108.28),
  'ZA': (-30.56, 22.94),
};
