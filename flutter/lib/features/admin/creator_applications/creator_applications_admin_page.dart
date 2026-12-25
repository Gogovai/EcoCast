import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../admin_page_frame.dart';
import '../../../core/widgets/skeleton.dart';
import '../admin_provider.dart' show adminCreatorApplicationsProvider;
import '../../../core/config/supabase_config.dart';
import '../../../repositories/authentication_repository.dart';
import '../../../repositories/creator_application_repository.dart';

/// Creator Applications admin page
class CreatorApplicationsAdminPage extends ConsumerStatefulWidget {
  const CreatorApplicationsAdminPage({super.key, this.embedded = false});
  final bool embedded;

  @override
  ConsumerState<CreatorApplicationsAdminPage> createState() =>
      _CreatorApplicationsAdminPageState();
}

class _CreatorApplicationsAdminPageState
    extends ConsumerState<CreatorApplicationsAdminPage> {
  ApplicationStatus? _statusFilter;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final applicationsFuture = ref.watch(
      adminCreatorApplicationsProvider.future,
    );

    return AdminPageFrame(
      embedded: widget.embedded,
      title: 'Creator Applications',
      child: Column(
        children: [
          // Filter row
          Container(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: AppSpacing.s,
                children: [
                  _StatusFilterChip(
                    label: 'All',
                    selected: _statusFilter == null,
                    onTap: () => setState(() => _statusFilter = null),
                  ),

                  for (final status in ApplicationStatus.values)
                    _StatusFilterChip(
                      label: _formatAppStatus(status),
                      selected: _statusFilter == status,
                      onTap: () => setState(() => _statusFilter = status),
                    ),
                ],
              ),
            ),
          ),

          // Applications list
          Expanded(
            child: FutureBuilder<List<CreatorApplication>>(
              future: applicationsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return _buildSkeleton(isDark);
                }
                if (snapshot.hasError) {
                  return _buildError(isDark, ref);
                }

                final applications = (snapshot.data ?? [])
                    .where(
                      (app) =>
                          _statusFilter == null || app.status == _statusFilter,
                    )
                    .toList();
                if (applications.isEmpty) {
                  return _buildEmpty(isDark, 'No creator applications');
                }

                return ListView(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  children: [
                    Text(
                      '${applications.length} application(s)',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.titleS,
                        fontWeight: FontWeight.w800,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.lightTextPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.m),
                    for (final app in applications)
                      _ApplicationCard(app: app, isDark: isDark),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSkeleton(bool isDark) => ListView(
    padding: const EdgeInsets.all(AppSpacing.xl),
    physics: const AlwaysScrollableScrollPhysics(),
    children: [
      const SizedBox(height: 80), // Filter row space
      for (var i = 0; i < 3; i++)
        const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.m),
          child: SkeletonBlock(height: 220, radius: AppRadius.group),
        ),
    ],
  );

  Widget _buildError(bool isDark, WidgetRef ref) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(AppSpacing.xl),
    children: [
      const SizedBox(height: AppSpacing.xl),
      Icon(Icons.cloud_off_rounded, size: 40, color: AppColors.ecoLight),
      const SizedBox(height: AppSpacing.m),
      Center(
        child: Text(
          'Could not load applications',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            color: isDark
                ? AppColors.darkTextSecondary
                : AppColors.lightTextSecondary,
          ),
        ),
      ),
    ],
  );

  Widget _buildEmpty(bool isDark, String message) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(AppSpacing.xl),
    children: [
      const SizedBox(height: AppSpacing.xl),
      Icon(Icons.person_add_rounded, size: 40, color: AppColors.ecoLight),
      const SizedBox(height: AppSpacing.m),
      Center(
        child: Text(
          message,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            color: isDark
                ? AppColors.darkTextSecondary
                : AppColors.lightTextSecondary,
          ),
        ),
      ),
    ],
  );

  String _formatAppStatus(ApplicationStatus status) {
    return switch (status) {
      ApplicationStatus.draft => 'Draft',
      ApplicationStatus.submitted => 'Submitted',
      ApplicationStatus.underReview => 'Review',
      ApplicationStatus.approved => 'Approved',
      ApplicationStatus.rejected => 'Rejected',
      ApplicationStatus.requiresChanges => 'Changes',
    };
  }
}

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FilterChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.labelMedium,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
        ),
        textAlign: TextAlign.center,
      ),
      selected: selected,
      onSelected: (_) => onTap(),
      backgroundColor: isDark
          ? Colors.white.withValues(alpha: 0.05)
          : AppColors.lightSurface,
      selectedColor: AppColors.eco.withValues(alpha: 0.15),
      checkmarkColor: AppColors.ecoLight,
      labelStyle: TextStyle(
        color: selected
            ? AppColors.ecoLight
            : (isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary),
      ),
      side: BorderSide(
        color: selected
            ? AppColors.ecoLight
            : (isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.black.withValues(alpha: 0.05)),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.badge),
      ),
    );
  }
}

