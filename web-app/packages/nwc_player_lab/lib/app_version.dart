import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'player_localizations.dart';

/// Read the installed package, not a hard-coded label or a store listing.
class InstalledAppVersion {
  const InstalledAppVersion(this.version, this.build);

  final String version, build;
  static const channel = MethodChannel('nwc/app_info');

  static Future<InstalledAppVersion?> read() async {
    try {
      final info = await channel
          .invokeMapMethod<String, dynamic>('getVersion')
          .timeout(const Duration(seconds: 3));
      final version = info?['versionName'];
      final build = info?['versionCode'];
      if (version is! String || version.trim().isEmpty || build is! int) {
        return null;
      }
      return InstalledAppVersion(version, '$build');
    } on MissingPluginException {
      // Other hosts/previews may not implement this Android-only channel.
      return null;
    } on PlatformException {
      return null;
    } on TimeoutException {
      return null;
    }
  }
}

class AppVersionLabel extends StatefulWidget {
  const AppVersionLabel({super.key});

  @override
  State<AppVersionLabel> createState() => _AppVersionLabelState();
}

class _AppVersionLabelState extends State<AppVersionLabel> {
  late final _version = InstalledAppVersion.read();

  @override
  Widget build(BuildContext context) => FutureBuilder<InstalledAppVersion?>(
    future: _version,
    builder: (context, snapshot) {
      final strings = playerStrings(context);
      final version = snapshot.data;
      return SelectableText(
        snapshot.connectionState != ConnectionState.done
            ? strings.versionLoading
            : version == null
            ? strings.versionUnavailable
            : strings.installedVersion(version.version, version.build),
        key: const ValueKey('installed-app-version'),
        style: const TextStyle(fontWeight: FontWeight.w600),
      );
    },
  );
}
