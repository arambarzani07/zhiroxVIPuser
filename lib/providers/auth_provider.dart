import 'dart:async';
import 'dart:math';
import 'package:zhirox/services/startup_deadline.dart';
import 'package:flutter/material.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zhirox/services/pb_service.dart';

class AuthProvider extends ChangeNotifier {
  RecordModel? _user;
  bool _isLoading = false;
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
  bool get isLoggedIn => _user?.getBoolValue('is_system_owner') ?? false;

  static const String ownerOnlyMessage =
      'تەنها خاوەنی سیستەم دەتوانێت لەم ئەپە بچێتە ژوورەوە.';

  static bool isOwnerAccount(RecordModel? profile) =>
      profile?.getBoolValue('is_system_owner') ?? false;
  bool get isLoading => _isLoading;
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

    // Keep the account active until the exact subscription end time.
    // inDays truncates partial days, so add one for a positive remainder.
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

  bool get canAddCustomers => userRole == 'admin' ||
      (userRole == 'employee' &&
          (_user?.getBoolValue('can_add_customers') ?? false));

  bool get canSetDebtLimit => userRole == 'admin' ||
      (userRole == 'employee' &&
          (_user?.getBoolValue('can_set_debt_limit') ?? false));

  bool get canSetDueDate => userRole == 'admin' ||
      (userRole == 'employee' &&
          (_user?.getBoolValue('can_set_due_date') ?? false));

  bool get canEditDebts => userRole == 'admin' ||
      (userRole == 'employee' &&
          (_user?.getBoolValue('can_edit_debts') ?? false));

  bool get canSendNotifications => userRole == 'admin' ||
      (userRole == 'employee' &&
          (_user?.getBoolValue('can_send_notifications') ?? false));

  bool _employeePermission(String field) =>
      userRole == 'admin' ||
      (userRole == 'employee' && (_user?.getBoolValue(field) ?? false));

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

  double get debtLimit => _user?.getDoubleValue('debt_limit') ?? 0;

  bool wasDeactivated = false;

  void clearDeactivatedFlag() => wasDeactivated = false;

  AuthProvider() {
    _loadSavedUser();
  }

  @override
  void dispose() {
    _disposed = true;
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

    unawaited(
      PBService.pb.collection('users').subscribe(current.id, (event) async {
        if (_disposed || event.record == null) return;
        final updated = event.record!;
        final role = updated.getStringValue('role');
        final active = updated.getBoolValue('active');
        final approved = updated.getBoolValue('approved');

        if (!isOwnerAccount(updated) || !active || (role == 'customer' && !approved)) {
          wasDeactivated = true;
          await logout();
          return;
        }

        _user = updated;
        if (!_disposed) notifyListeners();
      }),
    );
  }

  Future<void> _clearLocalUser() async {
    _user = null;
  }

  static const String kPlatformDeviceIdKey =
      'zhirox_platform_admin_device_id';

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

