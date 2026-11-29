import 'package:flutter_test/flutter_test.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:zhirox/providers/auth_provider.dart';

RecordModel profile(String role, {bool owner = false}) =>
    RecordModel.fromJson({
      'id': 'test-profile',
      'collectionId': '',
      'collectionName': 'users',
      'role': role,
      'is_system_owner': owner,
    });

void main() {
  test('Owner app accepts the system owner flag, not the admin role alone', () {
    expect(AuthProvider.isOwnerAccount(profile('admin', owner: true)), isTrue);
    expect(AuthProvider.isOwnerAccount(profile('admin')), isFalse);
    expect(AuthProvider.isOwnerAccount(profile('employee')), isFalse);
    expect(AuthProvider.isOwnerAccount(profile('customer')), isFalse);
    expect(AuthProvider.isOwnerAccount(null), isFalse);
  });
}
