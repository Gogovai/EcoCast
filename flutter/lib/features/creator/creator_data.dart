import 'package:flutter/material.dart';

// ═══════════════════════════════════════════════════════════════════
// Creator Center data models.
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

/// Creator Economy headline stats.
class EconomyStat {
  const EconomyStat({required this.value, required this.label});

  final String value;
  final String label;
}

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
