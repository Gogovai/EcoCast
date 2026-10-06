/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Content Filter & Age Gating
///
/// Enforces explicit content policies and age restrictions per app store
/// requirements and platform policy.
/// ════════════════════════════════════════════════════════════════════════════

library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/authentication_repository.dart';

/// Age rating levels matching app store requirements
enum AgeRating {
  general,    // 4+ / Everyone
  teen,       // 12+ / Teen
  mature,     // 17+ / Mature
}

/// User's age verification status
class AgeVerificationStatus {
  const AgeVerificationStatus({
    required this.isVerified,
    this.dateOfBirth,
    this.age,
    this.method,
    this.verifiedAt,
  });

  final bool isVerified;
  final DateTime? dateOfBirth;
  final int? age;
  final String? method;
  final DateTime? verifiedAt;

  bool canAccess(AgeRating contentRating) {
    if (!isVerified || dateOfBirth == null) return contentRating == AgeRating.general;

    final userAge = age ?? _calculateAge(dateOfBirth!);
    return switch (contentRating) {
      AgeRating.general => true,
      AgeRating.teen => userAge >= 13,
      AgeRating.mature => userAge >= 17,
    };
  }

  int _calculateAge(DateTime dob) {
    final now = DateTime.now();
    int age = now.year - dob.year;
    if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) {
      age--;
    }
    return age;
  }

  factory AgeVerificationStatus.fromProfile(Map<String, dynamic> profile) {
    final dob = profile['date_of_birth'] != null
        ? DateTime.parse(profile['date_of_birth'] as String)
        : null;
    return AgeVerificationStatus(
      isVerified: profile['age_verified'] as bool? ?? false,
      dateOfBirth: dob,
      method: profile['age_verification_method'] as String?,
      verifiedAt: profile['age_verified_at'] != null
          ? DateTime.parse(profile['age_verified_at'] as String)
          : null,
    );
  }
}

/// Content filter service for UI-level enforcement
class ContentFilter {
  const ContentFilter();

  /// Check if user can access content with given rating
  bool canAccessContent({
    required AgeVerificationStatus userStatus,
    required AgeRating contentRating,
    required bool contentIsExplicit,
  }) {
    // Explicit content requires mature rating access
    if (contentIsExplicit && contentRating != AgeRating.mature) {
      return userStatus.canAccess(AgeRating.mature);
    }
    return userStatus.canAccess(contentRating);
  }

  /// Get filtered content list based on user's age status
  List<T> filterContent<T>({
    required List<T> allContent,
    required AgeVerificationStatus userStatus,
    required AgeRating Function(T) getRating,
    required bool Function(T) getExplicit,
  }) {
    return allContent.where((item) {
      final rating = getRating(item);
      final isExplicit = getExplicit(item);
      return canAccessContent(
        userStatus: userStatus,
        contentRating: rating,
        contentIsExplicit: isExplicit,
      );
    }).toList();
  }

  /// Get appropriate content warning for UI
  String? getContentWarning({
    required AgeRating contentRating,
    required bool contentIsExplicit,
    required AgeVerificationStatus userStatus,
  }) {
    if (!userStatus.isVerified) {
      if (contentRating != AgeRating.general || contentIsExplicit) {
        return 'Age verification required to access this content';
      }
    }

    if (!userStatus.canAccess(contentRating) ||
        (contentIsExplicit && !userStatus.canAccess(AgeRating.mature))) {
      return switch (contentRating) {
        AgeRating.teen => 'You must be 13+ to access this content',
        AgeRating.mature => 'You must be 17+ to access this content',
        AgeRating.general => contentIsExplicit
            ? 'Explicit content - age verification required'
            : null,
      };
    }
    return null;
  }

  /// Build age gate dialog
  Widget buildAgeGate({
    required BuildContext context,
    required String message,
    required VoidCallback onVerify,
    VoidCallback? onCancel,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AlertDialog(
      backgroundColor: isDark ? Colors.grey[900] : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.shield_rounded, color: Colors.orange, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Age Verification Required',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: isDark ? Colors.white : Colors.black,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        message,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          height: 1.5,
          color: isDark ? Colors.grey[300] : Colors.grey[700],
        ),
      ),
      actions: [
        if (onCancel != null)
          TextButton(
            onPressed: onCancel,
            child: Text(
              'Cancel',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
          ),
          FilledButton(
            onPressed: onVerify,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF006B3F),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text(
              'Verify Age',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

/// Provider for current user's age verification status
final ageVerificationProvider = FutureProvider<AgeVerificationStatus>((ref) async {
  final authRepo = ref.read(authenticationRepositoryProvider);
  final profile = await authRepo.getCurrentUserProfile();
  if (profile == null) return const AgeVerificationStatus(isVerified: false);
  return AgeVerificationStatus.fromProfile(profile);
});