class _ApplicationCard extends ConsumerWidget {
  const _ApplicationCard({required this.app, required this.isDark});
  final CreatorApplication app;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.m),
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.group),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.eco.withValues(alpha: 0.15),
                child: Text(
                  app.displayName.isNotEmpty
                      ? app.displayName[0].toUpperCase()
                      : '?',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ecoLight,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.mPlus),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          app.displayName,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w800,
                            color: text,
                          ),
                        ),
                        _AppStatusChip(status: app.status),
                        _VerificationStatusChip(status: app.verificationStatus),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '@${app.legalName.toLowerCase().replaceAll(' ', '')}',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.category_rounded, size: 14, color: muted),
              const SizedBox(width: AppSpacing.xxs),
              Text(
                app.category,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
              ),
              const SizedBox(width: AppSpacing.m),
              Icon(
                Icons.verified_rounded,
                size: 14,
                color: app.creatorAgreementAccepted ? AppColors.success : muted,
              ),
              const SizedBox(width: AppSpacing.xxs),
              Text(
                'Agreements: ${_acceptedCount(app)}/3',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  color:
                      app.creatorAgreementAccepted &&
                          app.tosAccepted &&
                          app.privacyPolicyAccepted
                      ? AppColors.success
                      : muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          _ApplicationActions(app: app),
        ],
      ),
    );
  }

  int _acceptedCount(CreatorApplication app) {
    return (app.creatorAgreementAccepted ? 1 : 0) +
        (app.tosAccepted ? 1 : 0) +
        (app.privacyPolicyAccepted ? 1 : 0);
  }
}

