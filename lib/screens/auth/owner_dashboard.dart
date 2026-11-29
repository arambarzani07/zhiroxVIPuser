import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:zhirox/providers/auth_provider.dart';
import 'package:zhirox/providers/theme_provider.dart';
import 'package:zhirox/screens/auth/admin_management_screen.dart';
import 'package:zhirox/screens/auth/import_permission_screen.dart';
import 'package:zhirox/screens/auth/owner_backup_resilience_center_screen.dart';
import 'package:zhirox/screens/auth/owner_branding_center_screen.dart';
import 'package:zhirox/screens/auth/owner_domain_center_screen.dart';
import 'package:zhirox/screens/auth/owner_entitlements_center_screen.dart';
import 'package:zhirox/screens/auth/owner_health_center_screen.dart';
import 'package:zhirox/screens/auth/owner_incident_center_screen.dart';
import 'package:zhirox/screens/auth/owner_infrastructure_center_screen.dart';
import 'package:zhirox/screens/auth/owner_operations_center_screen.dart';
import 'package:zhirox/screens/auth/owner_autopilot_control_center_screen.dart';
import 'package:zhirox/screens/auth/owner_telegram_bot_settings_screen.dart';
import 'package:zhirox/screens/auth/owner_permission_center_screen.dart';
import 'package:zhirox/screens/auth/owner_platform_center_screen.dart';
import 'package:zhirox/screens/auth/owner_policy_compliance_center_screen.dart';
import 'package:zhirox/screens/auth/owner_readiness_center_screen.dart';
import 'package:zhirox/screens/auth/owner_recovery_device_center_screen.dart';
import 'package:zhirox/screens/auth/owner_security_center_screen.dart';
import 'package:zhirox/screens/auth/owner_subscription_center_screen.dart';
import 'package:zhirox/screens/auth/owner_support_center_screen.dart';
import 'package:zhirox/screens/auth/update_control_screen.dart';
import 'package:zhirox/utils/helpers.dart';
import 'package:zhirox/widgets/app_design.dart';
import 'package:zhirox/widgets/dashboard_design.dart';
import 'package:zhirox/widgets/zhirox_shell.dart';

class OwnerDashboard extends StatefulWidget {
  const OwnerDashboard({super.key, this.home = const OwnerHealthCenterScreen()});

  // Allows deterministic layout tests without live backend requests.
  final Widget home;

  @override
  State<OwnerDashboard> createState() => _OwnerDashboardState();
}

class _OwnerDashboardState extends State<OwnerDashboard> {
  int _currentIndex = 0;
  final Set<int> _visited = <int>{0};

