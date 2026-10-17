import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/detail_scaffold.dart';
import '../../repositories/authentication_repository.dart';
import '../../repositories/creator_application_repository.dart';
import 'admin_provider.dart';

/// Review queue for submitted creator applications.
/// Backend RLS/RPC authorization remains the final security boundary.
class AdminCreatorApplicationsPage extends ConsumerStatefulWidget {
  const AdminCreatorApplicationsPage({super.key});

  @override
  ConsumerState<AdminCreatorApplicationsPage> createState() =>
      _AdminCreatorApplicationsPageState();
}

class _AdminCreatorApplicationsPageState
    extends ConsumerState<AdminCreatorApplicationsPage> {
  bool _busy = false;

  Future<void> _review(
    CreatorApplication application,
    ApplicationStatus status,
  ) async {
    final user = ref.read(currentUserProvider);
    if (user == null || _busy) return;

    String? reason;
    if (status == ApplicationStatus.rejected ||
        status == ApplicationStatus.requiresChanges) {
      final controller = TextEditingController();
      final result = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            status == ApplicationStatus.rejected
                ? 'Reject application'
                : 'Request changes',
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Reason for the applicant',
              hintText: 'Explain what needs attention',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (result == null) return;
      reason = result;
      if (reason.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please provide a reason.')),
          );
        }
        return;
      }
    }

    setState(() => _busy = true);
    try {
      await ref.read(creatorApplicationRepositoryProvider).reviewApplication(
            applicationId: application.applicationId,
            status: status,
            rejectionReason: reason,
            reviewedBy: user.id,
          );
      ref.invalidate(adminCreatorApplicationsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Application ' + status.name.replaceAll('_', ' ') + '.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not review application: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tierAsync = ref.watch(adminTierProvider);

    return DetailScaffold(
      title: 'Creator Applications',
      child: tierAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _MessageState(
          title: 'Could not verify administrator access',
          message: '$error',
        ),
        data: (tier) {
          if (tier != 'admin' && tier != 'super_admin') {
            return const _MessageState(
              title: 'Administrator access required',
              message: 'Only administrators can review creator applications.',
            );
          }
          final applications = ref.watch(adminCreatorApplicationsProvider);
          return applications.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => _MessageState(
              title: 'Could not load creator applications',
              message: '$error',
              onRetry: () => ref.invalidate(adminCreatorApplicationsProvider),
            ),
            data: (items) {
              final pending = items
                  .where((item) =>
                      item.status == ApplicationStatus.submitted ||
                      item.status == ApplicationStatus.underReview ||
                      item.status == ApplicationStatus.requiresChanges)
                  .toList();
              if (pending.isEmpty) {
                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(adminCreatorApplicationsProvider);
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    children: const [
                      SizedBox(height: 80),
                      Icon(Icons.inbox_outlined, size: 48),
                      SizedBox(height: AppSpacing.m),
                      Center(
                        child: Text('No creator applications awaiting review.'),
                      ),
                    ],
                  ),
                );
              }
              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(adminCreatorApplicationsProvider);
                },
                child: ListView.separated(
                  padding: const EdgeInsets.all(AppSpacing.l),
                  itemCount: pending.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.m),
                  itemBuilder: (context, index) {
                    final app = pending[index];
                    final canAct = !_busy;
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.l),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  backgroundColor:
                                      AppColors.eco.withValues(alpha: .12),
                                  child: const Icon(
                                    Icons.mic,
                                    color: AppColors.eco,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.m),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        app.displayName,
                                        style: const TextStyle(
                                          fontFamily: AppTypography.fontFamily,
                                          fontSize: AppTypography.titleS,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(app.legalName),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${app.category} • ${app.displayStatus}',
                                        style: TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: AppTypography.bodyS,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if ((app.bio ?? '').trim().isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.m),
                              Text(app.bio!),
                            ],
                            if (app.websiteUrl != null &&
                                app.websiteUrl!.trim().isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.s),
                              SelectableText(app.websiteUrl!),
                            ],
                            const SizedBox(height: AppSpacing.m),
                            Wrap(
                              spacing: AppSpacing.s,
                              runSpacing: AppSpacing.s,
                              children: [
                                OutlinedButton(
                                  onPressed: canAct
                                      ? () => _review(
                                            app,
                                            ApplicationStatus.requiresChanges,
                                          )
                                      : null,
                                  child: const Text('Request changes'),
                                ),
                                OutlinedButton(
                                  onPressed: canAct
                                      ? () => _review(
                                            app,
                                            ApplicationStatus.rejected,
                                          )
                                      : null,
                                  child: const Text('Reject'),
                                ),
                                FilledButton.icon(
                                  onPressed: canAct
                                      ? () => _review(
                                            app,
                                            ApplicationStatus.approved,
                                          )
                                      : null,
                                  icon: const Icon(Icons.check),
                                  label: const Text('Approve creator'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.title,
    required this.message,
    this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.titleS,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.s),
              Text(message, textAlign: TextAlign.center),
              if (onRetry != null) ...[
                const SizedBox(height: AppSpacing.m),
                FilledButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ],
          ),
        ),
      );
}
