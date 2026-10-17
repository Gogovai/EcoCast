import 'package:ecocast/core/router/app_router.dart';
import 'package:ecocast/core/router/app_routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('admin routes declare their minimum required permission tier', () {
    expect(requiredAdminTierForLocation(AppRoutes.admin), 'moderator');
    expect(
      requiredAdminTierForLocation(AppRoutes.adminModeration),
      'moderator',
    );
    expect(requiredAdminTierForLocation(AppRoutes.adminDashboard), 'admin');
    expect(requiredAdminTierForLocation(AppRoutes.adminUsers), 'admin');
    expect(requiredAdminTierForLocation(AppRoutes.adminFinancials), 'admin');
    expect(
      requiredAdminTierForLocation(AppRoutes.adminBroadcast),
      'super_admin',
    );
    expect(requiredAdminTierForLocation(AppRoutes.home), isNull);
  });
}
