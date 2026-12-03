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
import 'package:zhirox/services/app_update_service.dart';
import 'package:zhirox/utils/owner_command_matcher.dart';


class OwnerDashboard extends StatefulWidget {
  const OwnerDashboard({super.key, this.home});
  // Optional home fixture for deterministic layout tests.
  final Widget? home;

  @override
  State<OwnerDashboard> createState() => _OwnerDashboardState();
}

class _OwnerDashboardState extends State<OwnerDashboard> {
  int _index = 0;
  final Set<int> _visited = {0};

  void _select(int index) {
    if (_index == index) return;
    setState(() {
      _index = index;
      _visited.add(index);
    });
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: ZhiroxAppShell(
      index: _index,
      onSelected: _select,
      pages: [
        widget.home ?? _CommandHome(onSelect: _select),
        _visited.contains(1) ? const _OwnerDirectory(title: 'چاودێری', entries: _monitoring) : const SizedBox.shrink(),
        _visited.contains(2) ? const _OwnerCommandCenter() : const SizedBox.shrink(),
        _visited.contains(3) ? const _OwnerSettings() : const SizedBox.shrink(),
      ],
      destinations: const [
        ZhiroxDestination(label: 'سەرەکی', icon: Icons.home_outlined, selectedIcon: Icons.home_rounded),
        ZhiroxDestination(label: 'چاودێری', icon: Icons.radar_outlined, selectedIcon: Icons.radar_rounded),
        ZhiroxDestination(label: 'فرمان', icon: Icons.terminal_outlined, selectedIcon: Icons.terminal_rounded),
        ZhiroxDestination(label: 'ڕێکخستن', icon: Icons.settings_outlined, selectedIcon: Icons.settings_rounded),
      ],
    ),
  );
}

class _OwnerEntry {
  const _OwnerEntry(this.label, this.icon, this.page);
  final String label;
  final IconData icon;
  final Widget page;
}

const _monitoring = [
  _OwnerEntry('تەندروستی و تۆماری سیستەم', Icons.monitor_heart_outlined, OwnerHealthCenterScreen()),
  _OwnerEntry('ژێرخانی سیستەم', Icons.dns_outlined, OwnerInfrastructureCenterScreen()),
  _OwnerEntry('دۆمەین و پاراستنی پەیوەندی', Icons.language_rounded, OwnerDomainCenterScreen()),
];
const _markets = [
  _OwnerEntry('بەڕێوەبەرانی مارکێت', Icons.storefront_rounded, AdminManagementScreen()),
  _OwnerEntry('کۆنترۆڵی پلاتفۆرم', Icons.admin_panel_settings_outlined, OwnerPlatformCenterScreen()),
  _OwnerEntry('پلان و تایبەتمەندی', Icons.workspace_premium_outlined, OwnerEntitlementsCenterScreen()),
  _OwnerEntry('بەشداری و پارەدان', Icons.credit_card_rounded, OwnerSubscriptionCenterScreen()),
  _OwnerEntry('ئامادەیی مارکێتەکان', Icons.fact_check_outlined, OwnerReadinessCenterScreen()),
  _OwnerEntry('پشتیوانی', Icons.support_agent_rounded, OwnerSupportCenterScreen()),
  _OwnerEntry('ناسنامە و ڕووکار', Icons.palette_outlined, OwnerBrandingCenterScreen()),
  _OwnerEntry('مۆڵەتی هێنانەژوورەوە', Icons.move_to_inbox_rounded, ImportPermissionScreen()),
];
const _accounts = [
  _OwnerEntry('دەسەڵاتەکانی خاوەن', Icons.rule_folder_outlined, OwnerPermissionCenterScreen()),
  _OwnerEntry('هەژمار و ئامێر', Icons.phonelink_lock_rounded, OwnerRecoveryDeviceCenterScreen()),
];
const _security = [
  _OwnerEntry('ناوەندی پاراستن', Icons.shield_outlined, OwnerSecurityCenterScreen()),
  _OwnerEntry('سیاسەت و پابەندبوون', Icons.policy_outlined, OwnerPolicyComplianceCenterScreen()),
];
const _commands = [
  _OwnerEntry('ڕووداوەکان', Icons.crisis_alert_rounded, OwnerIncidentCenterScreen()),
  _OwnerEntry('بەڕێوەبردنی کردارەکان', Icons.settings_input_antenna_rounded, OwnerOperationsCenterScreen()),
];
const _automation = [
  _OwnerEntry('ناوەندی کارە خۆکارەکان', Icons.hub_outlined, OwnerAutoPilotControlCenterScreen()),
  _OwnerEntry('بۆتی تێلەگرام', Icons.telegram_rounded, OwnerTelegramBotSettingsScreen()),
];
const _backup = OwnerBackupResilienceCenterScreen();
const _update = UpdateControlScreen();

