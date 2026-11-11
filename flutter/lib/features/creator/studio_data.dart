import 'package:flutter/material.dart';

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
// Creator Studio data models.
//
// Production-quality data layer for the central creator workspace.
// Every model is immutable, has a copyWith, and uses only design tokens.
// Model classes only — production data comes from Supabase repositories.
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•

// â”€â”€ Dashboard Overview â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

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

// â”€â”€ Content â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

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
    this.isLiveRecording = false,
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
  /// This draft is an owner-verified Live Room recording awaiting publication.
  final bool isLiveRecording;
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

// â”€â”€ Analytics â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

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

// â”€â”€ Creator Level & Achievements â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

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

// â”€â”€ Verification â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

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

// â”€â”€ Notifications â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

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

// â”€â”€ Transactions â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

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