  Future<void> _enforceAdminDeviceAuthorization() async {
    final current = _user;
    if (current == null ||
        userRole != 'admin' ||
        current.getBoolValue('is_system_owner')) {
      return;
    }

    final deviceId = await _getOrCreatePlatformDeviceId();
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

    _deviceAuthorizationTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) async {
        try {
          await _enforceAdminDeviceAuthorization();
        } catch (error) {
          final text = error.toString();
          final blocked = text.contains('چاوەڕێی پەسەندکردنی') ||
              text.contains('لەلایەن خاوەنی سیستەمەوە ڕاگیراوە');
          if (!blocked || _disposed) return;
          await logout();
        }
      },
    );
  }

  Future<void> _validateSubscription() async {
    final current = _user;
    if (current == null) return;

    if (!current.getBoolValue('active')) {
      throw 'ئەم هەژمارە ناچالاک کراوە';
    }
    if (userRole == 'customer' && !current.getBoolValue('approved')) {
      throw 'ئەم هەژمارە هێشتا پەسەند نەکراوە';
    }

    if (userRole == 'admin') {
      // Expired admins remain authenticated only so the app can present the
      // restricted subscription-payment screen. Main blocks dashboard access.
      return;
    }

    if (userRole == 'employee' || userRole == 'customer') {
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

  Future<void> refreshCurrentProfile() async {
    final current = _user;
    if (current == null) return;
    _user = await PBService.getUser(current.id);
    if (!isOwnerAccount(_user)) {
      await logout();
      return;
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> _loadSavedUser() async {
    final deadline = StartupDeadline(const Duration(seconds: 20));
    try {
      await deadline.run(PBService.ensureInitialized());
      final authUser = PBService.client.auth.currentUser;
      final session = PBService.client.auth.currentSession;
      if (authUser == null || session == null) {
        _user = null;
        return;
      }

      // Remain behind the startup gate until all online checks succeed.
      // A timeout must not destroy the saved session or expose an unchecked user.
      _user = await deadline.run(PBService.getUser(authUser.id));
      if (!isOwnerAccount(_user)) {
        _user = null;
        await deadline.run(PBService.logout());
        return;
      }
      await deadline.run(_validateSubscription());
      await deadline.run(_enforceAdminDeviceAuthorization());
      if (_disposed) return;
      _subscribeToUserChanges();
      _startDeviceAuthorizationHeartbeat();
    } catch (error) {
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
    final current = _user;
    if (current == null) return;
    try {
      _user = await PBService.getUser(current.id);
      if (!isOwnerAccount(_user)) {
        await logout();
        return;
      }
      await _validateSubscription();
      await _enforceAdminDeviceAuthorization();
      if (!_disposed) notifyListeners();
    } catch (_) {
      // Keep the current screen stable on a transient refresh failure.
      // Protected server operations still require a live session.
    }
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

  bool _isConnectivityError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('socketexception') ||
        text.contains('clientexception') ||
        text.contains('failed host lookup') ||
        text.contains('connection refused') ||
        text.contains('connection reset') ||
        text.contains('network is unreachable') ||
        text.contains('timed out') ||
        text.contains('timeoutexception');
  }

  Future<bool> login(String phone, String password) async {
    _isLoading = true;
    if (!_disposed) notifyListeners();

    try {
      await _checkLockout();
      try {
        _user = await PBService.login(phone, password);
        if (!isOwnerAccount(_user)) throw ownerOnlyMessage;
        await _validateSubscription();
        await _enforceAdminDeviceAuthorization();
      } catch (e) {
        await PBService.logout();
        await _clearLocalUser();

        if (e is String) rethrow;
        if (_isConnectivityError(e)) {
          throw 'پەیوەندی بە سێرڤەر نەکرا. تکایە ئینتەرنێت بپشکنە و دووبارە هەوڵ بدە.';
        }

        // Only credential-like failures count toward the local lockout.
        await _handleLoginFailure();
        throw 'وشەی نهێنی یان ژمارە مۆبایل هەڵەیە';
      }

      _subscribeToUserChanges();
      _startDeviceAuthorizationHeartbeat();

      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(kLockoutTimeKey);
      await prefs.remove(kFailedAttemptsKey);

      return true;
    } finally {
      _isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> registerAdmin({
    required String marketName,
    required String adminName,
    required String phone,
    required String password,
    String subscriptionPlan = 'custom',
    required int subscriptionDays,
  }) async {
    _isLoading = true;
    if (!_disposed) notifyListeners();
    try {
      await PBService.registerAdmin(
        marketName: marketName,
        adminName: adminName,
        phone: phone,
        password: password,
        subscriptionPlan: subscriptionPlan,
        subscriptionDays: subscriptionDays,
      );
    } finally {
      _isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> registerCustomer({
    required String name,
    required String phone,
    required String password,
    required String adminId,
  }) async {
    _isLoading = true;
    if (!_disposed) notifyListeners();
    try {
      await PBService.registerCustomer(
        name: name,
        phone: phone,
        password: password,
        adminId: adminId,
      );
    } finally {
      _isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> logout() async {
    _deviceAuthorizationTimer?.cancel();
    _deviceAuthorizationTimer = null;
    final current = _user;
    if (current != null) {
      try {
        await PBService.pb.collection('users').unsubscribe(current.id);
      } catch (_) {}
    }
    try {
      await PBService.pb.collection('debts').unsubscribe();
      await PBService.pb.collection('payments').unsubscribe();
      await PBService.pb.collection('notifications').unsubscribe();
    } catch (_) {}

    await PBService.logout();
    await _clearLocalUser();
    if (!_disposed) notifyListeners();
  }
}