void _open(BuildContext context, Widget page) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => Directionality(textDirection: TextDirection.rtl, child: page),
  ));
}

class _CommandHome extends StatelessWidget {
  const _CommandHome({required this.onSelect});
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: DashboardContent(
          child: ListView(
            key: const PageStorageKey('owner-command-home'),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Row(
                textDirection: TextDirection.rtl,
                children: [
                  Container(
                    key: const ValueKey('owner-header-icon'),
                    width: 48, height: 48,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(Icons.admin_panel_settings_outlined, color: scheme.primary, size: 30),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ژیرۆکس', textAlign: TextAlign.right,
                        style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                      Text('ناوەندی فرماندەیی خاوەن', textAlign: TextAlign.right,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.primary)),
                    ],
                  )),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF1F3FAF), Color(0xFF3157E0)],
                    begin: AlignmentDirectional.topStart, end: AlignmentDirectional.bottomEnd),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    const Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('دۆخی گشتی سیستەم', textAlign: TextAlign.right,
                          style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                        SizedBox(height: 7),
                        Text('چاودێری و کۆنترۆڵی تەواو', textAlign: TextAlign.right,
                          style: TextStyle(color: Color(0xFFDCE5FF), fontSize: 12)),
                      ],
                    )),
                    const SizedBox(width: 10),
                    const Icon(Icons.layers_outlined, color: Colors.white, size: 40),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _CommandRow(id: 'monitor', label: 'چاودێری زیندوو', icon: Icons.radar_rounded,
                onTap: () => onSelect(1)),
              _CommandRow(id: 'markets', label: 'کۆنترۆڵی مارکێتەکان', icon: Icons.storefront_outlined,
                onTap: () => _open(context, const _OwnerDirectory(title: 'کۆنترۆڵی مارکێتەکان', entries: _markets, pushed: true))),
              _CommandRow(id: 'accounts', label: 'هەژمار و دەسەڵات', icon: Icons.people_outline_rounded,
                onTap: () => _open(context, const _OwnerDirectory(title: 'هەژمار و دەسەڵات', entries: _accounts, pushed: true))),
              _CommandRow(id: 'security', label: 'ئاسایش و پاراستن', icon: Icons.shield_outlined,
                onTap: () => _open(context, const _OwnerDirectory(title: 'ئاسایش و پاراستن', entries: _security, pushed: true))),
              _CommandRow(id: 'commands', label: 'فرماندەری زیرەک', icon: Icons.psychology_outlined,
                onTap: () => onSelect(2)),
              _CommandRow(id: 'database', label: 'کۆنترۆڵی داتابەیس', icon: Icons.storage_rounded,
                onTap: () => _open(context, _backup)),
              _CommandRow(id: 'automation', label: 'کارە خۆکارەکان', icon: Icons.account_tree_outlined,
                onTap: () => _open(context, const _OwnerDirectory(title: 'کارە خۆکارەکان', entries: _automation, pushed: true))),
              _CommandRow(id: 'update', label: 'نوێکردنەوەی سیستەم', icon: Icons.sync_rounded,
                onTap: () => _open(context, _update)),
              const SizedBox(height: 6),
              Text('وەشان ${AppUpdateService.currentBuild}', textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Local command discovery opens existing protected screens only.
/// It never interprets free text as executable SQL or changes platform state.
class _OwnerCommandCenter extends StatefulWidget {
  const _OwnerCommandCenter();

  @override
  State<_OwnerCommandCenter> createState() => _OwnerCommandCenterState();
}

class _OwnerCommandCenterState extends State<_OwnerCommandCenter> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final targets = <_OwnerEntry>[
      ..._monitoring, ..._markets, ..._accounts, ..._security, ..._commands,
      ..._automation,
      const _OwnerEntry('کۆنترۆڵی داتابەیس', Icons.storage_rounded, _backup),
      const _OwnerEntry('نوێکردنەوەی سیستەم', Icons.sync_rounded, _update),
    ];
    final hasQuery = _query.trim().isNotEmpty;
    final visible = hasQuery
        ? targets.where((entry) => OwnerCommandMatcher.matches(_query, entry.label)).toList()
        : _commands;
    return Scaffold(
      body: SafeArea(
        child: DashboardContent(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              const DashboardHero(title: 'فرماندەیی', subtitle: 'گەڕان و دەستگەیشتنی خێرا بە کۆنترۆڵەکان'),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('owner-command-query'),
                controller: _controller,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                textInputAction: TextInputAction.search,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  labelText: 'فرمان یان ناوی بەش بنووسە',
                  hintText: 'پاشەکەوت، مارکێت، ئاسایش...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: hasQuery ? IconButton(
                    tooltip: 'سڕینەوەی گەڕان',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _controller.clear();
                      setState(() => _query = '');
                    },
                  ) : null,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'ئەم بەشە تەنها کۆنترۆڵی پەیوەندیدار دەکاتەوە؛ هیچ فرمانێکی گۆڕینی داتا خۆکار جێبەجێ ناکات.',
                textAlign: TextAlign.right,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              if (hasQuery)
                Text('ئەنجامەکان: ${visible.length}', textAlign: TextAlign.right,
                    style: Theme.of(context).textTheme.titleSmall),
              if (hasQuery && visible.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('هیچ کۆنترۆڵێکی پەیوەندیدار نەدۆزرایەوە. وشەیەکی تر تاقی بکەرەوە.', textAlign: TextAlign.right),
                ),
              for (final entry in visible)
                _CommandRow(id: entry.label, label: entry.label, icon: entry.icon,
                  onTap: () => _open(context, entry.page)),
            ],
          ),
        ),
      ),
    );
  }
}