  void _select(int index) {
    if (_currentIndex == index) return;
    setState(() {
      _currentIndex = index;
      _visited.add(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ZhiroxAppShell(
        index: _currentIndex,
        onSelected: _select,
        pages: [
          widget.home,
          _visited.contains(1) ? const _OwnerDirectory(section: 1) : const SizedBox.shrink(),
          _visited.contains(2) ? const _OwnerDirectory(section: 2) : const SizedBox.shrink(),
          _visited.contains(3) ? const _OwnerDirectory(section: 3) : const SizedBox.shrink(),
        ],
        destinations: const [
          ZhiroxDestination(label: 'سەرەکی', icon: Icons.space_dashboard_outlined, selectedIcon: Icons.space_dashboard_rounded),
          ZhiroxDestination(label: 'مارکێتەکان', icon: Icons.storefront_outlined, selectedIcon: Icons.storefront_rounded),
          ZhiroxDestination(label: 'پاراستن', icon: Icons.shield_outlined, selectedIcon: Icons.shield_rounded),
          ZhiroxDestination(label: 'کۆنترۆڵ', icon: Icons.tune_outlined, selectedIcon: Icons.tune_rounded),
        ],
      ),
    );
  }
}

class _OwnerDirectory extends StatelessWidget {
  const _OwnerDirectory({required this.section});
  final int section;

  void _open(BuildContext context, Widget page) {
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => Directionality(textDirection: TextDirection.rtl, child: page)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final title = switch (section) {
      1 => 'مارکێتەکان',
      2 => 'پاراستن و ئاسایش',
      _ => 'کۆنترۆڵی سیستەم',
    };
    final subtitle = switch (section) {
      1 => 'هەژمار، پلان و خزمەتگوزاری',
      2 => 'دەسەڵات، هەژمار و داتا',
      _ => 'ژێرخان، خۆکاری و ڕێکخستن',
    };
    return Scaffold(
      body: SafeArea(
        child: DashboardContent(
          child: ListView(
            key: PageStorageKey('owner-directory-$section'),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 30),
            children: [
              DashboardHero(title: title, subtitle: subtitle, icon: switch (section) {
                1 => Icons.storefront_outlined,
                2 => Icons.shield_outlined,
                _ => Icons.tune_outlined,
              }),
              const SizedBox(height: 20),
              if (section == 1) ...[
                _OwnerGroup(title: 'هەژمار و پلان', subtitle: 'بەڕێوەبردنی مارکێت و خزمەتگوزاری', accent: scheme.primary, initiallyExpanded: true, children: [
_OwnerRow(title: 'بەڕێوەبەرانی مارکێت', subtitle: 'هەژمار و بەڕێوەبەرانی مارکێتەکان', icon: Icons.storefront_rounded, tint: scheme.primary, onTap: () => _open(context, const AdminManagementScreen())),
_OwnerRow(
                    title: 'کۆنترۆڵی پلاتفۆرم',
                    subtitle: 'دۆخی هەژمار، سنوور و پشتیوانی',
                    icon: Icons.admin_panel_settings_rounded,
                    tint: scheme.primary,
                    onTap: () =>
                        _open(context, const OwnerPlatformCenterScreen()),
                  ),
_OwnerRow(
                    title: 'پلان و تایبەتمەندی',
                    subtitle: 'پلان و تایبەتمەندییەکانی هەر مارکێت',
                    icon: Icons.workspace_premium_rounded,
                    tint: scheme.tertiary,
                    onTap: () =>
                        _open(context, const OwnerEntitlementsCenterScreen()),
                  ),
_OwnerRow(
                    title: 'بەشداری و پارەدان',
                    subtitle: 'پلان، بەرواری کۆتایی و مێژووی بەشداری',
                    icon: Icons.credit_card_rounded,
                    tint: const Color(0xFFC47C00),
                    onTap: () =>
                        _open(context, const OwnerSubscriptionCenterScreen()),
                  ),
_OwnerRow(
                    title: 'ئامادەیی مارکێتەکان',
                    subtitle: 'بەشداری، ئامێر و ئامادەیی ئەپ',
                    icon: Icons.fact_check_rounded,
                    tint: const Color(0xFF3573C8),
                    onTap: () =>
                        _open(context, const OwnerReadinessCenterScreen()),
                  ),
]), const SizedBox(height: 14),
_OwnerGroup(title: 'خزمەتگوزاری و ناسنامە', subtitle: 'پشتیوانی، ڕووکار و هاوردەکردن', accent: scheme.primary, initiallyExpanded: true, children: [
_OwnerRow(
                    title: 'پشتیوانی',
                    subtitle: 'داواکاری و وەڵامی پشتیوانی',
                    icon: Icons.support_agent_rounded,
                    tint: scheme.secondary,
                    onTap: () =>
                        _open(context, const OwnerSupportCenterScreen()),
                  ),
_OwnerRow(
                    title: 'ناسنامە و ڕووکار',
                    subtitle: 'ناو، لۆگۆ و ڕەنگی تایبەتی مارکێت',
                    icon: Icons.palette_rounded,
                    tint: scheme.tertiary,
                    onTap: () =>
                        _open(context, const OwnerBrandingCenterScreen()),
                  ),
_OwnerRow(
                    title: 'مۆڵەتی هێنانەژوورەوە',
                    subtitle: 'چالاک/ناچالاککردنی هێنانەژوورەوە بەپێی مارکێت',
                    icon: Icons.move_to_inbox_rounded,
                    tint: scheme.primary,
                    onTap: () => _open(context, const ImportPermissionScreen()),
                  ),
]), const SizedBox(height: 14),
              ] else if (section == 2) ...[
                _OwnerGroup(title: 'ئاسایشی هەژمار', subtitle: 'دەسەڵات، دانیشتن و ئامێر', accent: scheme.primary, initiallyExpanded: true, children: [
_OwnerRow(
                    title: 'دەسەڵاتەکانی خاوەن',
                    subtitle: 'دەستگەیشتن و سیاسەتی دەسەڵات',
                    icon: Icons.rule_folder_rounded,
                    tint: scheme.tertiary,
                    onTap: () =>
                        _open(context, const OwnerPermissionCenterScreen()),
                  ),
_OwnerRow(
                    title: 'ناوەندی پاراستن',
                    subtitle: 'دانیشتن، قوفڵ و چوونەژوورەوەی گوماناوی',
                    icon: Icons.shield_rounded,
                    tint: scheme.error,
                    onTap: () =>
                        _open(context, const OwnerSecurityCenterScreen()),
                  ),
_OwnerRow(
                    title: 'هەژمار و ئامێر',
                    subtitle: 'گەڕاندنەوەی هەژمار و پەسەندکردنی ئامێر',
                    icon: Icons.phonelink_lock_rounded,
                    tint: const Color(0xFF52677E),
                    onTap: () =>
                        _open(context, const OwnerRecoveryDeviceCenterScreen()),
                  ),
]), const SizedBox(height: 14),
_OwnerGroup(title: 'پاراستنی داتا', subtitle: 'پاشەکەوت و پابەندبوون', accent: scheme.primary, initiallyExpanded: true, children: [
_OwnerRow(
                    title: 'پاشەکەوت و گەڕاندنەوە',
                    subtitle: 'دۆخی پاشەکەوت و گەڕاندنەوەی داتا',
                    icon: Icons.cloud_done_rounded,
                    tint: scheme.secondary,
                    onTap: () => _open(
                      context,
                      const OwnerBackupResilienceCenterScreen(),
                    ),
                  ),
_OwnerRow(
                    title: 'سیاسەت و پابەندبوون',
                    subtitle: 'سیاسەت و ماوەی هەڵگرتنی داتا',
                    icon: Icons.policy_rounded,
                    tint: const Color(0xFFC47B17),
                    onTap: () => _open(
                      context,
                      const OwnerPolicyComplianceCenterScreen(),
                    ),
                  ),
]), const SizedBox(height: 14),
              ] else ...[
                _OwnerGroup(title: 'بەردەوامی و خۆکاری', subtitle: 'ڕووداو، ژێرخان و بەڕێوەبردن', accent: scheme.primary, initiallyExpanded: true, children: [
_OwnerRow(
                    title: 'ڕووداوەکان',
                    subtitle: 'ڕووداو، کاریگەری و چارەسەرکردن',
                    icon: Icons.crisis_alert_rounded,
                    tint: scheme.error,
                    onTap: () =>
                        _open(context, const OwnerIncidentCenterScreen()),
                  ),
_OwnerRow(
                    title: 'ژێرخان',
                    subtitle: 'ناردن و دۆخی خزمەتگوزارییەکان',
                    icon: Icons.dns_rounded,
                    tint: const Color(0xFF168B9A),
                    onTap: () =>
                        _open(context, const OwnerInfrastructureCenterScreen()),
                  ),
_OwnerRow(
                    title: 'ئۆپەراسیۆن',
                    subtitle: 'چاککردنەوە و ئاگادارکردنەوەی گشتی',
                    icon: Icons.settings_input_antenna_rounded,
                    tint: scheme.secondary,
                    onTap: () =>
                        _open(context, const OwnerOperationsCenterScreen()),
                  ),
_OwnerRow(
                    title: 'ناوەندی بەڕێوەبردنی ئۆتۆماتیکی',
                    subtitle: 'پشکنین و کارە ئۆتۆماتیکییەکانی مارکێتەکان',
                    icon: Icons.hub_rounded,
                    tint: const Color(0xFF0B9270),
                    onTap: () => _open(
                      context,
                      const OwnerAutoPilotControlCenterScreen(),
                    ),
                  ),
]), const SizedBox(height: 14),
_OwnerGroup(title: 'پەیوەندی و هەژمار', subtitle: 'ڕێکخستنی پەیوەندی، ئەپ و هەژمار', accent: scheme.primary, initiallyExpanded: true, children: [
_OwnerRow(
                    title: 'بۆتی تێلەگرام',
                    subtitle: 'ناسنامەی بۆت و دۆخی پەیوەندی',
                    icon: Icons.telegram_rounded,
                    tint: const Color(0xFF2AABEE),
                    onTap: () =>
                        _open(context, const OwnerTelegramBotSettingsScreen()),
                  ),
_OwnerRow(
                    title: 'دۆمەین و پاراستنی پەیوەندی',
                    subtitle: 'ڕێکخستنی دۆمەین و بڕوانامەی پاراستن',
                    icon: Icons.language_rounded,
                    tint: const Color(0xFF3B73C5),
                    onTap: () =>
                        _open(context, const OwnerDomainCenterScreen()),
                  ),
_OwnerRow(title: 'ڕێکخستنی ئەپ و هەژمار', subtitle: 'ڕووکار، نوێکردنەوە و چوونەدەرەوە', icon: Icons.tune_rounded, tint: scheme.primary, onTap: () => _open(context, const _OwnerSettings())),
]), const SizedBox(height: 14),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OwnerGroup extends StatelessWidget {
  const _OwnerGroup({
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.children,
    this.initiallyExpanded = false,
  });

  final bool initiallyExpanded;
  final String title;
  final String subtitle;
  final Color accent;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppSurface(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        key: PageStorageKey('owner-group-$title'),
        initiallyExpanded: initiallyExpanded,
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        shape: const Border(),
        collapsedShape: const Border(),
        textColor: scheme.onSurface,
        collapsedTextColor: scheme.onSurface,
        iconColor: accent,
        collapsedIconColor: accent,
        title: Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            subtitle,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ),
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i != children.length - 1)
              Divider(height: 1, color: scheme.outlineVariant),
          ],
        ],
      ),
    );
  }
}

class _OwnerRow extends StatelessWidget {
  const _OwnerRow({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.tint,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      minTileHeight: 66,
      onTap: onTap,
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, color: tint, size: 21),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w900,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
      ),
      trailing: Icon(
        Icons.chevron_left_rounded,
        size: 20,
        color: scheme.onSurfaceVariant.withValues(alpha: 0.55),
      ),
    );
  }
}

class _PrivacyBoundaryCard extends StatelessWidget {
  const _PrivacyBoundaryCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.36),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.12)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.verified_user_outlined,
              color: scheme.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'پاراستنی تایبەتمەندی',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'خاوەن پلاتفۆرم و هەژمار بەڕێوەدەبات؛ ناوەڕۆکی قەرز، پارەدانەوە، پسوولە و تێبینی تایبەتی مارکێت لێرە پیشان نادرێت.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.55,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OwnerSettings extends StatelessWidget {
  const _OwnerSettings();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
          children: [
            Text(
              'ڕێکخستن',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'ڕووکار، نوێکردنەوە و هەژمار',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            AppSurface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    secondary: _SettingsIcon(
                      icon: isDark
                          ? Icons.dark_mode_rounded
                          : Icons.light_mode_rounded,
                      tint: scheme.primary,
                    ),
                    title: Text(isDark ? 'دۆخی تاریک' : 'دۆخی ڕووناک'),
                    subtitle: const Text('ڕووکار بۆ هەموو پەڕەکانی ئەپ'),
                    value: isDark,
                    onChanged: (_) =>
                        context.read<ThemeProvider>().toggleTheme(),
                  ),
                  Divider(height: 1, color: scheme.outlineVariant),
                  ListTile(
                    minTileHeight: 72,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                    leading: _SettingsIcon(
                      icon: Icons.system_update_alt_rounded,
                      tint: scheme.secondary,
                    ),
                    title: const Text('کۆنترۆڵی نوێکردنەوە'),
                    subtitle: const Text(
                      'وەشانی پێویست و فایلەکانی نوێکردنەوە',
                    ),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const UpdateControlScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const _PrivacyBoundaryCard(),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.error,
                side: BorderSide(color: scheme.error.withValues(alpha: 0.28)),
                minimumSize: const Size(double.infinity, 50),
              ),
              onPressed: () async {
                final confirmed = await AppHelpers.showConfirmDialog(
                  context,
                  title: 'چوونەدەرەوە',
                  message: 'دڵنیایت دەتەوێت لە هەژمارەکەت بچیتە دەرەوە؟',
                );
                if (confirmed && context.mounted) {
                  await context.read<AuthProvider>().logout();
                }
              },
              icon: const Icon(Icons.logout_rounded),
              label: const Text('چوونەدەرەوە'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsIcon extends StatelessWidget {
  const _SettingsIcon({required this.icon, required this.tint});

  final IconData icon;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(icon, color: tint, size: 21),
    );
  }
}

