import 'package:flutter/material.dart';
import 'package:hiddify/features/renew/renew_packages.dart';
import 'package:hiddify/utils/uri_utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Renew bottom sheet: package cards from [renewPackagesProvider]
/// (remote packages.json, cached, baked-in fallback — always the retail
/// packages). Tapping a package opens the Customer Service Telegram bot
/// with a prefilled message naming the package and price; the bot
/// confirms payment and extends the subscription.
Future<void> showRenewSheet(BuildContext context) {
  return showModalBottomSheet<void>(context: context, showDragHandle: true, builder: (_) => const RenewSheet());
}

class RenewSheet extends ConsumerWidget {
  const RenewSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final packages = ref.watch(renewPackagesProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Renew subscription', style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(
              'Choose a package — Customer Service will confirm payment and extend your subscription.',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            packages.when(
              data: (list) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [for (final pkg in list) _PackageCard(pkg: pkg)],
              ),
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [for (final pkg in renewFallbackPackages) _PackageCard(pkg: pkg)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One package row: name + data / devices / duration, price on the right.
class _PackageCard extends StatelessWidget {
  const _PackageCard({required this.pkg});
  final RenewPackage pkg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      // Zixora: the cards sat on the dark navy sheet with almost no separation.
      // A mid-blue border (a colour different from the sheet background) makes
      // each package read as a separate card at a glance.
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFF6F96D1), width: 1.5),
      ),
      child: ListTile(
        title: Text(pkg.name, style: theme.textTheme.titleMedium),
        subtitle: Text('${pkg.data} • ${_devicesText(pkg.devices)} • ${pkg.duration}'),
        trailing: Text(_formatKs(pkg.priceKs), style: theme.textTheme.titleMedium),
        onTap: () => _renew(context, pkg),
      ),
    );
  }
}

Future<void> _renew(BuildContext context, RenewPackage pkg) async {
  final message = 'Zixora Premium သက်တမ်းတိုးချင်ပါတယ် — ${pkg.name} (${_formatKs(pkg.priceKs)})';
  final encoded = Uri.encodeComponent(message);
  Navigator.of(context).pop();
  await UriUtils.tryLaunchAppOrWeb(
    Uri.parse('tg://resolve?domain=ZixoracustomerserviceBot&text=$encoded'),
    Uri.parse('https://t.me/ZixoracustomerserviceBot?text=$encoded'),
  );
}

String _devicesText(int devices) => devices == 1 ? '1 Device' : '$devices Devices';

/// 5000 -> "5,000 Ks".
String _formatKs(int priceKs) {
  final digits = priceKs.toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  return '$buf Ks';
}
