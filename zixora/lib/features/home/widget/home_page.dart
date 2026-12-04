import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/router/bottom_sheets/bottom_sheets_notifier.dart';
import 'package:hiddify/features/home/widget/connected_timer.dart';
import 'package:hiddify/features/home/widget/connection_button.dart';
import 'package:hiddify/features/home/widget/connection_stats_card.dart';
import 'package:hiddify/features/home/widget/server_card.dart';
import 'package:hiddify/features/home/widget/world_map_panel.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/features/profile/notifier/active_profile_notifier.dart';
import 'package:hiddify/features/renew/renew_packages.dart';
import 'package:hiddify/features/renew/widget/renew_sheet.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Zixora Premium home, redesigned from the sample the user picked:
/// the big circular Z button, the connected timer under it, the world map
/// with the server's country marked, the current server, and live
/// download/upload — instead of Hiddify's full-screen map background with
/// the button floating on it.
///
/// v1.0.4: the status header above the button is gone — the "Connected"
/// under the button (green, from the button itself) is the only status
/// label on Home.
///
/// v1.0.5: the key entry lives at the top of Home, above the button, the
/// way stock Hiddify puts the profile at the top — one tap to the
/// profiles page (or straight to the add sheet when there is no
/// subscription yet). The button block sits a little lower than before.
///
/// v1.0.7: when the active subscription expires within 7 days, a Renew
/// card appears under the profile row. Renew also lives on the Support
/// tab at all times.
///
/// v1.0.12: a + at the top corner opens the add-profile sheet straight
/// from Home (Hiddify-style) — tap, pick a method, enter the key, done.
/// No digging through Settings / profiles to add a key.
class HomePage extends HookConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Only once the profiles stream has answered with "none": before that
    // the card hides rather than flashing for users who have a profile.
    final noProfile = ref.watch(hasAnyProfileProvider).value == false;
    final activeProfile = ref.watch(activeProfileProvider).valueOrNull;
    // The active subscription's expiry, when the core knows it (remote
    // profiles carry subInfo; local ones do not).
    final expire = switch (activeProfile) {
      RemoteProfileEntity(:final subInfo) => subInfo?.expire,
      _ => null,
    };
    // Warm the Renew packages at launch, so the sheet opens with the
    // remote list already in hand instead of fetching on first tap.
    ref.watch(renewPackagesProvider);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // v1.0.12: + at the top corner — the add-profile sheet
              // (QR / clipboard / file / manual) straight from Home.
              Row(
                children: [
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.add_rounded),
                    tooltip: 'Add subscription',
                    onPressed: () => ref.read(bottomSheetsNotifierProvider.notifier).showAddProfile(),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
              if (noProfile)
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(
                          'Add your subscription to connect',
                          style: Theme.of(context).textTheme.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => ref.read(bottomSheetsNotifierProvider.notifier).showAddProfile(),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Add subscription'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  child: ListTile(
                    leading: const Icon(Icons.vpn_key_rounded),
                    title: Text(activeProfile?.name ?? 'Subscription', maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: const Text('Subscription — tap to change'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.pushNamed('profiles'),
                  ),
                ),
              if (expire != null && expire.difference(DateTime.now()) <= const Duration(days: 7))
                Card(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        const Icon(Icons.schedule_rounded),
                        const SizedBox(width: 12),
                        Expanded(child: Text(_expiryText(expire), style: Theme.of(context).textTheme.titleMedium)),
                        FilledButton(onPressed: () => showRenewSheet(context), child: const Text('Renew')),
                      ],
                    ),
                  ),
                ),
              // The button block sits a little lower than before.
              const SizedBox(height: 28),
              const Center(child: ConnectionButton()),
              const Center(child: ConnectedTimer()),
              const SizedBox(height: 4),
              const WorldMapPanel(),
              const ServerCard(),
              const ConnectionStatsCard(),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Subscription expires in 3 days" / "today" / "expired" — whole days
/// from now to the expiry moment.
String _expiryText(DateTime expire) {
  final days = expire.difference(DateTime.now()).inDays;
  if (days < 0) return 'Subscription expired';
  if (days == 0) return 'Subscription expires today';
  if (days == 1) return 'Subscription expires in 1 day';
  return 'Subscription expires in $days days';
}
