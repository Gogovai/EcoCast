import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import 'admin_page_frame.dart';
import 'admin_provider.dart';

/// Administration hub — role-gated, section cards into each console.
class AdminHubPage extends StatelessWidget {
  const AdminHubPage({super.key, required this.tier});
  final AdminTier tier;

  @override
  Widget build(BuildContext context) => AdminPageFrame(
    title: 'Admin Panel',
    child: _HubBody(
      isDark: Theme.of(context).brightness == Brightness.dark,
      tier: tier,
    ),
  );
}

class _HubBody extends StatelessWidget {
  const _HubBody({required this.isDark, required this.tier});
  final bool isDark;
  final AdminTier tier;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.textPrimary;
    final muted = AppColors.textSecondary;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        Text(
          'Platform Administration',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.titleM,
            fontWeight: FontWeight.w800,
            color: text,
          ),
        ),
        const SizedBox(height: AppSpacing.s),
        Text(
          'Operate EcoCast: users, moderation, money and content.',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            color: muted,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        LayoutBuilder(
          builder: (context, constraints) {
            final sections = <Widget>[
              if (tier.allows(AdminTier.moderator))
                _AdminSectionCard(
                  icon: Icons.shield_rounded,
                  color: AppColors.coral,
                  title: 'Moderation',
                  subtitle: 'Reports queue and content removal',
                  onTap: () => context.push(AppRoutes.adminModeration),
                  isDark: isDark,
                ),
              if (tier.allows(AdminTier.admin))
                _AdminSectionCard(
                  icon: Icons.dashboard_rounded,
                  color: AppColors.eco,
                  title: 'Dashboard',
                  subtitle: 'KPIs, growth and platform health',
                  onTap: () => context.push(AppRoutes.adminDashboard),
                  isDark: isDark,
                ),
              if (tier.allows(AdminTier.admin))
                _AdminSectionCard(
                  icon: Icons.people_alt_rounded,
                  color: AppColors.indigo,
                  title: 'Users',
                  subtitle: 'Search, roles, suspensions and verification',
                  onTap: () => context.push(AppRoutes.adminUsers),
                  isDark: isDark,
                ),
              if (tier.allows(AdminTier.moderator))
                _AdminSectionCard(
                  icon: Icons.assignment_turned_in_rounded,
                  color: AppColors.coral,
                  title: 'Creator Applications',
                  subtitle: 'Review and approve creator applications',
                  onTap: () => context.push(AppRoutes.adminCreatorApplications),
                  isDark: isDark,
                ),
              if (tier.allows(AdminTier.admin))
                _AdminSectionCard(
                  icon: Icons.account_balance_wallet_rounded,
                  color: AppColors.amber,
                  title: 'Financials',
                  subtitle: 'Revenue, coin sales and withdrawals',
                  onTap: () => context.push(AppRoutes.adminFinancials),
                  isDark: isDark,
                ),
              if (tier.allows(AdminTier.superAdmin))
                _AdminSectionCard(
                  icon: Icons.campaign_rounded,
                  color: AppColors.violet,
                  title: 'Broadcast',
                  subtitle: 'Announcements and banners',
                  onTap: () => context.push(AppRoutes.adminBroadcast),
                  isDark: isDark,
                ),
            ];
            final width = constraints.maxWidth >= 640
                ? (constraints.maxWidth - AppSpacing.m) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: AppSpacing.m,
              children: [
                for (final section in sections)
                  SizedBox(width: width, child: section),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _AdminSectionCard extends StatelessWidget {
  const _AdminSectionCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.isDark,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.m),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.group),
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.mPlus),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : AppColors.lightSurface,
              borderRadius: BorderRadius.circular(AppRadius.group),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.05),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: isDark ? 0.2 : 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.l),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(width: AppSpacing.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.bodyL,
                          fontWeight: FontWeight.w800,
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.lightTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.meta,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
