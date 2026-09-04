library;

/// Mock data for the Creator Verification experience.
///
/// There is no React equivalent — this is a new premium screen taking the
/// best ideas from the "become a creator" verification steps. All values
/// are illustrative; no backend is connected. Follows the data-driven
/// pattern used by the Wallet (data → repository → page).

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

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

final List<VerificationLevel> mockVerificationLevels = [
  VerificationLevel(
    kind: CreatorLevel.normal,
    title: 'Normal',
    tagline: 'Just getting started',
    icon: Icons.person_outline_rounded,
    color: AppColors.lightTextTertiary,
    priceLabel: 'Free',
    hasBadge: false,
    highlights: [
      'Standard profile',
      'Basic analytics',
      'Standard payout limits',
    ],
  ),
  VerificationLevel(
    kind: CreatorLevel.verified,
    title: 'Verified',
    tagline: 'Blue badge & trust',
    icon: Icons.verified_rounded,
    color: AppColors.sky,
    priceLabel: 'Free',
    hasBadge: true,
    highlights: [
      'Blue badge on your profile',
      'Higher visibility in feeds',
      'Priority support',
    ],
  ),
  VerificationLevel(
    kind: CreatorLevel.premium,
    title: 'Premium Verified',
    tagline: 'Everything, elevated',
    icon: Icons.workspace_premium_rounded,
    color: AppColors.gold,
    priceLabel: '\$4.99/mo',
    hasBadge: true,
    highlights: [
      'Premium badge + glow',
      '2× payout limits & lower fees',
      'Early access to new features',
    ],
  ),
];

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

const List<VerificationStep> mockVerificationChecklist = [
  VerificationStep(
    title: 'Documents uploaded',
    subtitle: 'Government ID + proof of address',
    icon: Icons.description_rounded,
    color: AppColors.indigo,
    done: true,
  ),
  VerificationStep(
    title: 'Identity check',
    subtitle: 'Selfie match · takes ~2 minutes',
    icon: Icons.face_retouching_natural_rounded,
    color: AppColors.sky,
    done: true,
  ),
  VerificationStep(
    title: 'Human review',
    subtitle: 'Usually completed within 48 hours',
    icon: Icons.hourglass_top_rounded,
    color: AppColors.amber,
    done: false,
  ),
  VerificationStep(
    title: 'Badge goes live',
    subtitle: 'Your badge appears on your profile',
    icon: Icons.verified_rounded,
    color: AppColors.eco,
    done: false,
  ),
];

// ═══════════════════════════════════════════════════════════════════
// Documents (upload slots)
// ═══════════════════════════════════════════════════════════════════

/// A document slot in the verification flow. `uploaded` is the demo-mode
/// default; the live page overlays the real submission state from the
/// verification repository.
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

const List<DocumentSlot> mockDocumentSlots = [
  DocumentSlot(
    title: 'Government ID',
    subtitle: 'Passport or driver licence',
    icon: Icons.badge_rounded,
    color: AppColors.indigo,
    documentType: 'government_id',
    uploaded: true,
  ),
  DocumentSlot(
    title: 'Proof of address',
    subtitle: 'Utility bill · last 3 months',
    icon: Icons.home_rounded,
    color: AppColors.sky,
    documentType: 'proof_of_address',
    uploaded: false,
  ),
];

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

const List<VerificationBenefit> mockVerificationBenefits = [
  VerificationBenefit(
    icon: Icons.verified_rounded,
    color: AppColors.sky,
    title: 'Blue badge',
    subtitle: 'An instantly recognizable checkmark on your profile.',
  ),
  VerificationBenefit(
    icon: Icons.visibility_rounded,
    color: AppColors.indigo,
    title: 'More visibility',
    subtitle: 'Ranked higher in search results and discovery feeds.',
  ),
  VerificationBenefit(
    icon: Icons.trending_up_rounded,
    color: AppColors.eco,
    title: 'Better payouts',
    subtitle: 'Higher withdrawal limits and lower platform fees.',
  ),
  VerificationBenefit(
    icon: Icons.support_agent_rounded,
    color: AppColors.amber,
    title: 'Priority support',
    subtitle: 'Faster human help whenever you need it.',
  ),
];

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

const List<CreatorTier> mockCreatorTiers = [
  CreatorTier(level: 1, name: 'New Voice', minXp: 0),
  CreatorTier(level: 2, name: 'Rising', minXp: 500),
  CreatorTier(level: 3, name: 'Established', minXp: 1500),
  CreatorTier(level: 4, name: 'Star', minXp: 4000),
  CreatorTier(level: 5, name: 'Icon', minXp: 10000),
];

/// The mock creator's current standing on the level ladder.
const int mockCurrentTierLevel = 3;
const double mockCurrentXp = 2450;
