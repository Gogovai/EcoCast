library;

/// Data models for the Creator Verification experience.

import 'package:flutter/material.dart';

// ═══════════════════════════════════════════════════════════════════
// Verification levels
// ═══════════════════════════════════════════════════════════════════

enum CreatorLevel { normal, verified, premium }

/// One verification tier the creator can pick (Normal / Verified /
/// Premium Verified).
class VerificationLevel {
  const VerificationLevel({
    required this.kind,
    required this.title,
    required this.tagline,
    required this.icon,
    required this.color,
    required this.priceLabel,
    required this.hasBadge,
    required this.highlights,
  });

  final CreatorLevel kind;
  final String title;
  final String tagline;
  final IconData icon;
  final Color color;
  final String priceLabel;
  final bool hasBadge;
  final List<String> highlights;

  bool get isPremium => kind == CreatorLevel.premium;
}

// ═══════════════════════════════════════════════════════════════════
// Verification progress
// ═══════════════════════════════════════════════════════════════════

/// One step in the verification checklist.
class VerificationStep {
  const VerificationStep({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.done,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool done;
}

// ═══════════════════════════════════════════════════════════════════
// Documents (upload slots)
// ═══════════════════════════════════════════════════════════════════

/// A document slot in the verification flow.
class DocumentSlot {
  const DocumentSlot({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.documentType,
    this.uploaded = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;

  /// Stable backend document type (`verification_documents.document_type`).
  final String documentType;
  final bool uploaded;
}

// ═══════════════════════════════════════════════════════════════════
// Verification benefits
// ═══════════════════════════════════════════════════════════════════

/// One benefit tile in the "Why get verified" grid.
class VerificationBenefit {
  const VerificationBenefit({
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

// ═══════════════════════════════════════════════════════════════════
// Creator level preview
// ═══════════════════════════════════════════════════════════════════

/// One creator-level milestone (New Voice → Icon).
class CreatorTier {
  const CreatorTier({
    required this.level,
    required this.name,
    required this.minXp,
  });

  final int level;
  final String name;
  final int minXp;
}
