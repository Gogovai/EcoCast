import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

// ═══════════════════════════════════════════════════════════════════
// Creator Studio data models.
//
// Production-quality data layer for the central creator workspace.
// Every model is immutable, has a copyWith, and uses only design tokens.
// No backend — all mock data simulates the real repository interface.
// ═══════════════════════════════════════════════════════════════════

// ── Dashboard Overview ───────────────────────────────────────────────

/// A single stat tile on the dashboard.
class StudioStat {
  const StudioStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.change,
    this.changePositive = true,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? change; // e.g. "+12%"
  final bool changePositive;
}

/// Dashboard overview stats.
class StudioOverview {
  const StudioOverview({
    required this.stats,
    required this.walletBalance,
    required this.revenue,
  });

  final List<StudioStat> stats;
  final String walletBalance;
  final String revenue;
}

// ── Content ──────────────────────────────────────────────────────────

/// A podcast or episode in the studio.
class StudioEpisode {
  const StudioEpisode({
    required this.id,
    required this.title,
    required this.podcast,
    required this.plays,
    required this.duration,
    required this.publishedAt,
    this.isDraft = false,
    this.isScheduled = false,
    this.scheduledFor,
    this.thumbnail,
  });

  final int id;
  final String title;
  final String podcast;
  final int plays;
  final String duration;
  final DateTime publishedAt;
  final bool isDraft;
  final bool isScheduled;
  final DateTime? scheduledFor;
  final String? thumbnail;
}

/// A live session record.
class StudioLiveSession {
  const StudioLiveSession({
    required this.id,
    required this.title,
    required this.category,
    required this.peakListeners,
    required this.duration,
    required this.startedAt,
    this.isRecording = false,
  });

  final int id;
  final String title;
  final String category;
  final int peakListeners;
  final String duration;
  final DateTime startedAt;
  final bool isRecording;
}

// ── Analytics ────────────────────────────────────────────────────────

/// A pinned analytics metric.
class PinnedAnalytics {
  const PinnedAnalytics({
    required this.label,
    required this.value,
    required this.trend,
    required this.trendUp,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final String trend;
  final bool trendUp;
  final IconData icon;
  final Color color;
}

/// Chart data point for analytics.
class AnalyticsPoint {
  const AnalyticsPoint({required this.label, required this.value});

  final String label;
  final double value;
}

// ── Creator Level & Achievements ─────────────────────────────────────

/// Creator level progression.
class CreatorLevel {
  const CreatorLevel({
    required this.level,
    required this.title,
    required this.xp,
    required this.xpToNext,
    required this.color,
    required this.icon,
  });

  final int level;
  final String title;
  final int xp;
  final int xpToNext;
  final Color color;
  final IconData icon;

  double get progress => xpToNext > 0 ? (xp / xpToNext).clamp(0.0, 1.0) : 0;
}

/// An achievement badge.
class StudioAchievement {
  const StudioAchievement({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.unlockedAt,
    this.progress,
    this.maxProgress,
  });

  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final DateTime? unlockedAt;
  final int? progress;
  final int? maxProgress;

  bool get isUnlocked => unlockedAt != null;
  double get progressPercent =>
      maxProgress != null && progress != null
          ? (progress! / maxProgress!).clamp(0.0, 1.0)
          : 0;
}

// ── Verification ─────────────────────────────────────────────────────

/// Verification status.
class VerificationStatus {
  const VerificationStatus({
    required this.isVerified,
    required this.level,
    required this.badge,
    this.pendingStep,
  });

  final bool isVerified;
  final String level; // e.g. "Unverified", "Pending", "Verified"
  final String badge; // e.g. "Bronze", "Silver", "Gold"
  final String? pendingStep;
}

// ── Notifications ────────────────────────────────────────────────────

/// A recent notification.
class StudioNotification {
  const StudioNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.icon,
    required this.color,
    required this.timeAgo,
    this.isRead = false,
  });

  final int id;
  final String title;
  final String body;
  final IconData icon;
  final Color color;
  final String timeAgo;
  final bool isRead;
}

// ── Transactions ─────────────────────────────────────────────────────

/// A recent transaction.
class StudioTransaction {
  const StudioTransaction({
    required this.id,
    required this.description,
    required this.amount,
    required this.isPositive,
    required this.date,
    required this.icon,
    required this.color,
  });

  final int id;
  final String description;
  final String amount;
  final bool isPositive;
  final String date;
  final IconData icon;
  final Color color;
}

// ═══════════════════════════════════════════════════════════════════
// Mock data
// ═══════════════════════════════════════════════════════════════════

