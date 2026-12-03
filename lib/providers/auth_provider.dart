import 'dart:async';
import 'dart:math';
import 'package:zhirox/services/auth_work_fence.dart';
import 'package:zhirox/services/startup_deadline.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier, kIsWeb;
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zhirox/services/pb_service.dart';
import 'package:zhirox/features/expiry/expiry_reminder_service.dart';
import 'package:zhirox/features/expiry/expiry_catalog_service.dart';

class AuthProvider extends ChangeNotifier {
  final _authWork = AuthWorkFence();
  RecordModel? _user;
  bool _isLoading = false;
  bool _isLoggingOut = false;
  bool _isInitializing = true;
  bool _disposed = false;
  String? _initializationError;

  String? get initializationError => _initializationError;

  Future<void> retryInitialization() async {
    if (_isInitializing || _disposed) return;
    _isInitializing = true;
    _initializationError = null;
    notifyListeners();
    await _loadSavedUser();
  }
  Timer? _deviceAuthorizationTimer;

  RecordModel? get user => _user;
  bool get isLoggedIn => _user != null;
  bool get isLoading => _isLoading || _isLoggingOut;
  bool get isInitializing => _isInitializing;
  String get userRole => _user?.getStringValue('role') ?? '';
  String get userId => _user?.id ?? '';
  String get userName => _user?.getStringValue('name') ?? '';

  String get adminId {
    if (userRole == 'admin') return userId;
    return _user?.getStringValue('admin_id') ?? '';
  }

  String get marketName => _user?.getStringValue('market_name') ?? '';

  int get subscriptionDaysLeft {
    if (_user == null || userRole != 'admin') return 9999;
    final subEnd = _user!.getStringValue('subscription_end');
    if (subEnd.isEmpty) return 9999;
    final date = DateTime.tryParse(subEnd);
    if (date == null) return 9999;

    final now = DateTime.now();
    if (!date.isAfter(now)) return 0;
    return date.difference(now).inDays + 1;
  }

  String get userFullName {
    final parts = [
      _user?.getStringValue('name') ?? '',
      _user?.getStringValue('father_name') ?? '',
      _user?.getStringValue('grandfather_name') ?? '',
    ].where((e) => e.trim().isNotEmpty);
    return parts.join(' ');
  }

  bool get canAddCustomers =>
      userRole == 'admin' ||
      (userRole == 'employee' &&
          (_user?.getBoolValue('can_add_customers') ?? false));

  bool get canSetDebtLimit =>
      userRole == 'admin' ||
      (userRole == 'employee' &&
          (_user?.getBoolValue('can_set_debt_limit') ?? false));

  bool get canSetDueDate =>
      userRole == 'admin' ||
      (userRole == 'employee' &&
          (_user?.getBoolValue('can_set_due_date') ?? false));

  bool get canEditDebts =>
      userRole == 'admin' ||
      (userRole == 'employee' &&
          (_user?.getBoolValue('can_edit_debts') ?? false));

  bool get canSendNotifications =>
      userRole == 'admin' ||
      (userRole == 'employee' &&
          (_user?.getBoolValue('can_send_notifications') ?? false));

  bool _employeePermission(String field) =>
      userRole == 'admin' ||
      (userRole == 'employee' && (_user?.getBoolValue(field) ?? false));

  /// Runtime authorization entrypoint for the complete employee permission
  /// registry. Admins keep full tenant authority, employees are granted only
  /// explicit `can_*` flags, and all other roles/invalid keys are denied.
  bool hasEmployeePermission(String field) {
    if (!RegExp(r'^can_[a-z0-9_]+$').hasMatch(field)) return false;
    return _employeePermission(field);
  }

