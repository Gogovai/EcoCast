import 'package:supabase_flutter/supabase_flutter.dart';

/// Lightweight user profile derived from Supabase [User].
///
/// Stores only the fields the app needs, decoupled from Supabase internals.
class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.fullName,
    this.avatarUrl,
    this.username,
    this.phone,
    this.role = UserRole.listener,
  });

  /// Creates an [AppUser] from a Supabase [User].
  factory AppUser.fromSupabaseUser(User user) {
    final metadata = user.userMetadata ?? {};
    return AppUser(
      id: user.id,
      email: user.email ?? '',
      fullName: metadata['full_name'] as String? ??
          metadata['name'] as String? ??
          '',
      avatarUrl: metadata['avatar_url'] as String? ??
          metadata['picture'] as String?,
      username: metadata['username'] as String?,
      phone: user.phone,
    );
  }

  final String id;
  final String email;
  final String fullName;
  final String? avatarUrl;
  final String? username;
  final String? phone;
  final UserRole role;

  /// Display name with fallback.
  String get displayName {
    final name = fullName.trim();
    if (name.isNotEmpty) return name;
    final emailName = email.split('@').first.trim();
    return emailName.isNotEmpty ? emailName : 'Listener';
  }

  /// Whether this account has the Creator role (backend `users.role`).
  ///
  /// This is the authoritative source for creator-only features — never gate
  /// those on a local boolean.
  bool get isCreator => role == UserRole.creator || role == UserRole.admin;

  /// Platform staff (admin / moderator) — granted by admins, gates the
  /// Administration panel and also retains access to creator tools.
  bool get isStaff =>
      role == UserRole.admin || role == UserRole.moderator;

  /// Initials for avatar placeholder.
  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'U';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  AppUser copyWith({
    String? id,
    String? email,
    String? fullName,
    String? avatarUrl,
    String? username,
    UserRole? role,
  }) {
    return AppUser(
      id: id ?? this.id,
      email: email ?? this.email,
      fullName: fullName ?? this.fullName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      username: username ?? this.username,
      phone: phone,
      role: role ?? this.role,
    );
  }
}

/// User role in EcoCast.
///
/// Everyone starts as [listener]. Creator onboarding happens later from
/// Settings → Creator Center; admin / moderator are granted by admins
/// (Sprint 13) and gate the Administration panel.
enum UserRole {
  listener,
  creator,
  admin,
  moderator,
}