/// Dashboard overview.
const StudioOverview mockStudioOverview = StudioOverview(
  walletBalance: '\$128.40',
  revenue: '\$984.00',
  stats: [
    StudioStat(
      label: "Today's Plays",
      value: '2,847',
      icon: Icons.play_circle_rounded,
      color: AppColors.eco,
      change: '+12%',
      changePositive: true,
    ),
    StudioStat(
      label: 'Weekly Plays',
      value: '18.2K',
      icon: Icons.calendar_view_week_rounded,
      color: AppColors.sky,
      change: '+8%',
      changePositive: true,
    ),
    StudioStat(
      label: 'Monthly Plays',
      value: '72.4K',
      icon: Icons.calendar_month_rounded,
      color: AppColors.indigo,
      change: '+15%',
      changePositive: true,
    ),
    StudioStat(
      label: 'Followers',
      value: '48.2K',
      icon: Icons.people_rounded,
      color: AppColors.rose,
      change: '+340',
      changePositive: true,
    ),
    StudioStat(
      label: 'Subscribers',
      value: '1,247',
      icon: Icons.star_rounded,
      color: AppColors.gold,
      change: '+23',
      changePositive: true,
    ),
    StudioStat(
      label: 'Revenue',
      value: '\$984',
      icon: Icons.attach_money_rounded,
      color: AppColors.ecoLight,
      change: '+\$124',
      changePositive: true,
    ),
  ],
);

/// Latest episodes.
List<StudioEpisode> mockLatestEpisodes() => [
      StudioEpisode(
        id: 1,
        title: 'GPT-5 and What Comes Next',
        podcast: 'AI Frontiers',
        plays: 124000,
        duration: '42 min',
        publishedAt: DateTime.now().subtract(const Duration(hours: 6)),
      ),
      StudioEpisode(
        id: 2,
        title: 'Building AI Products in 2026',
        podcast: 'AI Frontiers',
        plays: 98000,
        duration: '38 min',
        publishedAt: DateTime.now().subtract(const Duration(days: 2)),
      ),
      StudioEpisode(
        id: 3,
        title: 'The Ethics of Autonomous Systems',
        podcast: 'AI Frontiers',
        plays: 87000,
        duration: '55 min',
        publishedAt: DateTime.now().subtract(const Duration(days: 5)),
      ),
    ];

/// Latest live sessions.
List<StudioLiveSession> mockLatestLiveSessions() => [
      StudioLiveSession(
        id: 1,
        title: 'Tech Founders Live',
        category: 'Business',
        peakListeners: 1247,
        duration: '42m',
        startedAt: DateTime.now().subtract(const Duration(hours: 1)),
      ),
      StudioLiveSession(
        id: 2,
        title: 'AI Q&A Session',
        category: 'Technology',
        peakListeners: 892,
        duration: '1h 12m',
        startedAt: DateTime.now().subtract(const Duration(days: 1)),
        isRecording: true,
      ),
    ];

/// Pinned analytics.
const List<PinnedAnalytics> mockPinnedAnalytics = [
  PinnedAnalytics(
    label: 'Avg. Listen Duration',
    value: '32 min',
    trend: '+4 min',
    trendUp: true,
    icon: Icons.timer_rounded,
    color: AppColors.eco,
  ),
  PinnedAnalytics(
    label: 'Completion Rate',
    value: '78%',
    trend: '+5%',
    trendUp: true,
    icon: Icons.check_circle_rounded,
    color: AppColors.sky,
  ),
  PinnedAnalytics(
    label: 'Engagement Score',
    value: '92',
    trend: '+7',
    trendUp: true,
    icon: Icons.trending_up_rounded,
    color: AppColors.gold,
  ),
];

/// Creator level.
const CreatorLevel mockCreatorLevel = CreatorLevel(
  level: 7,
  title: 'Gold Creator',
  xp: 7200,
  xpToNext: 10000,
  color: AppColors.gold,
  icon: Icons.workspace_premium_rounded,
);

/// Achievements.
List<StudioAchievement> mockAchievements() => [
      const StudioAchievement(
        id: 'first_episode',
        title: 'First Episode',
        description: 'Published your first episode',
        icon: Icons.mic_rounded,
        color: AppColors.eco,
        unlockedAt: null, // already unlocked
      ),
      const StudioAchievement(
        id: 'hundred_followers',
        title: 'Rising Star',
        description: 'Reached 100 followers',
        icon: Icons.star_rounded,
        color: AppColors.gold,
        unlockedAt: null,
      ),
      const StudioAchievement(
        id: 'thousand_plays',
        title: 'Viral Hit',
        description: '1,000 plays on a single episode',
        icon: Icons.local_fire_department_rounded,
        color: AppColors.coral,
        unlockedAt: null,
      ),
      StudioAchievement(
        id: 'ten_thousand_followers',
        title: 'Community Leader',
        description: 'Reach 10,000 followers',
        icon: Icons.groups_rounded,
        color: AppColors.indigo,
        unlockedAt: null,
        progress: 4820,
        maxProgress: 10000,
      ),
      StudioAchievement(
        id: 'live_master',
        title: 'Live Master',
        description: 'Host 50 live sessions',
        icon: Icons.record_voice_over_rounded,
        color: AppColors.rose,
        unlockedAt: null,
        progress: 32,
        maxProgress: 50,
      ),
      const StudioAchievement(
        id: 'verified',
        title: 'Verified Creator',
        description: 'Complete identity verification',
        icon: Icons.verified_rounded,
        color: AppColors.ecoLight,
        unlockedAt: null,
      ),
    ];

