import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:pocketbase/pocketbase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:zhirox/services/dashboard_recent_activity.dart';
import 'package:zhirox/services/daftar_live_read_service.dart';
import 'package:zhirox/services/debt_push_enqueue.dart';
import 'package:zhirox/services/password_login_client.dart';
import 'package:zhirox/services/supabase_compat.dart';
import 'package:zhirox/utils/constants.dart';
import 'package:zhirox/utils/helpers.dart';

class PBService {
  static bool _initialized = false;
  static bool _passwordTransportReady = false;
  static Future<void>? _initializing;

  static final SupabasePBCompat pb = SupabasePBCompat(
    ensureInitialized: ensureInitialized,
    getClient: () => client,
  );

  static SupabaseClient get client {
    if (!_initialized) {
      throw StateError('ZHIROX VIP database is not initialized.');
    }
    return _requireConfiguredClient(Supabase.instance.client);
  }

  static SupabaseClient _requireConfiguredClient(SupabaseClient candidate) {
    // Supabase.initialize can return a previously initialized singleton.
    // Never send auth, reads or writes through a singleton for any other project.
    if (candidate.rest.url != '${SupabaseConfig.url}/rest/v1') {
      throw StateError('Unexpected ZHIROX VIP database project.');
    }
    return candidate;
  }

  static Future<void> ensureInitialized() {
    if (_initialized) return Future.value();
    final pending = _initializing;
    if (pending != null) return pending;

    final completer = Completer<void>();
    _initializing = completer.future;
    () async {
      try {
        final supabase = await Supabase.initialize(
          url: SupabaseConfig.url,
          publishableKey: SupabaseConfig.publishableKey,
          httpClient: PasswordLoginClient(
            supabaseOrigin: Uri.parse(SupabaseConfig.url),
            baseClient: http.Client(),
            passwordClientFactory: http.Client.new,
          ),
        );
        _passwordTransportReady = true;
        _requireConfiguredClient(supabase.client);
        _initialized = true;
        completer.complete();
      } catch (e, st) {
        completer.completeError(e, st);
      } finally {
        _initializing = null;
      }
    }();
    return completer.future;
  }

  static bool _isStrongPassword(String value) {
    if (value.length < 12) return false;
    if (!RegExp(r'[a-z]').hasMatch(value) ||
        !RegExp(r'[A-Z]').hasMatch(value) ||
        !RegExp(r'[0-9]').hasMatch(value) ||
        !RegExp(r'[^A-Za-z0-9]').hasMatch(value)) {
      return false;
    }
    final normalized = value.toLowerCase();
    const blocked = <String>{
      'password123!',
      'password1234!',
      'qwerty123456!',
      '1234567890aa!',
      'zhirox123456!',
    };
    return !blocked.contains(normalized);
  }

  static void _requireStrongPassword(String value) {
    if (!_isStrongPassword(value)) {
      throw Exception(
        'وشەی نهێنی لانیکەم ١٢ پیت بێت و پیتی گەورە/بچووک، ژمارە و هێمای تایبەت تێدابێت',
      );
    }
  }

  static String _sanitize(String value) {
    return value.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
  }

