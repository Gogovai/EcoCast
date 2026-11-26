import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/detail_scaffold.dart';
import '../../repositories/authentication_repository.dart';
import 'admin_provider.dart';

/// Resolves the server-assigned tier before building any administration page.
class AdminAccessGate extends ConsumerWidget {
  const AdminAccessGate({
    super.key,
    required this.title,
    required this.minimum,
    required this.builder,
  });

  final String title;
  final AdminTier minimum;
  final Widget Function(AdminTier) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountId = ref.watch(currentUserProvider.select((user) => user?.id));
    final permission = ref.watch(adminTierProvider);
    final tier = AdminTier.fromDatabase(permission.value);

    if (accountId == null) {
      return DetailScaffold(
        title: title,
        child: const Center(child: Text('Sign in to access administration.')),
      );
    }
    if (permission.isLoading) {
      return DetailScaffold(
        title: title,
        child: const Center(
          child: CircularProgressIndicator(
            semanticsLabel: 'Checking admin permissions',
          ),
        ),
      );
    }
    if (permission.hasError) {
      return DetailScaffold(
        title: title,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Could not verify admin access.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => ref.invalidate(adminTierProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (tier == null || !tier.allows(minimum)) {
      return DetailScaffold(
        title: title,
        child: const Center(
          child: Text('You do not have access to this admin page.'),
        ),
      );
    }
    return KeyedSubtree(key: ValueKey(accountId), child: builder(tier));
  }
}