class _OwnerDirectory extends StatelessWidget {
  const _OwnerDirectory({required this.title, required this.entries, this.pushed = false});
  final String title;
  final List<_OwnerEntry> entries;
  final bool pushed;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: pushed ? AppBar(title: Text(title, textAlign: TextAlign.right)) : null,
    body: SafeArea(
      child: DashboardContent(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            if (!pushed) ...[
              DashboardHero(title: title, subtitle: 'ناوەندی کۆنترۆڵی خاوەن'),
              const SizedBox(height: 16),
            ],
            for (final entry in entries)
              _CommandRow(id: entry.label, label: entry.label, icon: entry.icon,
                onTap: () => _open(context, entry.page)),
          ],
        ),
      ),
    ),
  );
}

class _CommandRow extends StatelessWidget {
  const _CommandRow({required this.id, required this.label, required this.icon, required this.onTap});
  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: theme.brightness == Brightness.dark ? const Color(0xFF151F35) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('owner-row-$id'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              textDirection: TextDirection.rtl,
              children: [
                Container(
                  key: ValueKey('owner-icon-$id'),
                  width: 42, height: 42,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: scheme.primary, size: 25),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(label,
                  key: ValueKey('owner-label-$id'),
                  textAlign: TextAlign.right,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, fontSize: 15, height: 1.6))),
                const SizedBox(width: 8),
                Icon(Icons.chevron_left_rounded, key: ValueKey('owner-chevron-$id'),
                  color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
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
              'ڕووکار و هەژمار',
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