class _AppStatusChip extends StatelessWidget {
  const _AppStatusChip({required this.status});
  final ApplicationStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      ApplicationStatus.draft => (AppColors.textTertiary, 'Draft'),
      ApplicationStatus.submitted => (AppColors.info, 'Submitted'),
      ApplicationStatus.underReview => (AppColors.warning, 'Under Review'),
      ApplicationStatus.approved => (AppColors.success, 'Approved'),
      ApplicationStatus.rejected => (AppColors.coral, 'Rejected'),
      ApplicationStatus.requiresChanges => (
        AppColors.warning,
        'Changes Required',
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.badge),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.micro,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _VerificationStatusChip extends StatelessWidget {
  const _VerificationStatusChip({required this.status});
  final VerificationStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      VerificationStatus.pending => (AppColors.textTertiary, 'Pending'),
      VerificationStatus.submitted => (AppColors.info, 'Submitted'),
      VerificationStatus.approved => (AppColors.success, 'Documents approved'),
      VerificationStatus.rejected => (AppColors.coral, 'Rejected'),
      VerificationStatus.expired => (AppColors.warning, 'Expired'),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.badge),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            status == VerificationStatus.approved
                ? Icons.verified_rounded
                : Icons.badge_rounded,
            size: 10,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _ApplicationActions extends ConsumerWidget {
  const _ApplicationActions({required this.app});
  final CreatorApplication app;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canApprove =
        app.status == ApplicationStatus.submitted ||
        app.status == ApplicationStatus.underReview;
    final canReject =
        app.status == ApplicationStatus.submitted ||
        app.status == ApplicationStatus.underReview;
    final canRequireChanges =
        app.status == ApplicationStatus.submitted ||
        app.status == ApplicationStatus.underReview;

    return AdminActionGroup(
      children: [
        if (canApprove)
          FilledButton.icon(
            onPressed: () => _approve(ref, app),
            icon: const Icon(Icons.check_rounded, size: 16),
            label: const Text('Approve'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.success),
          ),
        if (canReject)
          OutlinedButton.icon(
            onPressed: () => _reject(ref, app),
            icon: const Icon(Icons.close_rounded, size: 16),
            label: const Text('Reject'),
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.coral),
          ),
        if (canRequireChanges)
          OutlinedButton.icon(
            onPressed: () => _requireChanges(ref, app),
            icon: const Icon(Icons.edit_rounded, size: 16),
            label: const Text('Require Changes'),
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.warning),
          ),
        if (app.verificationStatus == VerificationStatus.submitted) ...[
          FilledButton.icon(
            onPressed: () => _verifyApprove(ref, app),
            icon: const Icon(Icons.verified_rounded, size: 16),
            label: const Text('Verify'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.info),
          ),
          OutlinedButton.icon(
            onPressed: () => _verifyReject(ref, app),
            icon: const Icon(Icons.badge_outlined, size: 16),
            label: const Text('Reject Verification'),
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.coral),
          ),
        ],
        OutlinedButton.icon(
          onPressed: () => _viewDetails(context, app),
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: const Text('Details'),
        ),
      ],
    );
  }

  Future<void> _approve(WidgetRef ref, CreatorApplication app) async {
    try {
      await ref
          .read(creatorApplicationRepositoryProvider)
          .reviewApplication(
            applicationId: app.applicationId,
            status: ApplicationStatus.approved,
            reviewedBy: ref.read(currentUserProvider)?.id,
          );
      ref.invalidate(adminCreatorApplicationsProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(ref.context)
            .showSnackBar(SnackBar(content: Text('Something went wrong. Please try again.')));
      }
    }
  }

  Future<void> _reject(WidgetRef ref, CreatorApplication app) async {
    final reason = await _showReasonDialog(ref.context);
    if (reason == null || reason.isEmpty) return;

    try {
      await ref
          .read(creatorApplicationRepositoryProvider)
          .reviewApplication(
            applicationId: app.applicationId,
            status: ApplicationStatus.rejected,
            rejectionReason: reason,
          );
      ref.invalidate(adminCreatorApplicationsProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(ref.context)
            .showSnackBar(SnackBar(content: Text('Something went wrong. Please try again.')));
      }
    }
  }

  Future<void> _requireChanges(WidgetRef ref, CreatorApplication app) async {
    final reason = await _showReasonDialog(ref.context);
    if (reason == null || reason.isEmpty) return;

    try {
      await ref
          .read(creatorApplicationRepositoryProvider)
          .reviewApplication(
            applicationId: app.applicationId,
            status: ApplicationStatus.requiresChanges,
            rejectionReason: reason,
            reviewedBy: ref.read(currentUserProvider)?.id,
          );
      ref.invalidate(adminCreatorApplicationsProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(ref.context)
            .showSnackBar(SnackBar(content: Text('Something went wrong. Please try again.')));
      }
    }
  }

  Future<void> _verifyApprove(WidgetRef ref, CreatorApplication app) async {
    try {
      await ref
          .read(creatorApplicationRepositoryProvider)
          .updateVerificationStatus(
            applicationId: app.applicationId,
            status: VerificationStatus.approved,
            reviewedBy: ref.read(currentUserProvider)?.id,
          );
      ref.invalidate(adminCreatorApplicationsProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(ref.context)
            .showSnackBar(SnackBar(content: Text('Something went wrong. Please try again.')));
      }
    }
  }

  Future<void> _verifyReject(WidgetRef ref, CreatorApplication app) async {
    final reason = await _showReasonDialog(ref.context);
    if (reason == null || reason.isEmpty) return;

    try {
      await ref
          .read(creatorApplicationRepositoryProvider)
          .updateVerificationStatus(
            applicationId: app.applicationId,
            status: VerificationStatus.rejected,
            notes: reason,
            reviewedBy: ref.read(currentUserProvider)?.id,
          );
      ref.invalidate(adminCreatorApplicationsProvider);
    } catch (e) {
      if (ref.context.mounted) {
        ScaffoldMessenger.of(ref.context)
            .showSnackBar(SnackBar(content: Text('Something went wrong. Please try again.')));
      }
    }
  }

  Future<void> _viewDetails(
    BuildContext context,
    CreatorApplication app,
  ) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _ApplicationDetailSheet(
        app: app,
        onOpenVerificationDocument: app.verificationDocumentUrl == null
            ? null
            : () async {
                final client = SupabaseConfig.tryResolveClient();
                if (client == null) return;
                try {
                  final signedUrl = await client.storage
                      .from('verification')
                      .createSignedUrl(app.verificationDocumentUrl!, 300);
                  await launchUrl(
                    Uri.parse(signedUrl),
                    mode: LaunchMode.externalApplication,
                  );
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Something went wrong. Please try again.',
                        ),
                      ),
                    );
                  }
                }
              },
      ),
    );
  }

  Future<String?> _showReasonDialog(BuildContext context) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reason'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Enter reason...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Submit'),
          ),
        ],
      ),
    );
  }
}

