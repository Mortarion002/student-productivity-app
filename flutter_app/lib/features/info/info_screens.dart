import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../ui/widgets.dart';

const kSupportEmail = 'alternatewavelenght@gmail.com';
const kAppName = 'Student Planner';

/// Set from package info at startup (pubspec `version`).
final appVersionProvider = Provider<String>((ref) => '2.0.0');

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  Future<void> _email(BuildContext context, String version) async {
    final uri = Uri(
      scheme: 'mailto',
      path: kSupportEmail,
      query: 'subject=${Uri.encodeComponent('$kAppName feedback (v$version)')}',
    );
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && context.mounted) await _copy(context, noMailApp: true);
  }

  Future<void> _copy(BuildContext context, {bool noMailApp = false}) async {
    await Clipboard.setData(const ClipboardData(text: kSupportEmail));
    if (context.mounted) {
      showAppSnackBar(context, noMailApp ? 'No mail app found. Address copied.' : 'Email address copied', aboveNav: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Consumer(builder: (context, ref, _) {
      final version = ref.watch(appVersionProvider);
      Widget card(String title, String body, IconData icon, Color tile) => AppCard(
            radius: Radii.tile,
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: tile, borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: c.ink),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: PlannerText.titleSmall.copyWith(color: c.ink, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(body, style: PlannerText.body.copyWith(color: c.muted, fontSize: 14)),
                    ],
                  ),
                ),
              ],
            ),
          );
      return Scaffold(
        appBar: pushedAppBar(context, 'Help and feedback'),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(Space.screen, 8, Space.screen, 24),
          children: [
            Text('How can we help?', style: PlannerText.headline.copyWith(color: c.ink)),
            const SizedBox(height: 8),
            Text('Found a bug or have an idea? Send it over. Every message is read.',
                style: PlannerText.body.copyWith(color: c.muted)),
            const SizedBox(height: 16),
            card('Report a bug',
                'Tell us what happened and the steps to reproduce it. Include your device, Android version and app version ($version).',
                Icons.bug_report_outlined, c.tileOrange),
            const SizedBox(height: 10),
            card('Request a feature', 'Tell us what you would like to see and why.', Icons.lightbulb_outline_rounded, c.tileBlue),
          ],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(Space.screen, 8, Space.screen, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton(onPressed: () => _email(context, version), child: const Text('Send feedback by email')),
              TextButton(onPressed: () => _copy(context), child: const Text('Copy email address')),
            ],
          ),
        ),
      );
    });
  }
}

class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final version = ref.watch(appVersionProvider);
    Widget row(String label, String sub, VoidCallback onTap, {bool first = false}) => InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.border))),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: PlannerText.titleSmall.copyWith(color: c.ink)),
                      Text(sub, style: PlannerText.caption.copyWith(color: c.muted)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: c.muted),
              ],
            ),
          ),
        );

    return Scaffold(
      appBar: pushedAppBar(context, 'About'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.screen, 12, Space.screen, 24),
        children: [
          Center(
            child: Semantics(
              label: '$kAppName app icon',
              image: true,
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(24)),
                child: Icon(Icons.check_box_outlined, size: 40, color: c.onAccent),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(child: Text(kAppName, style: PlannerText.headline.copyWith(color: c.ink, fontWeight: FontWeight.w800))),
          Center(child: Text('Version $version', style: PlannerText.caption.copyWith(color: c.muted))),
          const SizedBox(height: 20),
          AppCard(
            radius: Radii.tile,
            padding: const EdgeInsets.all(16),
            child: Text(
              'Your all-in-one student productivity companion. Plan tasks, take notes, track expenses and '
              'see where your money goes, in one lightweight app. Everything stays private, on your device.',
              style: PlannerText.body.copyWith(color: c.ink),
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            radius: Radii.tile,
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                row('Licence', 'Apache License 2.0',
                    () => launchUrl(Uri.parse('https://www.apache.org/licenses/LICENSE-2.0'), mode: LaunchMode.externalApplication),
                    first: true),
                row('Open-source licences', 'Libraries this app is built with',
                    () => showLicensePage(context: context, applicationName: kAppName, applicationVersion: version)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text('Copyright 2025 Student Planner Contributors',
                style: PlannerText.caption.copyWith(color: c.muted, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}