  bool get canViewCustomers => _employeePermission('can_view_customers');
  bool get canEditCustomers => _employeePermission('can_edit_customers');
  bool get canDeleteCustomers => _employeePermission('can_delete_customers');
  bool get canViewDebts => _employeePermission('can_view_debts');
  bool get canAddDebts => _employeePermission('can_add_debts');
  bool get canDeleteDebts => _employeePermission('can_delete_debts');
  bool get canRecordPayments => _employeePermission('can_record_payments');
  bool get canViewFinancialReports =>
      _employeePermission('can_view_financial_reports');
  bool get canExportData => _employeePermission('can_export_data');
  bool get canImportData => _employeePermission('can_import_data');
  bool get canRefundPayments => _employeePermission('can_refund_payments');
  bool get canRestoreDebts => _employeePermission('can_restore_debts');
  bool get canManageReceipts => _employeePermission('can_manage_receipts');
  bool get canManageNotifications => _employeePermission('can_manage_notifications');
  bool get canApproveCustomers => _employeePermission('can_approve_customers');
  bool get canManageEmployees => _employeePermission('can_manage_employees');
  bool get canViewAuditLog => _employeePermission('can_view_audit_log');
  bool get canManageBackup => _employeePermission('can_manage_backup');
  bool get canManageDaftarSync => _employeePermission('can_manage_daftar_sync');
  bool get canManageSubscription => _employeePermission('can_manage_subscription');
  bool get canViewDashboard => _employeePermission('can_view_dashboard');
  bool get canViewRecentActivity => _employeePermission('can_view_recent_activity');
  bool get canViewTransactions => _employeePermission('can_view_transactions');
  bool get canEditPayments => _employeePermission('can_edit_payments');
  bool get canDeletePayments => _employeePermission('can_delete_payments');
  bool get canCreateStatements => _employeePermission('can_create_statements');
  bool get canManageCustomerLinks => _employeePermission('can_manage_customer_links');
  bool get canPinCustomers => _employeePermission('can_pin_customers');
  bool get canManageVipCustomers => _employeePermission('can_manage_vip_customers');
  bool get canMergeCustomerIdentities =>
      _employeePermission('can_merge_customer_identities');
  bool get canViewMarketRates => _employeePermission('can_view_market_rates');
  bool get canViewIntelligence => _employeePermission('can_view_intelligence');
  bool get canManageCollections => _employeePermission('can_manage_collections');
  bool get canViewExpiry => _employeePermission('can_view_expiry');
  bool get canManageExpiry => _employeePermission('can_manage_expiry');
  bool get canManageSettings => _employeePermission('can_manage_settings');

  double get debtLimit => _user?.getDoubleValue('debt_limit') ?? 0;

  bool wasDeactivated = false;

  void clearDeactivatedFlag() => wasDeactivated = false;

  AuthProvider() {
    _loadSavedUser();
  }

  @override
  void dispose() {
    _disposed = true;
    _authWork.rotateSession();
    _deviceAuthorizationTimer?.cancel();
    _deviceAuthorizationTimer = null;
    final current = _user;
    if (current != null) {
      unawaited(PBService.pb.collection('users').unsubscribe(current.id));
    }
    super.dispose();
  }

  void _subscribeToUserChanges() {
    final current = _user;
    if (current == null) return;
    final session = _authWork.session;

    unawaited(
      PBService.pb.collection('users').subscribe(current.id, (event) async {
        final updated = event.record;
        if (!_authWork.ownsSession(session) ||
            _user?.id != current.id ||
            updated == null ||
            updated.id != current.id) {
          return;
        }
        _authWork.invalidateProfileReads();
        final role = updated.getStringValue('role');
        final active = updated.getBoolValue('active');
        final approved = updated.getBoolValue('approved');

        if (!active || (role == 'customer' && !approved)) {
          wasDeactivated = true;
          await logout();
          return;
        }

        _user = updated;
        if (!_disposed) notifyListeners();
      }),
    );
  }

  Future<void> _clearExpirySchedules() async {
    if (!kIsWeb) {
      try {
        await ExpiryReminderService.clearDeviceSchedules();
      } catch (_) {}
    }
  }

  Future<void> _refreshExpiryReminders() async {
    if (kIsWeb) return;
    if (userRole != 'admin' && userRole != 'employee') return;
    final tenant = adminId;
    final actor = userId;
    final session = _authWork.session;
    try {
      if (!await ExpiryReminderService.enabled(tenant, actor)) return;
      final arrivals = await ExpiryCatalogService.arrivals(tenant);
      if (!_authWork.ownsSession(session) ||
          userId != actor ||
          adminId != tenant) {
        return;
      }
      await ExpiryReminderService.refresh(
        tenant: tenant,
        user: actor,
        arrivals: arrivals,
      );
    } catch (_) {
      // Reminder failures must never block sign-in or other app features.
    }
  }

  static const String kPlatformDeviceIdKey = 'zhirox_platform_admin_device_id';

