import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// ═══════════════════════════════════════════════════════════════════
// Temporary mock data for the Creator Center (creator upgrade screen).
//
// There is no React equivalent — this screen is a new, improved take on the
// "become a creator" onboarding (React only has a bare SetupScreen). All
// values are mock; no APIs are connected yet.
// ═══════════════════════════════════════════════════════════════════

/// One benefit tile in the "Why become a creator" grid.
class CreatorBenefit {
  const CreatorBenefit({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
}

/// Why-become-a-creator grid (2×2 on the phone shell).
const List<CreatorBenefit> mockCreatorBenefits = [
  CreatorBenefit(
    icon: Icons.attach_money_rounded,
    color: AppColors.eco,
    title: 'Earn on every listen',
    subtitle: 'Gifts, tips & paid follows',
  ),
  CreatorBenefit(
    icon: Icons.sensors_rounded,
    color: AppColors.coral,
    title: 'Go live anytime',
    subtitle: 'Host rooms with thousands',
  ),
  CreatorBenefit(
    icon: Icons.insights_rounded,
    color: AppColors.indigo,
    title: 'Deep analytics',
    subtitle: 'Know what your audience loves',
  ),
  CreatorBenefit(
    icon: Icons.groups_rounded,
    color: AppColors.amber,
    title: 'Grow a community',
    subtitle: 'Followers turn into fans',
  ),
];

/// Checklist shown under "Requirements".
const List<String> mockCreatorRequirements = [
  'A verified email address',
  'Public profile & profile photo',
  '18+ and a valid payout account',
  'At least one published episode or live stream',
];

/// Selectable creator categories (subset of the app category set).
const List<String> mockCreatorCategories = [
  'Technology',
  'Business',
  'Health',
  'Comedy',
  'Science',
  'Finance',
  'Music',
  'Education',
];

/// Verification steps shown under "Verification".
const List<String> mockVerificationSteps = [
  'Government-issued ID',
  'Selfie match check',
  'Review within 48 hours',
  'Verified badge on your profile',
];

/// Creator Economy headline stats.
class EconomyStat {
  const EconomyStat({required this.value, required this.label});

  final String value;
  final String label;
}

/// Creator Economy overview (React dashboard-style stat strip).
const List<EconomyStat> mockEconomyStats = [
  EconomyStat(value: '\$2.4M', label: 'Paid to creators'),
  EconomyStat(value: '48h', label: 'Payout speed'),
  EconomyStat(value: '0%', label: 'Platform fee on tips'),
];

/// Mock earnings breakdown shown in the earnings overview card.
class EarningsRow {
  const EarningsRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.percent,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  /// 0..1 share of the total, drives the progress bar.
  final double percent;
}

/// Earnings overview — illustrative example month.
const List<EarningsRow> mockEarningsRows = [
  EarningsRow(
    icon: Icons.card_giftcard_rounded,
    color: AppColors.gold,
    label: 'Gifts & tips',
    value: '\$412.00',
    percent: 0.42,
  ),
  EarningsRow(
    icon: Icons.favorite_rounded,
    color: AppColors.rose,
    label: 'Paid follows',
    value: '\$268.00',
    percent: 0.27,
  ),
  EarningsRow(
    icon: Icons.radio_rounded,
    color: AppColors.coral,
    label: 'Live rooms',
    value: '\$196.00',
    percent: 0.20,
  ),
  EarningsRow(
    icon: Icons.mic_rounded,
    color: AppColors.indigo,
    label: 'Ad revenue',
    value: '\$108.00',
    percent: 0.11,
  ),
];

/// The top-line number for the earnings overview card.
const String mockEarningsTotal = '\$984.00';
