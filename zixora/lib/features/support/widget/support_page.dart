import 'package:flutter/material.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/features/renew/widget/renew_sheet.dart';
import 'package:hiddify/utils/uri_utils.dart';

/// Customer Service: renew the subscription, then the two ways to reach
/// Zixora support. Renew opens the package sheet; a tap on a package
/// opens the Telegram bot with a prefilled message.
class ZixoraSupportPage extends StatelessWidget {
  const ZixoraSupportPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Customer Service')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.autorenew_rounded),
            title: const Text('Renew'),
            subtitle: const Text('Extend your subscription'),
            trailing: Icon(Icons.chevron_right_rounded, color: theme.colorScheme.onSurfaceVariant),
            onTap: () => showRenewSheet(context),
          ),
          ListTile(
            leading: const Icon(Icons.send_rounded),
            title: const Text('Telegram'),
            subtitle: const Text('@ZixoracustomerserviceBot'),
            trailing: Icon(Icons.open_in_new_rounded, color: theme.colorScheme.onSurfaceVariant),
            onTap: () async {
              await UriUtils.tryLaunchAppOrWeb(
                Uri.parse(Constants.customerServiceTelegramAppUrl),
                Uri.parse(Constants.customerServiceTelegramUrl),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.public_rounded),
            title: const Text('Facebook Page'),
            subtitle: const Text('Zixora Premium'),
            trailing: Icon(Icons.open_in_new_rounded, color: theme.colorScheme.onSurfaceVariant),
            onTap: () async {
              await UriUtils.tryLaunch(Uri.parse(Constants.facebookPageUrl));
            },
          ),
        ],
      ),
    );
  }
}
