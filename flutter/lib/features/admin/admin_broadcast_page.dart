import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import 'admin_page_frame.dart';
import 'admin_data.dart';
import 'admin_provider.dart';

/// Broadcast & CMS: create announcements, manage banners.
class AdminBroadcastPage extends ConsumerWidget {
  const AdminBroadcastPage({super.key});

  Future<void> _createAnnouncement(
    BuildContext context,
    WidgetRef ref,
    String title,
    String body,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(adminRepositoryProvider)
          .createAnnouncement(title: title, body: body);
      ref.invalidate(adminAnnouncementsProvider);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Announcement sent')));
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final announcementsAsync = ref.watch(adminAnnouncementsProvider);
    final bannersAsync = ref.watch(adminBannersProvider);

    return AdminPageFrame(
      title: 'Broadcast',
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: [
          Text(
            'New announcement',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleS,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          _AnnouncementComposer(
            isDark: isDark,
            onSend: (t, b) => _createAnnouncement(context, ref, t, b),
          ),

          const SizedBox(height: AppSpacing.xl),
          Text(
            'Recent announcements',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleS,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          if (announcementsAsync.hasError)
            _InlineError(
              isDark: isDark,
              onRetry: () => ref.invalidate(adminAnnouncementsProvider),
            )
          else if (announcementsAsync.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.m),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (announcementsAsync.value?.isEmpty ?? true)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
              child: Text(
                'No announcements yet.',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
              ),
            )
          else
            Column(
              children: [
                for (final a
                    in announcementsAsync.value ?? const <Announcement>[])
                  _AnnouncementCard(announcement: a, isDark: isDark),
              ],
            ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Banners (CMS)',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.titleS,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          if (bannersAsync.hasError)
            _InlineError(
              isDark: isDark,
              onRetry: () => ref.invalidate(adminBannersProvider),
            )
          else if (bannersAsync.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.m),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (bannersAsync.value?.isEmpty ?? true)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
              child: Text(
                'No banners configured.',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
              ),
            )
          else
            Column(
              children: [
                for (final b in bannersAsync.value ?? const <AdminBanner>[])
                  _BannerCard(
                    banner: b,
                    isDark: isDark,
                    onDelete: () async {
                      await ref
                          .read(adminRepositoryProvider)
                          .deleteBanner(b.id);
                      ref.invalidate(adminBannersProvider);
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.isDark, required this.onRetry});
  final bool isDark;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
      child: Row(
        children: [
          Icon(
            Icons.cloud_off_rounded,
            size: 18,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: AppSpacing.s),
          const Expanded(child: Text('Could not load')),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _AnnouncementComposer extends ConsumerStatefulWidget {
  const _AnnouncementComposer({required this.isDark, required this.onSend});
  final bool isDark;
  final Future<void> Function(String title, String body) onSend;

  @override
  ConsumerState<_AnnouncementComposer> createState() => _AnnouncementComposerState();
}

class _AnnouncementComposerState extends ConsumerState<_AnnouncementComposer> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _body = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final title = _title.text.trim();
    final body = _body.text.trim();
    if (title.isEmpty || body.isEmpty) return;
    setState(() => _sending = true);
    await widget.onSend(title, body);
    _title.clear();
    _body.clear();
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: widget.isDark
            ? Colors.white.withValues(alpha: 0.05)
            : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.group),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _title,
            decoration: const InputDecoration(
              labelText: 'Title',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          TextField(
            controller: _body,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Message',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.campaign_rounded, size: 18),
              label: const Text('Broadcast'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.eco),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({required this.announcement, required this.isDark});
  final Announcement announcement;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.m),
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  announcement.title,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.bodyL,
                    fontWeight: FontWeight.w800,
                    color: text,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.violet.withValues(alpha: isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.circle),
                ),
                child: Text(
                  announcement.type,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w700,
                    color: AppColors.violet,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            announcement.body,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({
    required this.banner,
    required this.isDark,
    required this.onDelete,
  });

  final AdminBanner banner;
  final bool isDark;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.m),
      padding: const EdgeInsets.all(AppSpacing.mPlus),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadius.l),
      ),
      child: Row(
        children: [
          Icon(
            banner.active ? Icons.visibility_rounded : Icons.visibility_off_rounded,
            color: banner.active ? AppColors.eco : AppColors.coral,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Text(
              banner.title,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.bodyL,
                fontWeight: FontWeight.w800,
                color: text,
              ),
            ),
          ),
          IconButton(
            onPressed: onDelete,
            tooltip: 'Delete',
            icon: Icon(Icons.delete_outline_rounded, color: AppColors.coral),
          ),
        ],
      ),
    );
  }
}