  Future<String> _getOrCreatePlatformDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(kPlatformDeviceIdKey)?.trim() ?? '';
    if (existing.length >= 16) return existing;

    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final generated = bytes
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
    await prefs.setString(kPlatformDeviceIdKey, generated);
    return generated;
  }

  Future<void> _enforceAdminDeviceAuthorization(
    RecordModel current,
    Object session,
  ) async {
    if (!_authWork.ownsSession(session) ||
        current.getStringValue('role') != 'admin' ||
        current.getBoolValue('is_system_owner')) {
      return;
    }

    final deviceId = await _getOrCreatePlatformDeviceId();
    if (!_authWork.ownsSession(session)) return;
    final state = await PBService.registerPlatformAdminDevice(deviceId);
    if (state['allowed'] == true) return;

    final status = (state['status'] ?? 'pending').toString();
    if (status == 'revoked') {
      throw 'ئەم ئامێرە لەلایەن خاوەنی سیستەمەوە ڕاگیراوە';
    }
    throw 'ئەم ئامێرە چاوەڕێی پەسەندکردنی خاوەنی سیستەمە';
  }

  void _startDeviceAuthorizationHeartbeat() {
    _deviceAuthorizationTimer?.cancel();
    final current = _user;
    if (current == null ||
        userRole != 'admin' ||
        current.getBoolValue('is_system_owner')) {
      return;
    }

    final session = _authWork.session;
    _deviceAuthorizationTimer = Timer.periodic(const Duration(minutes: 5), (
      _,
    ) async {
      if (!_authWork.ownsSession(session)) return;
      final latest = _user;
      if (latest == null || latest.id != current.id) return;
      try {
        await _enforceAdminDeviceAuthorization(latest, session);
      } catch (error) {
        final text = error.toString();
        final blocked =
            text.contains('چاوەڕێی پەسەندکردنی') ||
            text.contains('لەلایەن خاوەنی سیستەمەوە ڕاگیراوە');
        if (!blocked || !_authWork.ownsSession(session)) return;
        await logout();
      }
    });
  }

  Future<void> _validateSubscription(RecordModel current) async {
    final role = current.getStringValue('role');
    if (!current.getBoolValue('active')) {
      throw 'ئەم هەژمارە ناچالاک کراوە';
    }
    if (role == 'customer' && !current.getBoolValue('approved')) {
      throw 'ئەم هەژمارە هێشتا پەسەند نەکراوە';
    }

    if (role == 'admin') {
      // Expired admins remain authenticated only so the app can present the
      // restricted subscription-payment screen. Main blocks dashboard access.
      return;
    }

    if (role == 'employee' || role == 'customer') {
      final aId = current.getStringValue('admin_id');
      if (aId.isEmpty) return;
      final admin = await PBService.getUser(aId);
      final subEnd = admin.getStringValue('subscription_end');
      final date = DateTime.tryParse(subEnd);
      if (date != null && !date.isAfter(DateTime.now())) {
        throw 'ماوەی ڕێکەوتنی بەڕێوەبەرەکەت تەواو بووە. تکایە پەیوەندی بکە بە بەڕێوەبەرەکەت.';
      }
    }
  }

  Future<void> refreshCurrentProfile() => _refreshProfile(validate: false);

  Future<void> _refreshProfile({required bool validate}) async {
    final current = _user;
    if (current == null || _disposed) return;
    final session = _authWork.session;
    final read = _authWork.beginProfileRead();
    bool isCurrent() =>
        _authWork.ownsProfileRead(session, read) && _user?.id == current.id;

    final updated = await PBService.getUser(current.id);
    if (!isCurrent() || updated.id != current.id) return;
    if (validate) {
      await _validateSubscription(updated);
      if (!isCurrent()) return;
      await _enforceAdminDeviceAuthorization(updated, session);
      if (!isCurrent()) return;
    }
    _user = updated;
    notifyListeners();
  }

  Future<void> _loadSavedUser() async {
    _authWork.rotateSession();
    final sessionTicket = _authWork.session;
    final deadline = StartupDeadline(const Duration(seconds: 20));
    try {
      await deadline.run(PBService.ensureInitialized());
      if (!_authWork.ownsSession(sessionTicket)) return;
      final authUser = PBService.client.auth.currentUser;
      final session = PBService.client.auth.currentSession;
      if (authUser == null || session == null) {
        _user = null;
        return;
      }

      // Remain behind the startup gate until all online checks succeed.
      // A timeout must not destroy the saved session or expose an unchecked user.
      final user = await deadline.run(PBService.getUser(authUser.id));
      if (!_authWork.ownsSession(sessionTicket)) return;
      if (user.id != authUser.id) {
        throw StateError('Saved profile does not match the signed-in account.');
      }
      await deadline.run(_validateSubscription(user));
      if (!_authWork.ownsSession(sessionTicket)) return;
      await deadline.run(_enforceAdminDeviceAuthorization(user, sessionTicket));
      if (!_authWork.ownsSession(sessionTicket) ||
          PBService.client.auth.currentUser?.id != authUser.id) {
        return;
      }
      _user = user;
      _subscribeToUserChanges();
      _startDeviceAuthorizationHeartbeat();
      unawaited(_refreshExpiryReminders());
    } catch (error) {
      if (!_authWork.ownsSession(sessionTicket)) return;
      _authWork.rotateSession();
      _user = null;
      _initializationError = error is String
          ? error
          : 'نەتوانرا هەژمارەکەت بار بکرێت. پەیوەندی بپشکنە و دووبارە هەوڵ بدە.';
    } finally {
      _isInitializing = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> refreshUser() async {
    try {
      await _refreshProfile(validate: true);
    } catch (_) {}
  }

  static const String kFailedAttemptsKey = 'failed_login_attempts';
  static const String kLockoutTimeKey = 'login_lockout_time';

  Future<void> _checkLockout() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(kLockoutTimeKey);
    if (value == null) return;

    final lockout = DateTime.tryParse(value);
    if (lockout != null && DateTime.now().isBefore(lockout)) {
      final diff = lockout.difference(DateTime.now());
      throw 'تکایە ${diff.inMinutes}:${(diff.inSeconds % 60).toString().padLeft(2, '0')} خولەک چاوەڕێ بکە';
    }
    await prefs.remove(kLockoutTimeKey);
    await prefs.remove(kFailedAttemptsKey);
  }

  Future<void> _handleLoginFailure() async {
    final prefs = await SharedPreferences.getInstance();
    final attempts = (prefs.getInt(kFailedAttemptsKey) ?? 0) + 1;
    if (attempts >= 3) {
      final lockout = DateTime.now().add(const Duration(minutes: 3));
      await prefs.setString(kLockoutTimeKey, lockout.toIso8601String());
      await prefs.setInt(kFailedAttemptsKey, 0);
      throw '٣ جار وشەی نهێنیت بە هەڵە داخڵ کرد. بۆ ماوەی ٣ خولەک ڕاگیرایت.';
    }
    await prefs.setInt(kFailedAttemptsKey, attempts);
  }

  // Count only actual credential failures toward local rate limiting. A
  // server outage, subscription restriction, or device approval must not
  // penalize the user as an invalid password attempt.
  bool _isCredentialError(Object error) {
    final value = error.toString().toLowerCase();
    return value.contains('وشەی نهێنی هەڵەیە') ||
        value.contains('invalid login') ||
        value.contains('invalid credentials') ||
        value.contains('invalid grant');
  }

  Future<void> login(String phone, String password) async {
    if (isLoading || _disposed || _isInitializing) return;
    _authWork.rotateSession();
    final session = _authWork.session;
    _isLoading = true;
    notifyListeners();
    Future<void> Function()? discardAttempt;
    var accepted = false;

    try {
      await _checkLockout();
      if (!_authWork.ownsSession(session)) return;
      final user = await PBService.login(
        phone,
        password,
        isCurrent: () => _authWork.ownsSession(session),
        onSessionIssued: (discard) => discardAttempt = discard,
      );
      if (!_authWork.ownsSession(session)) return;
      if (PBService.client.auth.currentUser?.id != user.id) {
        throw StateError('The signed-in account changed.');
      }
      await _validateSubscription(user).timeout(const Duration(seconds: 15));
      if (!_authWork.ownsSession(session)) return;
      await _enforceAdminDeviceAuthorization(user, session)
          .timeout(const Duration(seconds: 15));
      if (!_authWork.ownsSession(session)) return;
      if (PBService.client.auth.currentUser?.id != user.id) {
        throw StateError('The signed-in account changed.');
      }
      _user = user;
      _subscribeToUserChanges();
      _startDeviceAuthorizationHeartbeat();
      unawaited(_refreshExpiryReminders());
      accepted = true;

      try {
        final prefs = await SharedPreferences.getInstance();
        if (_authWork.ownsSession(session)) {
          await prefs.remove(kFailedAttemptsKey);
          await prefs.remove(kLockoutTimeKey);
        }
      } catch (_) {
        // A local counter write must not invalidate a validated sign-in.
      }
    } on TimeoutException {
      if (!_authWork.ownsSession(session)) return;
      _authWork.rotateSession();
      _user = null;
      throw 'سێرڤەر لە ماوەی دیاریکراودا وەڵامی نەدایەوە. دووبارە هەوڵ بدە.';
    } catch (error) {
      if (!_authWork.ownsSession(session)) return;
      _authWork.rotateSession();
      // Never expose a partially validated account when a later check fails.
      _user = null;
      if (_isCredentialError(error)) {
        await _handleLoginFailure();
      }
      rethrow;
    } finally {
      if (!accepted) await discardAttempt?.call();
      _isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> logout() async {
    if (_isLoggingOut || _disposed) return;
    _authWork.rotateSession();
    _isLoggingOut = true;
    _user = null;
    _deviceAuthorizationTimer?.cancel();
    _deviceAuthorizationTimer = null;
    notifyListeners();
    try {
      await PBService.logout();
    } finally {
      await _clearExpirySchedules();
      _isLoggingOut = false;
      if (!_disposed) notifyListeners();
    }
  }
}