class _ApplicationDetailSheet extends StatelessWidget {
  const _ApplicationDetailSheet({
    required this.app,
    this.onOpenVerificationDocument,
  });
  final CreatorApplication app;
  final VoidCallback? onOpenVerificationDocument;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.surface : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.xl,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.25)
                      : Colors.black.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            Text(
              'Application Details',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            AdminDetailRow('Application ID', app.applicationId),
            AdminDetailRow('User ID', app.userId),
            AdminDetailRow('Legal Name', app.legalName),
            AdminDetailRow('Display Name', app.displayName),
            AdminDetailRow('Category', app.category),
            AdminDetailRow('Bio', app.bio ?? '—'),
            AdminDetailRow('Website', app.websiteUrl ?? '—'),
            AdminDetailRow('Status', app.displayStatus),
            AdminDetailRow('Verification', app.verificationStatus.name),
            if (app.verificationDocumentUrl != null) ...[
              AdminDetailRow('Verification Doc', 'Private uploaded file'),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onOpenVerificationDocument,
                  icon: const Icon(Icons.lock_open_rounded, size: 16),
                  label: const Text('Open verification document'),
                ),
              ),
            ],
            AdminDetailRow(
              'Creator Agreement',
              app.creatorAgreementAccepted
                  ? 'Accepted v${app.creatorAgreementVersion}'
                  : 'Not Accepted',
            ),
            AdminDetailRow(
              'Terms of Service',
              app.tosAccepted ? 'Accepted v${app.tosVersion}' : 'Not Accepted',
            ),
            AdminDetailRow(
              'Privacy Policy',
              app.privacyPolicyAccepted
                  ? 'Accepted v${app.privacyPolicyVersion}'
                  : 'Not Accepted',
            ),
            if (app.rejectionReason != null)
              AdminDetailRow('Rejection Reason', app.rejectionReason!),
            AdminDetailRow('Created', app.createdAt.toString()),
            AdminDetailRow('Updated', app.updatedAt.toString()),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