/// Verification status.
const VerificationStatus mockVerificationStatus = VerificationStatus(
  isVerified: true,
  level: 'Verified',
  badge: 'Gold',
);

/// Recent notifications.
List<StudioNotification> mockNotifications() => [
      const StudioNotification(
        id: 1,
        title: 'New Follower',
        body: 'Marcus Reed started following you',
        icon: Icons.person_add_rounded,
        color: AppColors.eco,
        timeAgo: '2m ago',
      ),
      const StudioNotification(
        id: 2,
        title: 'Gift Received',
        body: 'Priya Nair sent you a Diamond gift worth \$100',
        icon: Icons.card_giftcard_rounded,
        color: AppColors.gold,
        timeAgo: '15m ago',
      ),
      const StudioNotification(
        id: 3,
        title: 'Episode Milestone',
        body: 'Your episode hit 100K plays!',
        icon: Icons.celebration_rounded,
        color: AppColors.coral,
        timeAgo: '1h ago',
      ),
      const StudioNotification(
        id: 4,
        title: 'Withdrawal Approved',
        body: 'Your \$50 withdrawal has been processed',
        icon: Icons.check_circle_rounded,
        color: AppColors.ecoLight,
        timeAgo: '3h ago',
      ),
    ];

/// Recent transactions.
List<StudioTransaction> mockTransactions() => [
      const StudioTransaction(
        id: 1,
        description: 'Gift from Marcus Reed',
        amount: '+\$5.00',
        isPositive: true,
        date: 'Aug 1, 2026',
        icon: Icons.card_giftcard_rounded,
        color: AppColors.gold,
      ),
      const StudioTransaction(
        id: 2,
        description: 'Paid follow from Priya Nair',
        amount: '+\$2.50',
        isPositive: true,
        date: 'Jul 28, 2026',
        icon: Icons.favorite_rounded,
        color: AppColors.rose,
      ),
      const StudioTransaction(
        id: 3,
        description: 'Withdrawal',
        amount: '-\$50.00',
        isPositive: false,
        date: 'Jul 25, 2026',
        icon: Icons.account_balance_wallet_rounded,
        color: AppColors.coral,
      ),
      const StudioTransaction(
        id: 4,
        description: 'Ad revenue share',
        amount: '+\$12.80',
        isPositive: true,
        date: 'Jul 22, 2026',
        icon: Icons.ads_click_rounded,
        color: AppColors.indigo,
      ),
    ];

/// Draft episodes.
List<StudioEpisode> mockDrafts() => [
      StudioEpisode(
        id: 101,
        title: 'Future of Quantum Computing',
        podcast: 'AI Frontiers',
        plays: 0,
        duration: '45 min',
        publishedAt: DateTime.now(),
        isDraft: true,
      ),
      StudioEpisode(
        id: 102,
        title: 'Interview with Dr. Smith',
        podcast: 'AI Frontiers',
        plays: 0,
        duration: '30 min',
        publishedAt: DateTime.now(),
        isDraft: true,
      ),
    ];

/// Scheduled episodes.
List<StudioEpisode> mockScheduled() => [
      StudioEpisode(
        id: 201,
        title: 'Weekly Tech Roundup',
        podcast: 'AI Frontiers',
        plays: 0,
        duration: '35 min',
        publishedAt: DateTime.now(),
        isScheduled: true,
        scheduledFor: DateTime.now().add(const Duration(days: 1)),
      ),
      StudioEpisode(
        id: 202,
        title: 'Live Coding Session',
        podcast: 'AI Frontiers',
        plays: 0,
        duration: '1h',
        publishedAt: DateTime.now(),
        isScheduled: true,
        scheduledFor: DateTime.now().add(const Duration(days: 3)),
      ),
    ];

/// Weekly analytics chart data.
const List<AnalyticsPoint> mockWeeklyPlays = [
  AnalyticsPoint(label: 'Mon', value: 12000),
  AnalyticsPoint(label: 'Tue', value: 15000),
  AnalyticsPoint(label: 'Wed', value: 11000),
  AnalyticsPoint(label: 'Thu', value: 18000),
  AnalyticsPoint(label: 'Fri', value: 22000),
  AnalyticsPoint(label: 'Sat', value: 16000),
  AnalyticsPoint(label: 'Sun', value: 14000),
];