  static bool isServiceRestrictionError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('402') ||
        text.contains('payment required') ||
        text.contains('service restriction') ||
        text.contains('fair use') ||
        text.contains('exceeded_egress') ||
        text.contains('exceeded_db_size') ||
        text.contains('quota exceeded');
  }

  static bool _isRetryableAuthException(AuthException error) {
    final text = '${error.runtimeType} ${error.message}'.toLowerCase();
    return text.contains('retryable') ||
        text.contains('network') ||
        text.contains('socket') ||
        text.contains('fetch') ||
        text.contains('connection') ||
        text.contains('timeout') ||
        text.contains('temporarily unavailable') ||
        text.contains('bad gateway') ||
        text.contains('service unavailable') ||
        text.contains('gateway timeout') ||
        text.contains('internal server error') ||
        text.contains('too many requests');
  }

  static RecordModel profileRecord(Map<String, dynamic> row) {
    final phone = row['phone']?.toString() ?? '';
    return RecordModel.fromJson({
      ...row,
      'id': row['id']?.toString() ?? '',
      'collectionId': '',
      'collectionName': 'users',
      'email': phone.isEmpty ? '' : '$phone@zhirox.local',
      'created': row['created_at']?.toString() ?? '',
      'updated': row['updated_at']?.toString() ?? row['created_at']?.toString() ?? '',
    });
  }

  static String _functionError(dynamic data) {
    final code = data is Map ? data['error']?.toString() ?? '' : data?.toString() ?? '';
    switch (code) {
      case 'phone_exists':
        return 'ئەم ژمارەیە پێشتر تۆمارکراوە';
      case 'invalid_admin':
        return 'بەڕێوەبەری هەڵبژێردراو دروست نییە';
      case 'admin_creation_requires_admin':
        return 'دروستکردنی ئەکاونتی بەڕێوەبەر تەنها لەلایەن بەڕێوەبەرێکی چالاکەوە دەکرێت';
      case 'employee_creation_requires_admin':
        return 'تەنها بەڕێوەبەر دەتوانێت کارمەند دروست بکات';
      case 'cross_tenant_forbidden':
      case 'forbidden':
        return 'دەسەڵاتی ئەم کردارەت نییە';
      case 'missing_permission':
        return 'مۆڵەتی ئەم کردارەت نییە';
      case 'system_owner_required':
        return 'تەنها خاوەنی سیستەم دەتوانێت ئەم کردارە ئەنجام بدات';
      case 'cannot_delete_system_owner':
        return 'هەژماری خاوەنی سیستەم ناتوانرێت بسڕدرێتەوە';
      case 'admin_not_found':
        return 'هەژماری بەڕێوەبەر نەدۆزرایەوە';
      case 'tenant_member_delete_failed':
        return 'سڕینەوەی هەندێک هەژماری ناو مارکێت سەرکەوتوو نەبوو؛ دووبارە هەوڵ بدەرەوە';
      case 'admin_delete_failed':
        return 'سڕینەوەی هەژماری بەڕێوەبەر سەرکەوتوو نەبوو';
      case 'invalid_input':
        return 'زانیارییەکان تەواو یان دروست نین';
      case 'weak_password':
        return 'وشەی نهێنی لانیکەم ١٢ پیت بێت و پیتی گەورە/بچووک، ژمارە و هێمای تایبەت تێدابێت';
      case 'fib_not_configured':
        return 'پارەدانی FIB هێشتا لەلایەن خاوەنی سیستەمەوە چالاک نەکراوە';
      case 'fib_auth_failed':
      case 'payment_create_failed':
      case 'payment_failed':
        return 'دروستکردنی پارەدانی FIB سەرکەوتوو نەبوو';
      case 'payment_not_found':
        return 'پارەدانەکە نەدۆزرایەوە';
      case 'payment_not_found_or_forbidden':
        return 'پارەدانەکە نەدۆزرایەوە یان دەسەڵاتی سڕینەوەت نییە';
      case 'payment_delete_failed':
        return 'سڕینەوەی پارەدانەوەکە سەرکەوتوو نەبوو';
      case 'debt_not_found_or_forbidden':
        return 'قەرزەکە نەدۆزرایەوە یان دەسەڵاتی سڕینەوەت نییە';
      case 'delete_failed':
        return 'سڕینەوەی قەرزەکە سەرکەوتوو نەبوو';
      default:
        return code.isEmpty ? 'هەڵەیەک لە سێرڤەر ڕوویدا' : code;
    }
  }

  static Future<RecordModel> _invokeCreateAccount(Map<String, dynamic> body) async {
    await ensureInitialized();
    try {
      final isEmployee = body['role']?.toString() == 'employee';
      final response = await client.functions.invoke(
        isEmployee ? 'employee-create' : 'account-admin',
        body: isEmployee ? body : {'action': 'create_user', ...body},
      );
      final data = response.data;
      if (data is! Map || data['user'] is! Map) {
        throw _functionError(data);
      }
      return profileRecord(Map<String, dynamic>.from(data['user'] as Map));
    } on FunctionsException catch (e) {
      throw _functionError(e.details ?? e.reasonPhrase ?? e.status);
    }
  }

  // ==================== Auth ====================

  static Future<RecordModel> login(
    String phone,
    String password, {
    required bool Function() isCurrent,
    required void Function(Future<void> Function() discard) onSessionIssued,
  }) async {
    final budget = PasswordLoginBudget(
      const Duration(seconds: 25),
      isCurrent: isCurrent,
    );
    await budget.waitFor(ensureInitialized);
    if (!_passwordTransportReady) {
      throw StateError('A bounded password transport is unavailable.');
    }
    final cleanPhone = phone.trim();
    final email = cleanPhone.contains('@')
        ? cleanPhone
        : '$cleanPhone@zhirox.local';

    try {
      // Do not wrap this shared-SDK call in an outer Future.timeout.
      // The password transport must reject a late response before GoTrue sees it.
      final response = await budget.inScope(
        () => client.auth.signInWithPassword(email: email, password: password),
      );
      final session = response.session;
      final authUser = response.user;
      if (session == null || authUser == null) throw Exception('invalid login');
      onSessionIssued(() => _discardLoginSession(session));
      budget.check();

      final user = await budget.waitFor(() => getUser(authUser.id));
      final role = user.getStringValue('role');
      if (!user.getBoolValue('active')) {
        throw 'ئەم هەژمارە ناچالاک کراوە';
      }
      if (role == 'customer' && !user.getBoolValue('approved')) {
        throw AppStrings.notApproved;
      }

      if (role == 'employee' || role == 'customer') {
        final adminId = user.getStringValue('admin_id');
        if (adminId.isNotEmpty) {
          final admin = await budget.waitFor(
            () => pb.collection('users').getOne(adminId),
          );
          final subEnd = admin.getStringValue('subscription_end');
          if (subEnd.isNotEmpty && DateTime.parse(subEnd).isBefore(DateTime.now())) {
            throw 'ماوەی ڕێکەوتنی بەڕێوەبەرەکەت تەواو بووە. تکایە پەیوەندی بکە بە بەڕێوەبەرەکەت.';
          }
        }
      }
      return user;
    } on AuthException catch (e) {
      // GoTrue maps transport errors to AuthRetryableFetchException first.
      budget.check();
      if (isServiceRestrictionError(e)) {
        throw 'خزمەتگوزاری سێرڤەر کاتێک سنووردار کراوە. تکایە دواتر دووبارە هەوڵ بدە.';
      }
      if (_isRetryableAuthException(e)) {
        throw SocketException('temporary authentication network failure');
      }
      throw Exception('وشەی نهێنی هەڵەیە');
    }
  }

  static Future<void> _discardLoginSession(Session rejected) =>
      discardRejectedPasswordSession(
        issuedToken: rejected.accessToken,
        currentToken: () => client.auth.currentSession?.accessToken,
        signOut: () => client.auth.signOut(scope: SignOutScope.local),
      );

  static Future<Map<String, dynamic>> registerPlatformAdminDevice(
    String deviceId,
  ) async {
    await ensureInitialized();
    final platform = kIsWeb
        ? 'web'
        : switch (defaultTargetPlatform) {
            TargetPlatform.iOS => 'ios',
            TargetPlatform.android => 'android',
            TargetPlatform.macOS => 'macos',
            TargetPlatform.windows => 'windows',
            TargetPlatform.linux => 'linux',
            TargetPlatform.fuchsia => 'fuchsia',
          };
    final label = kIsWeb ? 'ZHIROX Web' : 'ZHIROX ${platform.toUpperCase()}';
    const build = String.fromEnvironment(
      'ZHIROX_BUILD_NUMBER',
      defaultValue: 'unknown',
    );
    final raw = await client.rpc(
      'register_platform_admin_device',
      params: {
        'p_device_id': deviceId,
        'p_platform': platform,
        'p_device_label': label,
        'p_app_version': build,
      },
    );
    if (raw is! Map) throw Exception('invalid_admin_device_state');
    return Map<String, dynamic>.from(raw);
  }

  static Future<void> logout() async {
    await ensureInitialized();
    try {
      await client.removeAllChannels();
    } catch (_) {}
    try {
      await client.auth.signOut();
    } catch (_) {}
  }

  // ==================== Registration ====================

  static Future<RecordModel> registerCustomer({
    required String name,
    String fatherName = '',
    String grandfatherName = '',
    required String phone,
    required String password,
    required String adminId,
  }) {
    return _invokeCreateAccount({
      'role': 'customer',
      'name': name,
      'father_name': fatherName,
      'grandfather_name': grandfatherName,
      'phone': phone.trim(),
      'password': password,
      'admin_id': adminId,
    });
  }

  // ==================== Platform Operations ====================

  static Future<Map<String, dynamic>> getPlatformOperationsState() async {
    await ensureInitialized();
    final raw = await client.rpc('get_platform_operations_state');
    if (raw is! Map) throw Exception('invalid_platform_operations_state');
    return Map<String, dynamic>.from(raw);
  }

  // ==================== Admin Subscription Management ====================

  static Future<int> checkSubscriptionDaysLeft(String adminId) async {
    final admin = await pb.collection('users').getOne(adminId);
    final subEnd = admin.getStringValue('subscription_end');
    if (subEnd.isEmpty) return 9999;
    return DateTime.parse(subEnd).difference(DateTime.now()).inDays;
  }

  static Future<Map<String, dynamic>> createFibSubscriptionPayment(
    String plan,
  ) async {
    await ensureInitialized();
    final response = await client.functions.invoke(
      'fib-subscription-payment',
      body: {'action': 'create', 'plan': plan},
    );
    if (response.data is Map && response.data['error'] != null) {
      throw _functionError(response.data);
    }
    return Map<String, dynamic>.from(response.data as Map);
  }

  static Future<String> checkFibSubscriptionPayment(String localPaymentId) async {
    await ensureInitialized();
    final response = await client.functions.invoke(
      'fib-subscription-payment',
      body: {'action': 'status', 'local_payment_id': localPaymentId},
    );
    if (response.data is Map && response.data['error'] != null) {
      throw _functionError(response.data);
    }
    return (response.data as Map)['status']?.toString() ?? 'pending';
  }

  // ==================== Admin Approval ====================

  static Future<List<RecordModel>> getAdminList() async {
    await ensureInitialized();
    final data = await client.rpc('list_active_markets');
    final rows = (data as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return rows
        .map((row) => profileRecord({
              ...row,
              'role': 'admin',
              'approved': true,
              'active': true,
              'created_at': '',
              'updated_at': '',
            }))
        .toList();
  }

  static Future<List<RecordModel>> getPendingCustomers(String adminId) {
    return getUsers(role: 'customer', adminId: adminId, approved: false);
  }

  static Future<void> approveCustomer(String id, int debtDuration) {
    return updateUser(id, {'approved': true, 'debt_duration': debtDuration});
  }

  static Future<void> rejectCustomer(String id) => deleteUser(id);

  // ==================== Users ====================

  static Future<RecordModel> createUser({
    required String name,
    String fatherName = '',
    String grandfatherName = '',
    required String phone,
    required String password,
    required String role,
    required String createdBy,
    String? adminId,
    bool canAddCustomers = false,
    bool canSetDebtLimit = false,
    bool canSetDueDate = false,
    bool canEditDebts = false,
    bool canSendNotifications = false,
    bool canViewCustomers = true,
    bool canEditCustomers = false,
    bool canDeleteCustomers = false,
    bool canViewDebts = true,
    bool canAddDebts = false,
    bool canDeleteDebts = false,
    bool canRecordPayments = false,
    bool canViewFinancialReports = false,
    bool canExportData = false,
    bool canImportData = false,
    bool canRefundPayments = false,
    bool canRestoreDebts = false,
    bool canManageReceipts = false,
    bool canManageNotifications = false,
    bool canApproveCustomers = false,
    bool canManageEmployees = false,
    bool canViewAuditLog = false,
    bool canManageBackup = false,
    bool canManageDaftarSync = false,
    bool canManageSubscription = false,
    bool canViewDashboard = true,
    bool canViewRecentActivity = true,
    bool canViewTransactions = false,
    bool canEditPayments = false,
    bool canDeletePayments = false,
    bool canCreateStatements = false,
    bool canManageCustomerLinks = false,
    bool canPinCustomers = false,
    bool canManageVipCustomers = false,
    bool canMergeCustomerIdentities = false,
    bool canViewMarketRates = true,
    bool canViewIntelligence = false,
    bool canManageCollections = false,
    bool canViewExpiry = false,
    bool canManageExpiry = false,
    bool canManageSettings = false,
    bool canViewCustomerPhone = false,
    bool canViewCustomerNotes = false,
    bool canEditCustomerNotes = false,
    bool canViewCustomerBalances = false,
    bool canViewPaymentHistory = false,
    bool canCreateReceipts = false,
    bool canEditReceipts = false,
    bool canDeleteReceipts = false,
    bool canExportReceipts = false,
    bool canViewReportSummary = false,
    bool canExportReports = false,
    bool canViewSyncLogs = false,
    bool canRetryFailedSync = false,
    bool canRunManualBackup = false,
    bool canRestoreBackup = false,
    bool canManageNotificationTemplates = false,
    bool canSendBulkNotifications = false,
    bool canManageMarketRateRefresh = false,
    bool canManageSecuritySettings = false,
    Map<String, bool> extraPermissions = const <String, bool>{},
    double debtLimit = 0,
  }) {
    return _invokeCreateAccount({
      'name': name,
      'father_name': fatherName,
      'grandfather_name': grandfatherName,
      'phone': phone.trim(),
      'password': password,
      'role': role,
      'created_by': createdBy,
      'admin_id': adminId ?? createdBy,
      'can_add_customers': canAddCustomers,
      'can_set_debt_limit': canSetDebtLimit,
      'can_set_due_date': canSetDueDate,
      'can_edit_debts': canEditDebts,
      'can_send_notifications': canSendNotifications,
      'can_view_customers': canViewCustomers,
      'can_edit_customers': canEditCustomers,
      'can_delete_customers': canDeleteCustomers,
      'can_view_debts': canViewDebts,
      'can_add_debts': canAddDebts,
      'can_delete_debts': canDeleteDebts,
      'can_record_payments': canRecordPayments,
      'can_view_financial_reports': canViewFinancialReports,
      'can_export_data': canExportData,
      'can_import_data': canImportData,
      'can_refund_payments': canRefundPayments,
      'can_restore_debts': canRestoreDebts,
      'can_manage_receipts': canManageReceipts,
      'can_manage_notifications': canManageNotifications,
      'can_approve_customers': canApproveCustomers,
      'can_manage_employees': canManageEmployees,
      'can_view_audit_log': canViewAuditLog,
      'can_manage_backup': canManageBackup,
      'can_manage_daftar_sync': canManageDaftarSync,
      'can_manage_subscription': canManageSubscription,
      'can_view_dashboard': canViewDashboard,
      'can_view_recent_activity': canViewRecentActivity,
      'can_view_transactions': canViewTransactions,
      'can_edit_payments': canEditPayments,
      'can_delete_payments': canDeletePayments,
      'can_create_statements': canCreateStatements,
      'can_manage_customer_links': canManageCustomerLinks,
      'can_pin_customers': canPinCustomers,
      'can_manage_vip_customers': canManageVipCustomers,
      'can_merge_customer_identities': canMergeCustomerIdentities,
      'can_view_market_rates': canViewMarketRates,
      'can_view_intelligence': canViewIntelligence,
      'can_manage_collections': canManageCollections,
      'can_view_expiry': canViewExpiry,
      'can_manage_expiry': canManageExpiry,
      'can_manage_settings': canManageSettings,
      'can_view_customer_phone': canViewCustomerPhone,
      'can_view_customer_notes': canViewCustomerNotes,
      'can_edit_customer_notes': canEditCustomerNotes,
      'can_view_customer_balances': canViewCustomerBalances,
      'can_view_payment_history': canViewPaymentHistory,
      'can_create_receipts': canCreateReceipts,
      'can_edit_receipts': canEditReceipts,
      'can_delete_receipts': canDeleteReceipts,
      'can_export_receipts': canExportReceipts,
      'can_view_report_summary': canViewReportSummary,
      'can_export_reports': canExportReports,
      'can_view_sync_logs': canViewSyncLogs,
      'can_retry_failed_sync': canRetryFailedSync,
      'can_run_manual_backup': canRunManualBackup,
      'can_restore_backup': canRestoreBackup,
      'can_manage_notification_templates': canManageNotificationTemplates,
      'can_send_bulk_notifications': canSendBulkNotifications,
      'can_manage_market_rate_refresh': canManageMarketRateRefresh,
      'can_manage_security_settings': canManageSecuritySettings,
      ...extraPermissions,
      'debt_limit': debtLimit,
    });
  }

  static Future<void> updateUser(String id, Map<String, dynamic> data) async {
    await ensureInitialized();
    final mutable = Map<String, dynamic>.from(data);
    final botToken = mutable.remove('telegram_bot_token');
    final chatId = mutable.remove('telegram_chat_id');

    if ((botToken != null || chatId != null) && client.auth.currentUser?.id == id) {
      String resolvedToken = botToken?.toString() ?? '';
      String resolvedChat = chatId?.toString() ?? '';
      if (botToken == null || chatId == null) {
        try {
          final current = await client.rpc('get_my_telegram_credentials');
          if (current is List && current.isNotEmpty) {
            final row = Map<String, dynamic>.from(current.first as Map);
            if (botToken == null) resolvedToken = row['bot_token']?.toString() ?? '';
            if (chatId == null) resolvedChat = row['chat_id']?.toString() ?? '';
          }
        } catch (_) {}
      }
      await client.rpc(
        'set_my_telegram_credentials',
        params: {'p_bot_token': resolvedToken, 'p_chat_id': resolvedChat},
      );
    }

    if (mutable.isEmpty) return;
    try {
      final response = await client.functions.invoke(
        'update-account',
        body: {'user_id': id, 'data': mutable},
      );
      if (response.data is Map && response.data['error'] != null) {
        throw _functionError(response.data);
      }
    } on FunctionsException catch (e) {
      throw _functionError(e.details ?? e.reasonPhrase ?? e.status);
    }
  }

  static Future<void> changePassword({
    required String userId,
    required String oldPassword,
    required String newPassword,
  }) async {
    await ensureInitialized();
    _requireStrongPassword(newPassword);
    if (client.auth.currentUser?.id != userId) {
      throw Exception('دەسەڵاتی گۆڕینی ئەم وشەی نهێنییەت نییە');
    }
    final profile = await getUser(userId);
    final phone = profile.getStringValue('phone');
    try {
      await client.auth.signInWithPassword(
        email: '$phone@zhirox.local',
        password: oldPassword,
      );
    } on AuthException catch (_) {
      throw Exception('وشەی نهێنیی کۆن هەڵەیە');
    }
    await client.auth.updateUser(UserAttributes(password: newPassword));
  }

  static Future<void> resetUserPassword({
    required String userId,
    required String newPassword,
  }) async {
    await ensureInitialized();
    _requireStrongPassword(newPassword);
    try {
      final response = await client.functions.invoke(
        'account-admin',
        body: {
          'action': 'reset_password',
          'user_id': userId,
          'new_password': newPassword,
        },
      );
      if (response.data is Map && response.data['error'] != null) {
        throw _functionError(response.data);
      }
    } on FunctionsException catch (e) {
      throw _functionError(e.details ?? e.reasonPhrase ?? e.status);
    }
  }

  static Future<void> deleteUser(String id) async {
    await ensureInitialized();
    try {
      final response = await client.functions.invoke(
        'account-admin',
        body: {'action': 'delete_user', 'user_id': id},
      );
      if (response.data is Map && response.data['error'] != null) {
        throw _functionError(response.data);
      }
    } on FunctionsException catch (e) {
      throw _functionError(e.details ?? e.reasonPhrase ?? e.status);
    }
  }


  static List<RecordModel> _dedupeRecordsById(
    Iterable<RecordModel> records,
  ) {
    final seen = <String>{};
    return records.where((record) {
      final id = record.id.trim();
      return id.isEmpty || seen.add(id);
    }).toList(growable: false);
  }

  static Future<List<RecordModel>> getPinnedCustomers({
    String search = '',
  }) async {
    await ensureInitialized();
    final raw = await client.rpc(
      'get_pinned_customers',
      params: {'p_search': search.trim()},
    );
    if (raw is! List) throw const FormatException('invalid pinned customers');
    return raw
        .whereType<Map>()
        .map((row) => profileRecord(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  static Future<Map<String, dynamic>> getCustomerDebtLimitRecommendation(
    String customerId,
  ) async {
    await ensureInitialized();
    final raw = await client.rpc(
      'get_customer_debt_limit_recommendation',
      params: {'p_customer_id': customerId},
    );
    if (raw is! Map) {
      throw const FormatException('invalid debt limit recommendation');
    }
    return Map<String, dynamic>.from(raw);
  }

  static Future<List<RecordModel>> getUsers({
    String? role,
    String? search,
    String? adminId,
    bool? approved,
  }) async {
    if (search != null && search.isNotEmpty) {
      await ensureInitialized();
      const pageSize = 100;
      var offset = 0;
      final users = <RecordModel>[];
      while (true) {
        final raw = await client.rpc('search_profiles_page', params: {
          'p_search': search,
          'p_role': role,
          'p_admin_id': adminId,
          'p_approved': approved,
          'p_limit': pageSize,
          'p_offset': offset,
        });
        if (raw is! List) throw const FormatException('invalid profile search');
        for (final item in raw) {
          if (item is Map) {
            users.add(profileRecord(Map<String, dynamic>.from(item)));
          }
        }
        if (raw.length < pageSize) break;
        offset += pageSize;
      }
      return _dedupeRecordsById(users);
    }
    await ensureInitialized();
    const pageSize = 500;
    var offset = 0;
    final users = <RecordModel>[];
    while (true) {
      dynamic query = client.from('profiles').select();
      if (role != null) query = query.eq('role', role);
      if (adminId != null) query = query.eq('admin_id', adminId);
      if (approved != null) query = query.eq('approved', approved);
      final raw = await query
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .range(offset, offset + pageSize - 1);
      final page = (raw as List)
          .map((row) => profileRecord(Map<String, dynamic>.from(row as Map)))
          .toList(growable: false);
      users.addAll(page);
      if (page.length < pageSize) break;
      offset += pageSize;
    }
    return _dedupeRecordsById(users);
  }

  static Future<Map<String, dynamic>> getCustomerDirectoryPage({
    String search = '',
    int limit = 60,
    Map<String, dynamic>? cursor,
  }) async {
    await ensureInitialized();

    Map<String, dynamic> data;
    try {
      final envelope = await DaftarLiveReadService.invokeMap(
        'customer_directory',
        {
          'search': search.trim(),
          'limit': limit.clamp(1, 100),
          'cursor': ?cursor,
        },
      );
      data = envelope.data;
    } catch (_) {
      final params = <String, dynamic>{
        'p_search': search.trim(),
        'p_filter': 'all',
        'p_limit': limit.clamp(1, 100),
      };
      final cursorCreatedAt = cursor?['created_at']?.toString() ?? '';
      final cursorId = cursor?['id']?.toString() ?? '';
      if (cursorCreatedAt.isNotEmpty && cursorId.isNotEmpty) {
        params['p_cursor_created_at'] = cursorCreatedAt;
        params['p_cursor_id'] = cursorId;
      }

      final raw = await client.rpc(
        'get_customer_directory_page_filtered',
        params: params,
      );
      if (raw is! Map) {
        throw const FormatException('invalid customer directory page');
      }
      data = Map<String, dynamic>.from(raw);
    }

    final users = <RecordModel>[];
    final inbox = <String, Map<String, dynamic>>{};
    final seenUserIds = <String>{};
    final items = data['items'];
    if (items is List) {
      for (final item in items) {
        if (item is! Map) continue;
        final row = Map<String, dynamic>.from(item);
        final user = profileRecord(row);
        if (user.id.isEmpty || !seenUserIds.add(user.id)) continue;
        users.add(user);
        inbox[user.id] = {
          'customer_id': user.id,
          'remaining': row['remaining'],
          'open_debt_count': row['open_debt_count'],
          'last_activity_at': row['last_activity_at'],
          'last_kind': row['last_kind'],
          'last_amount': row['last_amount'],
          'last_preview': row['last_preview'],
          'last_event_type': row['last_event_type'],
          'unread': row['unread'] == true,
        };
      }
    }
    return {
      'items': users,
      'inbox': inbox,
      'totalItems': int.tryParse('${data['total_count'] ?? 0}') ?? 0,
      'hasMore': data['has_more'] == true,
      'nextCursor': data['next_cursor'] is Map
          ? Map<String, dynamic>.from(data['next_cursor'] as Map)
          : null,
    };
  }

/// Loads every approved customer through the server-paginated directory.
/// This is used by selectors that must not silently hide customers after
/// the first 500 records.
static Future<List<RecordModel>> getAllApprovedCustomers() async {
  final customers = <RecordModel>[];
  final seenCustomerIds = <String>{};
  Map<String, dynamic>? cursor;

  while (true) {
    final page = await getCustomerDirectoryPage(
      limit: 100,
      cursor: cursor,
    );
    final items = List<RecordModel>.from(
      page['items'] as List? ?? const [],
    );
    customers.addAll(
      items.where(
        (customer) =>
            customer.getBoolValue('approved') &&
            customer.id.isNotEmpty &&
            seenCustomerIds.add(customer.id),
      ),
    );
    if (page['hasMore'] != true) break;
    final next = page['nextCursor'];
    if (next is! Map || next.isEmpty) {
      throw const FormatException('invalid customer directory cursor');
    }
    cursor = Map<String, dynamic>.from(next);
  }

  return customers;
}

  static String _normalizeDuplicateName(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'\\s+'), ' ');
  }

  static Future<List<RecordModel>> findPotentialDuplicateCustomers({
    required String name,
    required String adminId,
  }) async {
    final normalized = _normalizeDuplicateName(name);
    if (normalized.isEmpty || adminId.trim().isEmpty) {
      return const <RecordModel>[];
    }
    final candidates = await getUsers(
      role: 'customer',
      search: name.trim(),
      adminId: adminId.trim(),
    );
    return _dedupeRecordsById(
      candidates.where(
        (customer) =>
            _normalizeDuplicateName(customer.getStringValue('name')) ==
            normalized,
      ),
    ).take(5).toList(growable: false);
  }

  static Future<RecordModel> getUser(String id) async {
    var user = await pb.collection('users').getOne(id);
    await ensureInitialized();
    if (client.auth.currentUser?.id == id) {
      try {
        final data = await client.rpc('get_my_telegram_credentials');
        if (data is List && data.isNotEmpty) {
          final creds = Map<String, dynamic>.from(data.first as Map);
          final json = user.toJson();
          json['telegram_bot_token'] = creds['bot_token']?.toString() ?? '';
          json['telegram_chat_id'] = creds['chat_id']?.toString() ?? '';
          user = RecordModel.fromJson(json);
        }
      } catch (_) {}
    }
    return user;
  }

  // ==================== Debts ====================

  static Future<List<Map<String, dynamic>>> getDebtInstallments(
    String debtId,
  ) async {
    await ensureInitialized();
    final raw = await client
        .from('debt_installments')
        .select(
          'id,debt_id,customer_id,installment_no,amount,due_date,status,paid_at,created_at,updated_at',
        )
        .eq('debt_id', debtId)
        .neq('status', 'cancelled')
        .order('installment_no');
    return (raw as List)
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  static Future<List<Map<String, dynamic>>> setDebtInstallmentSchedule(
    String debtId,
    List<Map<String, dynamic>> schedule,
  ) async {
    await ensureInitialized();
    final raw = await client.rpc(
      'set_debt_installment_schedule',
      params: {
        'p_debt_id': debtId,
        'p_schedule': schedule,
      },
    );
    if (raw is! List) {
      throw const FormatException('invalid installment schedule response');
    }
    return raw
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  static Future<double> getCustomerBalance(String customerId) async {
    await ensureInitialized();
    final raw = await client.rpc(
      'get_customer_effective_balance',
      params: {'p_customer_id': customerId},
    );
    return _financeDouble(raw);
  }

  static String _mimeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    return 'image/jpeg';
  }

  static Future<String> _uploadReceipt(
    String sourcePath,
    String createdBy,
    String customerId,
  ) async {
    await ensureInitialized();
    final creator = await getUser(createdBy);
    final tenantId = creator.getStringValue('role') == 'admin'
        ? creator.id
        : creator.getStringValue('admin_id');
    if (tenantId.isEmpty) throw Exception('tenant not found');
    final ext = sourcePath.contains('.') ? sourcePath.substring(sourcePath.lastIndexOf('.')) : '.jpg';
    if (customerId.trim().isEmpty) {
      throw Exception('customer not found');
    }
    final storagePath =
        '$tenantId/${customerId.trim()}/${DateTime.now().microsecondsSinceEpoch}$ext';
    final bytes = await File(sourcePath).readAsBytes();
    await client.storage.from('receipts').uploadBinary(
      storagePath,
      bytes,
      fileOptions: FileOptions(contentType: _mimeForPath(sourcePath), upsert: false),
    );
    return storagePath;
  }

  static Future<String?> _verifyCustomerCreditPolicyForDebt({
    required String customerId,
    required double amount,
    required String dueDate,
    String? customCreatedDate,
  }) async {
    await ensureInitialized();
    final balance = await getCustomerBalance(customerId);
    final raw = await client.rpc(
      'evaluate_customer_credit_policy',
      params: {
        'p_customer_id': customerId,
        'p_debt_amount': amount,
        'p_projected_balance': balance + amount,
      },
    );
    if (raw is! Map) {
      throw const FormatException('invalid customer credit policy');
    }
    final policy = Map<String, dynamic>.from(raw);
    final decision = policy['decision']?.toString() ?? 'blocked';
    final reason = policy['reason']?.toString() ?? 'policy_unavailable';

    if (decision == 'blocked') {
      if (reason == 'blacklist') {
        throw Exception('ئەم کڕیارە لە Blacklist ـدایە؛ قەرزی نوێ ڕێگەپێنەدراوە.');
      }
      throw Exception('قەرزی نوێ بۆ ئەم کڕیارە کاتیی قوفڵ کراوە.');
    }
    if (decision == 'approval_required') {
      throw Exception('ئەم قەرزە پێویستی بە پەسەندکردن هەیە.');
    }

    final maxDebtDays = (policy['max_debt_days'] as num?)?.toInt();
    if (maxDebtDays != null && maxDebtDays > 0) {
      final due = DateTime.tryParse(dueDate.trim());
      if (due == null) {
        throw Exception('بۆ ئەم کڕیارە بەرواری کۆتایی قەرز پێویستە.');
      }
      final custom = customCreatedDate == null
          ? null
          : DateTime.tryParse(customCreatedDate);
      final base = (custom ?? DateTime.now()).toLocal();
      final localDue = due.toLocal();
      final days = DateTime(localDue.year, localDue.month, localDue.day)
          .difference(DateTime(base.year, base.month, base.day))
          .inDays;
      if (days > maxDebtDays) {
        throw Exception('ماوەی ئەم قەرزە نابێت لە $maxDebtDays ڕۆژ زیاتر بێت.');
      }
    }

    final approvalId = policy['approved_request_id']?.toString() ?? '';
    return approvalId.isEmpty ? null : approvalId;
  }

  static Future<RecordModel> createDebt({
    required String customerId,
    required String description,
    required double amount,
    double? subtotal,
    double discountPercent = 0,
    required String dueDate,
    required String createdBy,
    String currency = 'IQD',
    double dollarRate = 0,
    double amountUsd = 0,
    List<Map<String, dynamic>>? items,
    String? createdByName,
    String? marketName,
    String? customCreatedDate,
    String? receiptImagePath,
    String? referenceKind,
    String? referenceId,
  }) async {
    final approvedRequestId = await _verifyCustomerCreditPolicyForDebt(
      customerId: customerId,
      amount: amount,
      dueDate: dueDate,
      customCreatedDate: customCreatedDate,
    );

    String receiptPath = '';
    if (receiptImagePath != null && receiptImagePath.isNotEmpty) {
      receiptPath = await _uploadReceipt(
        receiptImagePath,
        createdBy,
        customerId,
      );
    }

    final body = <String, dynamic>{
      'customer': customerId,
      'description': description,
      'subtotal': subtotal ?? amount,
      'discount_percent': discountPercent,
      'amount': amount,
      'remaining': amount,
      'due_date': dueDate.trim().isEmpty ? null : dueDate,
      'status': 'pending',
      'created_by': createdBy,
      'currency': currency,
      'dollar_rate': dollarRate,
      'amount_usd': amountUsd,
      'items': jsonEncode(items ?? const <Map<String, dynamic>>[]),
      if (customCreatedDate != null && customCreatedDate.isNotEmpty)
        'custom_date': customCreatedDate,
      if (receiptPath.isNotEmpty) 'receipt_image': receiptPath,
      if (referenceKind != null &&
          referenceKind.isNotEmpty &&
          referenceId != null &&
          referenceId.isNotEmpty)
        'reference_kind': referenceKind,
      if (referenceKind != null &&
          referenceKind.isNotEmpty &&
          referenceId != null &&
          referenceId.isNotEmpty)
        'reference_id': referenceId,
    };

    RecordModel created;
    try {
      created = await pb.collection('debts').create(body: body);
    } catch (error) {
      if (receiptPath.isNotEmpty) {
        try {
          await client.storage.from('receipts').remove([receiptPath]);
        } catch (_) {}
      }
      rethrow;
    }

    if (approvedRequestId != null) {
      try {
        await client.rpc(
          'consume_credit_approval',
          params: {'p_request_id': approvedRequestId},
        );
      } catch (_) {
        // The debt write is authoritative. A stale approval marker should not
        // roll back a successful financial record.
      }
    }

    await enqueueDebtPushBestEffort(
      debtId: created.id,
      invoke: (debtId) async {
        final response = await client.functions.invoke(
          'customer-push-events',
          body: {
            'action': 'enqueue_debt',
            'debt_id': debtId,
          },
        );
        final data = response.data;
        if (data is Map && data['error'] != null) {
          throw _functionError(data);
        }
      },
    );

    try {
      final formattedAmount =
          '${amount.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')} د.ع';
      String senderName = createdByName ?? 'کارمەند';
      String resolvedMarketName = marketName ?? '';
      try {
        final creator = await getUser(createdBy);
        if (creator.getStringValue('role') == 'admin') {
          senderName = creator.getStringValue('name');
          if (resolvedMarketName.isEmpty) {
            resolvedMarketName = creator.getStringValue('market_name');
          }
        } else {
          final adminId = creator.getStringValue('admin_id');
          if (adminId.isNotEmpty) {
            final admin = await getUser(adminId);
            senderName = admin.getStringValue('name');
            if (resolvedMarketName.isEmpty) {
              resolvedMarketName = admin.getStringValue('market_name');
            }
          }
        }
      } catch (_) {}
      final marketLine = resolvedMarketName.isEmpty ? '' : '$resolvedMarketName\n';
      final dueLine = dueDate.isEmpty ? '' : '\nبەرواری دانەوە: ${dueDate.replaceAll('-', '/')}';
      await createNotification(
        customerId: customerId,
        message: '$marketLineقەرزی $formattedAmount لەلایەن $senderName زیادکرا.$dueLine',
        senderId: createdBy,
        type: 'debt_created',
      );
    } catch (_) {}

    return await getDebt(created.id);
  }

  static Future<void> updateDebt(String id, Map<String, dynamic> data) async {
    final normalized = Map<String, dynamic>.from(data);
    for (final key in const ['due_date', 'custom_date']) {
      final value = normalized[key];
      if (value is String && value.trim().isEmpty) {
        normalized[key] = null;
      }
    }
    await pb.collection('debts').update(id, body: normalized);
  }

  static Future<void> deleteDebt(String id) async {
    await ensureInitialized();
    try {
      final response = await client.functions.invoke(
        'debt-restore-admin',
        body: {'action': 'delete', 'debt_id': id},
      );
      final data = response.data;
      if (data is! Map || data['deleted'] != true) {
        throw _functionError(data);
      }
    } on FunctionsException catch (e) {
      throw _functionError(e.details ?? e.reasonPhrase ?? e.status);
    }
  }

  static Future<List<RecordModel>> getDebts({
    String? customerId,
    String? status,
    String? createdBy,
    String? adminId,
    int page = 1,
    int perPage = 500,
    String? filter,
  }) async {
    final filters = <String>[];
    if (customerId != null) filters.add('customer = "${_sanitize(customerId)}"');
    if (status != null) filters.add('status = "${_sanitize(status)}"');
    if (createdBy != null) filters.add('created_by = "${_sanitize(createdBy)}"');
    if (adminId != null) filters.add('customer.admin_id = "${_sanitize(adminId)}"');
    if (filter != null && filter.isNotEmpty) filters.add(filter);
    final result = await pb.collection('debts').getList(
      page: page,
      perPage: perPage,
      filter: filters.join(' && '),
      sort: '-created',
      expand: 'customer,created_by',
    );
    return result.items;
  }

  /// Loads the complete debt history for an admin instead of silently
  /// truncating account statements at Supabase/PocketBase's page boundary.
  static Future<List<RecordModel>> getAllAdminDebts({
    required String adminId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    await ensureInitialized();
    final params = <String, dynamic>{'admin_id': adminId};
    if (fromDate != null) {
      params['from'] = fromDate.toUtc().toIso8601String();
    }
    if (toDate != null) {
      params['to'] = toDate.toUtc().toIso8601String();
    }
    final envelope = await DaftarLiveReadService.invokeMap(
      'admin_all_debts',
      params,
    );
    final rawItems = envelope.data['items'];
    if (rawItems is! List) {
      throw const FormatException('invalid admin debt statement');
    }
    final records = rawItems
        .whereType<Map>()
        .map((row) => _debtRecordFromExpandedRaw(
              Map<String, dynamic>.from(row),
            ))
        .toList(growable: false);
    records.sort((a, b) {
      final aCreated = DateTime.tryParse(a.getStringValue('created'));
      final bCreated = DateTime.tryParse(b.getStringValue('created'));
      if (aCreated == null && bCreated == null) return b.id.compareTo(a.id);
      if (aCreated == null) return 1;
      if (bCreated == null) return -1;
      final byCreated = bCreated.compareTo(aCreated);
      return byCreated != 0 ? byCreated : b.id.compareTo(a.id);
    });
    return records;
  }

  static Future<Map<String, dynamic>> getDebtsPaginated({
    String? customerId,
    String? status,
    String? createdBy,
    String? adminId,
    int page = 1,
    int perPage = 20,
    String? filter,
  }) async {
    if (customerId != null &&
        createdBy == null &&
        adminId == null &&
        (filter == null || filter.isEmpty)) {
      await ensureInitialized();
      final envelope = await DaftarLiveReadService.invokeMap(
        'customer_debts_page',
        {
          'customer_id': customerId,
          'status': status,
          'page': page,
          'limit': perPage,
        },
      );
      final data = envelope.data;
      final items = <RecordModel>[];
      final rawItems = data['items'];
      if (rawItems is List) {
        for (final item in rawItems) {
          if (item is Map) {
            items.add(_debtRecordFromRaw(Map<String, dynamic>.from(item)));
          }
        }
      }
      final totalItems = int.tryParse('${data['total_count'] ?? 0}') ?? 0;
      return {
        'items': items,
        'totalItems': totalItems,
        'totalPages': totalItems == 0 ? 0 : (totalItems / perPage).ceil(),
      };
    }

    final filters = <String>[];
    if (customerId != null) filters.add('customer = "${_sanitize(customerId)}"');
    if (status != null) filters.add('status = "${_sanitize(status)}"');
    if (createdBy != null) filters.add('created_by = "${_sanitize(createdBy)}"');
    if (adminId != null) filters.add('customer.admin_id = "${_sanitize(adminId)}"');
    if (filter != null && filter.isNotEmpty) filters.add(filter);
    final result = await pb.collection('debts').getList(
      page: page,
      perPage: perPage,
      filter: filters.join(' && '),
      sort: '-created',
      expand: 'customer,created_by',
    );
    return {
      'items': result.items,
      'totalItems': result.totalItems,
      'totalPages': result.totalPages,
    };
  }

  static Future<RecordModel> getDebt(String id) async {
    await ensureInitialized();
    final envelope = await DaftarLiveReadService.invokeMap(
      'debt_detail',
      {'debt_id': id},
    );
    return _debtRecordFromExpandedRaw(envelope.data);
  }

  // ==================== Payments ====================

  static Future<void> deletePayment(String id) async {
    await ensureInitialized();
    try {
      final response = await client.functions.invoke(
        'debt-restore-admin',
        body: {'action': 'delete_payment', 'payment_id': id},
      );
      final data = response.data;
      if (data is! Map || data['payment_deleted'] != true) {
        throw _functionError(data);
      }
    } on FunctionsException catch (e) {
      throw _functionError(e.details ?? e.reasonPhrase ?? e.status);
    }
  }

  static Future<void> deleteGeneralPayment(String id) async {
    await ensureInitialized();
    try {
      final response = await client.functions.invoke(
        'debt-restore-admin',
        body: {
          'action': 'delete_general_payment',
          'general_payment_id': id,
        },
      );
      final data = response.data;
      if (data is! Map || data['payment_deleted'] != true) {
        throw _functionError(data);
      }
    } on FunctionsException catch (e) {
      throw _functionError(e.details ?? e.reasonPhrase ?? e.status);
    }
  }

  static Future<RecordModel> createPayment({
    required String debtId,
    required double amount,
    String? note,
    required String createdBy,
    String? createdByName,
    String? referenceKind,
    String? referenceId,
  }) async {
    await ensureInitialized();
  final response = await client.functions.invoke(
    'record-payment',
    body: {
      'debt_id': debtId,
      'amount': amount,
      'note': note ?? '',
      'reference_kind': referenceKind,
      'reference_id': referenceId,
    },
  );
  if (response.data is Map && response.data['error'] != null) {
    throw _functionError(response.data);
  }
  final rpcResult = response.data;

  Map<String, dynamic>? paymentRow;
  if (rpcResult is Map) {
    paymentRow = Map<String, dynamic>.from(rpcResult);
  } else if (rpcResult is List && rpcResult.isNotEmpty && rpcResult.first is Map) {
    paymentRow = Map<String, dynamic>.from(rpcResult.first as Map);
  }
  final paymentId = paymentRow?['id']?.toString() ?? '';
  if (paymentId.isEmpty) {
    throw Exception('پارەدانەوە تۆمار نەکرا');
  }

  final payment = await pb.collection('payments').getOne(paymentId);
  final debt = await getDebt(debtId);
  final newRemaining = debt.getDoubleValue('remaining');

      try {
      final customerId = debt.getStringValue('customer');
      if (customerId.isNotEmpty) {
        String senderName = createdByName ?? '';
        if (senderName.isEmpty) {
          try {
            final creator = await getUser(createdBy);
            if (creator.getStringValue('role') == 'admin') {
              senderName = creator.getStringValue('name');
            } else {
              final adminId = creator.getStringValue('admin_id');
              senderName = adminId.isEmpty
                  ? creator.getStringValue('name')
                  : (await getUser(adminId)).getStringValue('name');
            }
          } catch (_) {
            senderName = 'بەڕێوەبەر';
          }
        }
        final formattedAmount =
            '${amount.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')} د.ع';
        final formattedRemaining =
            '${newRemaining.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')} د.ع';
        final message = newRemaining <= 0
            ? '✅ قەرزەکەت بە تەواوی دراوەتەوە!\nبڕی دراو: $formattedAmount لەلایەن $senderName 🎉'
            : '💰 پارەدانەوەی $formattedAmount تۆمارکرا.\nلەلایەن $senderName\nماوە: $formattedRemaining';
        await createNotification(
          customerId: customerId,
          message: message,
          senderId: createdBy,
          type: 'payment',
        );
      }
    } catch (_) {}

    return payment;
  }

  static Future<List<RecordModel>> getPayments({
    String? debtId,
    String? createdBy,
    String? customerId,
  }) async {
    if (debtId != null && customerId == null) {
      await ensureInitialized();
      final envelope = await DaftarLiveReadService.invokeMap(
        'debt_payments',
        {'debt_id': debtId},
      );
      final rawItems = envelope.data['items'];
      if (rawItems is! List) {
        throw const FormatException('invalid debt payments');
      }
      return rawItems
          .whereType<Map>()
          .map((row) => _paymentRecordFromExpandedRaw(
                Map<String, dynamic>.from(row),
              ))
          .where((record) =>
              createdBy == null ||
              record.getStringValue('created_by') == createdBy)
          .toList(growable: false);
    }

    if (customerId != null && debtId == null) {
      await ensureInitialized();
      final payments = <RecordModel>[];
      Map<String, dynamic>? cursor;
      for (var page = 0; page < 10000; page++) {
        final envelope = await DaftarLiveReadService.invokeMap(
          'customer_timeline',
          {
            'customer_id': customerId,
            'limit': 100,
            'cursor': ?cursor,
          },
        );
        final data = envelope.data;
        final items = data['items'];
        if (items is List) {
          for (final rawItem in items) {
            if (rawItem is! Map) continue;
            final item = Map<String, dynamic>.from(rawItem);
            if (item['kind']?.toString() != 'payment') continue;
            final recordRaw = item['record'];
            if (recordRaw is! Map) continue;
            final record = Map<String, dynamic>.from(recordRaw);
            if (createdBy != null &&
                record['created_by']?.toString() != createdBy) {
              continue;
            }
            Map<String, dynamic>? related;
            final relatedRaw = item['related_debt'];
            if (relatedRaw is Map) {
              related = Map<String, dynamic>.from(relatedRaw);
            }
            payments.add(_paymentRecordFromRaw(record, relatedDebt: related));
          }
        }
        if (data['has_more'] != true) break;
        final next = data['next_cursor'];
        if (next is! Map) {
          throw const FormatException('invalid customer timeline cursor');
        }
        cursor = Map<String, dynamic>.from(next);
      }
      payments.sort((a, b) {
        final byCreated =
            b.getStringValue('created').compareTo(a.getStringValue('created'));
        return byCreated != 0 ? byCreated : b.id.compareTo(a.id);
      });
      return payments;
    }

  final filters = <String>[];
  if (debtId != null) filters.add('debt = "${_sanitize(debtId)}"');
  if (createdBy != null) {
    filters.add('created_by = "${_sanitize(createdBy)}"');
  }
  if (customerId != null) {
    filters.add('debt.customer = "${_sanitize(customerId)}"');
  }
  final result = await pb.collection('payments').getList(
    filter: filters.join(' && '),
    sort: '-created',
    expand: 'debt,created_by,debt.customer',
    perPage: 500,
  );
  return result.items;
}

  static Future<Map<String, double>> getEmployeeStats(String employeeId) async {
    await ensureInitialized();
    final envelope = await DaftarLiveReadService.invokeMap(
      'employee_stats',
      {'employee_id': employeeId},
    );
    final data = envelope.data;
    return {
      'totalDebtsCreated': _financeDouble(data['total_debts_created']),
      'totalPaymentsCollected': _financeDouble(
        data['total_payments_collected'],
      ),
    };
  }

  static Future<Map<String, int>> getDebtCounts({required String adminId}) async {
    await ensureInitialized();
    final raw = await client.rpc(
      'get_admin_debt_counts',
      params: {'p_admin_id': adminId},
    );
    if (raw is! Map) throw const FormatException('invalid debt counts');
    final data = Map<String, dynamic>.from(raw);
    return {
      'pending': int.tryParse('${data['pending'] ?? 0}') ?? 0,
      'partial': int.tryParse('${data['partial'] ?? 0}') ?? 0,
      'paid': int.tryParse('${data['paid'] ?? 0}') ?? 0,
    };
  }

  static RecordModel _financialEventRecord(Map<String, dynamic> row) {
    final created = row['created_at']?.toString() ?? '';
    return RecordModel.fromJson({
      ...row,
      'id': row['id']?.toString() ?? '',
      'collectionId': '',
      'collectionName': 'financial_events',
      'created': created,
      'updated': created,
    });
  }

  static Future<List<RecordModel>> getFinancialEvents(String customerId) async {
    await ensureInitialized();
    const pageSize = 500;
    var offset = 0;
    final events = <RecordModel>[];
    while (true) {
      final data = await client
          .from('financial_events')
          .select()
          .eq('customer_id', customerId)
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .range(offset, offset + pageSize - 1);
      for (final row in data) {
        events.add(
          _financialEventRecord(Map<String, dynamic>.from(row)),
        );
      }
      if (data.length < pageSize) break;
      offset += pageSize;
    }
    return events.reversed.toList(growable: false);
  }

  static double _financeDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static RecordModel _debtRecordFromRaw(Map<String, dynamic> row) {
    final items = row['items'];
    final created = row['created_at']?.toString() ?? row['created']?.toString() ?? '';
    final updated = row['updated_at']?.toString() ?? row['updated']?.toString() ?? created;
    return RecordModel.fromJson({
      ...row,
      'id': row['id']?.toString() ?? '',
      'collectionId': '',
      'collectionName': 'debts',
      'customer': row['customer_id']?.toString() ?? row['customer']?.toString() ?? '',
      'receipt_image': row['receipt_image_path']?.toString() ??
          row['receipt_image']?.toString() ??
          '',
      'items': items is String ? items : jsonEncode(items ?? const <dynamic>[]),
      'created': created,
      'updated': updated,
    });
  }

  static RecordModel _debtRecordFromExpandedRaw(Map<String, dynamic> raw) {
    final row = Map<String, dynamic>.from(raw);
    final customerRaw = row.remove('customer_expand');
    final creatorRaw = row.remove('debt_creator_expand');
    final json = _debtRecordFromRaw(row).toJson();
    final expand = <String, dynamic>{};
    if (customerRaw is Map) {
      expand['customer'] =
          profileRecord(Map<String, dynamic>.from(customerRaw)).toJson();
    }
    if (creatorRaw is Map) {
      expand['created_by'] =
          profileRecord(Map<String, dynamic>.from(creatorRaw)).toJson();
    }
    if (expand.isNotEmpty) json['expand'] = expand;
    return RecordModel.fromJson(json);
  }

  static RecordModel _paymentRecordFromExpandedRaw(Map<String, dynamic> raw) {
    final row = Map<String, dynamic>.from(raw);
    final debtRaw = row.remove('debt_expand');
    final creatorRaw = row.remove('creator_expand');
    final json = _paymentRecordFromRaw(row).toJson();
    final expand = <String, dynamic>{};
    if (debtRaw is Map) {
      expand['debt'] =
          _debtRecordFromExpandedRaw(Map<String, dynamic>.from(debtRaw)).toJson();
    }
    if (creatorRaw is Map) {
      expand['created_by'] =
          profileRecord(Map<String, dynamic>.from(creatorRaw)).toJson();
    }
    if (expand.isNotEmpty) json['expand'] = expand;
    return RecordModel.fromJson(json);
  }

  static RecordModel _paymentRecordFromRaw(
    Map<String, dynamic> row, {
    Map<String, dynamic>? relatedDebt,
  }) {
    final created = row['created_at']?.toString() ?? row['created']?.toString() ?? '';
    final json = <String, dynamic>{
      ...row,
      'id': row['id']?.toString() ?? '',
      'collectionId': '',
      'collectionName': 'payments',
      'debt': row['debt_id']?.toString() ?? row['debt']?.toString() ?? '',
      'created': created,
      'updated': row['updated_at']?.toString() ?? created,
    };
    if (relatedDebt != null) {
      json['expand'] = <String, dynamic>{
        'debt': _debtRecordFromRaw(relatedDebt).toJson(),
      };
    }
    return RecordModel.fromJson(json);
  }

  static Future<Map<String, Map<String, dynamic>>> getCustomerInboxRows(
    List<String> customerIds,
  ) async {
    if (customerIds.isEmpty) return const {};
    await ensureInitialized();
    final raw = await client.rpc(
      'get_customer_inbox_rows',
      params: {'p_customer_ids': customerIds},
    );
    if (raw is! List) throw Exception('invalid customer inbox rows');
    final result = <String, Map<String, dynamic>>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final row = Map<String, dynamic>.from(item);
      final customerId = row['customer_id']?.toString() ?? '';
      if (customerId.isNotEmpty) result[customerId] = row;
    }
    return result;
  }

  static Future<void> markFinancialChatRead(
    String customerId, {
    required DateTime readThrough,
  }) async {
    await ensureInitialized();
    await client.rpc(
      'mark_financial_chat_read_through',
      params: {
        'p_customer_id': customerId,
        'p_read_through': readThrough.toUtc().toIso8601String(),
      },
    );
  }

  static Future<Map<String, dynamic>> getCustomerFinanceSnapshot(
    String customerId,
  ) async {
    await ensureInitialized();
    final envelope = await DaftarLiveReadService.invokeMap(
      'customer_finance_snapshot',
      {'customer_id': customerId},
    );
    final data = envelope.data;
    final openRaw = data['open_debts'];
    final openDebts = <RecordModel>[];
    if (openRaw is List) {
      for (final item in openRaw) {
        if (item is Map) {
          openDebts.add(_debtRecordFromRaw(Map<String, dynamic>.from(item)));
        }
      }
    }
    return {
      'totalDebtIqd': _financeDouble(data['total_debt_iqd']),
      'totalRemainingIqd': _financeDouble(data['total_remaining_iqd']),
      'totalPaidIqd': _financeDouble(data['total_paid_iqd']),
      'generalPaidIqd': _financeDouble(data['general_paid_iqd']),
      'grossRemainingIqd': _financeDouble(data['gross_remaining_iqd']),
      'openDebtCount': int.tryParse('${data['open_debt_count'] ?? 0}') ?? 0,
      'openDebts': openDebts,
      'complete': data['complete'] == true,
    };
  }

  static Future<Map<String, dynamic>> getCustomerFinancialTimelinePage({
    required String customerId,
    int limit = 50,
    Map<String, dynamic>? cursor,
  }) async {
    await ensureInitialized();
    final envelope = await DaftarLiveReadService.invokeMap(
      'customer_timeline',
      {
        'customer_id': customerId,
        'limit': limit.clamp(1, 100),
        'cursor': ?cursor,
      },
    );
    final data = envelope.data;
    final debts = <RecordModel>[];
    final payments = <RecordModel>[];
    final financialEvents = <RecordModel>[];
    final rawItems = data['items'];
    if (rawItems is List) {
      for (final rawItem in rawItems) {
        if (rawItem is! Map) continue;
        final item = Map<String, dynamic>.from(rawItem);
        final kind = item['kind']?.toString() ?? '';
        final recordRaw = item['record'];
        if (recordRaw is! Map) continue;
        final record = Map<String, dynamic>.from(recordRaw);
        if (kind == 'debt') {
          debts.add(_debtRecordFromRaw(record));
        } else if (kind == 'payment') {
          Map<String, dynamic>? related;
          final relatedRaw = item['related_debt'];
          if (relatedRaw is Map) related = Map<String, dynamic>.from(relatedRaw);
          payments.add(_paymentRecordFromRaw(record, relatedDebt: related));
        } else if (kind == 'system') {
          financialEvents.add(_financialEventRecord(record));
        }
      }
    }
    final nextRaw = data['next_cursor'];
    return {
      'debts': debts,
      'payments': payments,
      'financialEvents': financialEvents,
      'hasMore': data['has_more'] == true,
      'nextCursor': nextRaw is Map ? Map<String, dynamic>.from(nextRaw) : null,
      'loadedCount': rawItems is List ? rawItems.length : 0,
    };
  }

  static Future<Map<String, dynamic>> getCustomerPeriodStatement({
    required String customerId,
    required DateTime fromDate,
    required DateTime toDate,
  }) async {
    await ensureInitialized();
    String isoDate(DateTime value) =>
        '${value.year.toString().padLeft(4, '0')}-'
        '${value.month.toString().padLeft(2, '0')}-'
        '${value.day.toString().padLeft(2, '0')}';

    final raw = await client.rpc(
      'get_customer_period_statement_for_user',
      params: {
        'p_customer_id': customerId,
        'p_from_date': isoDate(fromDate),
        'p_to_date': isoDate(toDate),
      },
    );
    if (raw is! Map) {
      throw const FormatException('invalid customer period statement');
    }
    return Map<String, dynamic>.from(raw);
  }

  static Future<List<RecordModel>> getAllCustomerDebtsLive(
    String customerId,
  ) async {
    await ensureInitialized();
    final envelope = await DaftarLiveReadService.invokeMap(
      'customer_all_debts',
      {'customer_id': customerId},
    );
    final rawItems = envelope.data['items'];
    if (rawItems is! List) throw const FormatException('invalid customer debts');
    return rawItems
        .whereType<Map>()
        .map((row) => _debtRecordFromExpandedRaw(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  // ==================== Stats ====================

  static RecordModel _dashboardDebtRecord(Map<String, dynamic> row) {
    final customer = row.remove('customer');
    final createdBy = row.remove('created_by');
    final json = _debtRecordFromRaw(row).toJson();
    json['expand'] = <String, dynamic>{
      if (customer is Map)
        'customer': profileRecord(Map<String, dynamic>.from(customer)).toJson(),
      if (createdBy is Map)
        'created_by': profileRecord(Map<String, dynamic>.from(createdBy)).toJson(),
    };
    return RecordModel.fromJson(json);
  }

  static Future<Map<String, dynamic>> getDashboardStats({String? adminId}) async {
    await ensureInitialized();

    Future<Map<String, dynamic>> loadDirect() async {
      final raw = await client.rpc('get_admin_dashboard_snapshot');
      if (raw is! Map) {
        throw const FormatException('invalid dashboard snapshot');
      }
      return Map<String, dynamic>.from(raw);
    }

    Map<String, dynamic> data;
    try {
      data = await loadDirect();
    } catch (_) {
      try {
        await client.auth.refreshSession();
        data = await loadDirect();
      } catch (_) {
        final envelope = await DaftarLiveReadService.invokeMap('admin_dashboard');
        data = envelope.data;
      }
    }
    final recentRows = <Map<String, dynamic>>[];
    if (data['recent_activity'] is List) {
      for (final item in data['recent_activity'] as List) {
        if (item is Map) {
          recentRows.add(Map<String, dynamic>.from(item));
        }
      }
    }
    final recent = filterAndSortRecentDashboardActivity(recentRows)
        .map(_dashboardDebtRecord)
        .toList(growable: false);

    double number(dynamic value) =>
        value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
    int integer(dynamic value) =>
        value is num ? value.toInt() : int.tryParse('$value') ?? 0;

    return {
      'totalCustomers': integer(data['total_customers']),
      'totalDebt': number(data['total_debt']),
      'totalRemaining': number(data['total_remaining']),
      'totalPayments': number(data['total_payments']),
      'unappliedGeneralPaymentsIqd': data.containsKey('unapplied_general_payments_iqd')
          ? nonnegativeDashboardCredit(data['unapplied_general_payments_iqd'])
          : null,
      'totalDebtUsd': number(data['total_debt_usd']),
      'totalRemainingUsd': number(data['total_remaining_usd']),
      'totalPaymentsUsd': number(data['total_payments_usd']),
      'pendingDebts': integer(data['pending_debts']),
      'pendingRequests': integer(data['pending_requests']),
      'recentActivity': recent,
    };
  }

  /// An absent or invalid optional server field is unknown, not zero.
  static double? nonnegativeDashboardCredit(dynamic raw) {
    final value = raw is num ? raw.toDouble() : double.tryParse('$raw');
    return value != null && value.isFinite && value >= 0 ? value : null;
  }

  static Future<Map<String, dynamic>> getMarketExchangeRates() async {
    await ensureInitialized();

    Object? liveError;
    try {
      final response = await client.functions.invoke(
        'market-exchange-rate',
        body: const <String, dynamic>{},
      );
      final data = response.data;
      if (data is Map && data['rates'] is List) {
        return Map<String, dynamic>.from(data);
      }
      liveError = _functionError(data);
    } catch (error) {
      liveError = error;
    }

    try {
      final rows = await client
          .from('market_exchange_rates')
          .select(
            'source,city,variant,rate_iqd_per_100_usd,source_url,source_published_at,retrieved_at,updated_at',
          )
          .eq('source', 'iraqborsa_public_mirror')
          .order('city')
          .order('variant');

      if (rows.isNotEmpty) {
        return <String, dynamic>{
          'source': 'بورصة العراق',
          'source_transport': 'telegram_public_mirror',
          'source_url': 'https://t.me/s/iraqborsa',
          'stale': true,
          'cached': true,
          'rates': rows,
        };
      }
    } catch (_) {
      // Preserve the live function failure below when both paths fail.
    }

    throw Exception(
      AppHelpers.backendErrorMessage(
        liveError,
        fallback: 'نەتوانرا نرخی بازاڕ وەربگیرێت.',
      ),
    );
  }

  // ==================== Notifications ====================

  static Future<void> createNotification({
    required String customerId,
    required String message,
    required String senderId,
    String type = 'general',
  }) async {
    await pb.collection('notifications').create(
      body: {
        'customer': customerId,
        'message': message,
        'sender': senderId,
        'is_read': false,
        'type': type,
      },
    );

    try {
      await ensureInitialized();
      await client.functions.invoke(
        'send-telegram',
        body: {'customer_id': customerId, 'message': message},
      );
    } catch (e) {
      debugPrint('Telegram notification error: $e');
    }
  }

  static Future<bool> sendTelegramMessage(
    String botToken,
    String chatId,
    String text,
  ) async {
    final url = 'https://api.telegram.org/bot$botToken/sendMessage';
    try {
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'chat_id': chatId, 'text': text}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<List<RecordModel>> getNotifications(String customerId) async {
    final result = await pb.collection('notifications').getList(
      filter: 'customer = "${_sanitize(customerId)}"',
      sort: '-created',
      perPage: 50,
      expand: 'sender',
    );
    return result.items;
  }

  static Future<int> getUnreadNotificationCount(String customerId) async {
    final result = await pb.collection('notifications').getList(
      filter: 'customer = "${_sanitize(customerId)}" && is_read = false',
      perPage: 1,
    );
    return result.totalItems;
  }

  static Future<void> markNotificationRead(String id) async {
    await pb.collection('notifications').update(id, body: {'is_read': true});
  }

  static Future<void> deleteNotification(String id) async {
    await pb.collection('notifications').delete(id);
  }

  static Future<int> checkNewNotifications(String customerId) {
    return getUnreadNotificationCount(customerId);
  }

  static Future<void> checkAndNotifyOverdueDebts() async {
    try {
      await ensureInitialized();
      final senderId = client.auth.currentUser?.id;
      if (senderId == null || senderId.isEmpty) return;
      final now = DateTime.now();
      final today =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      const pageSize = 500;
      var offset = 0;
      while (true) {
        final raw = await client
            .from('debts')
            .select('id, customer_id, remaining, due_date')
            .lt('due_date', today)
            .neq('status', 'paid')
            .gt('remaining', 0)
            .isFilter('deleted_at', null)
            .order('due_date')
            .order('id')
            .range(offset, offset + pageSize - 1);
        for (final item in raw) {
          final debt = Map<String, dynamic>.from(item);
          final customerId = debt['customer_id']?.toString() ?? '';
          final debtId = debt['id']?.toString() ?? '';
          if (customerId.isEmpty || debtId.isEmpty) continue;
          final existing = await client
              .from('notifications')
              .select('id')
              .eq('customer_id', customerId)
              .eq('type', 'debt_overdue')
              .ilike('message', '%[#$debtId]%')
              .gte('created_at', DateTime(now.year, now.month, now.day)
                  .toUtc().toIso8601String())
              .limit(1);
          if (existing.isNotEmpty) continue;

          final remaining = _financeDouble(debt['remaining']);
          final dueDate = debt['due_date']?.toString() ?? '';
          final formattedAmount =
              '${remaining.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')} د.ع';
          await createNotification(
            customerId: customerId,
            message:
                '⚠️ قەرزی $formattedAmount دواکەوتووە!\nبەرواری دانەوە: ${dueDate.replaceAll('-', '/')} بووە.\nتکایە هەرچی زووتر بیگەڕێنەوە.\n[#$debtId]',
            senderId: senderId,
            type: 'debt_overdue',
          );
        }
        if (raw.length < pageSize) break;
        offset += pageSize;
      }
    } catch (_) {}
  }
}