import 'live_data.dart';

// ═══════════════════════════════════════════════════════════════════
// Creator live control panel data (host / co-host only).
//
// No backend yet — these models are produced by the mock
// `LiveHostRepository` so the panel only talks to repository interfaces.
// ═══════════════════════════════════════════════════════════════════

/// A member of the audience the host can moderate.
class AudienceMember {
  const AudienceMember({
    required this.id,
    required this.name,
    required this.avatar,
    this.role = 'listener',
    this.onStage = false,
    this.muted = false,
    this.forceMuted = false,
    this.following = false,
    this.isVerified = false,
    this.isCreator = false,
    this.joinedAt,
  });

  final String id;
  final String name;
  final String avatar;

  /// Membership role: host / co_host / speaker / moderator / listener.
  final String role;

  /// Whether this member is currently on stage (speaker/co-host/host).
  final bool onStage;

  /// Whether the host muted this member (they can't use the mic).
  final bool muted;

  /// Whether the host force-muted this member (they can't unmute themselves).
  final bool forceMuted;

  /// Whether they follow the host (followers-only gate).
  final bool following;

  /// Whether the member has a verified profile badge.
  final bool isVerified;

  /// Whether the member is a creator (creator-program member).
  final bool isCreator;

  /// When this member joined the room.
  final DateTime? joinedAt;

  AudienceMember copyWith({
    String? role,
    bool? onStage,
    bool? muted,
    bool? forceMuted,
    bool? following,
    bool? isVerified,
    bool? isCreator,
    DateTime? joinedAt,
  }) {
    return AudienceMember(
      id: id,
      name: name,
      avatar: avatar,
      role: role ?? this.role,
      onStage: onStage ?? this.onStage,
      muted: muted ?? this.muted,
      forceMuted: forceMuted ?? this.forceMuted,
      following: following ?? this.following,
      isVerified: isVerified ?? this.isVerified,
      isCreator: isCreator ?? this.isCreator,
      joinedAt: joinedAt ?? this.joinedAt,
    );
  }
}

/// A viewer requesting to join the stage as a speaker.
class SpeakerRequest {
  const SpeakerRequest({
    required this.id,
    required this.userId,
    required this.name,
    required this.avatar,
    required this.timestamp,
    this.isVerified = false,
    this.isCreator = false,
  });

  /// Sentinel for a request that was approved/rejected/cancelled — the host
  /// panel's AnimatedList uses [id] to remove the entry from the queue.
  factory SpeakerRequest.cancelled(String id) => SpeakerRequest(
    id: id,
    userId: '',
    name: '',
    avatar: '',
    timestamp: DateTime(0),
  );

  final String id;
  final String userId;
  final String name;
  final String avatar;
  final DateTime timestamp;

  /// Whether the requester has a verified profile badge.
  final bool isVerified;

  /// Whether the requester is a creator (creator-program member).
  final bool isCreator;
}

/// Audience analytics snapshot for the live room.
class LiveRoomAnalytics {
  const LiveRoomAnalytics({
    required this.peakListeners,
    required this.totalListeners,
    required this.chatMessages,
    required this.reactions,
    required this.averageListenSeconds,
  });

  /// Highest concurrent listener count.
  final int peakListeners;

  /// Unique listeners who joined at any point.
  final int totalListeners;

  /// Chat messages sent this session.
  final int chatMessages;

  /// Reactions (hearts, emoji) sent this session.
  final int reactions;

  /// Average time listeners stay connected.
  final int averageListenSeconds;
}

/// The host's live-room state: live/mic/recording/lock + stage + room meta
/// and the room-experience gates (gifts / stage requests / speaker limit).
///
/// Chat moderation state (slow/followers/subscribers modes) lives in the
/// comment repository, so it is intentionally not duplicated here.
class LiveHostState {
  const LiveHostState({
    required this.isLive,
    required this.micMuted,
    required this.isRecording,
    required this.locked,
    required this.title,
    required this.category,
    required this.stage,
    this.giftsEnabled = true,
    this.stageRequestsEnabled = true,
    this.maxSpeakers = 8,
    this.greetingMessage = '',
    this.coverImageUrl,
    this.backgroundAudioUrl,
    this.backgroundAudioVolume = 0.35,
    this.backgroundAudioPlaying = false,
    this.recordingStartedAt,
  });

  final bool isLive;
  final bool micMuted;
  final bool isRecording;
  final bool locked;
  final String title;
  final String category;

  /// The host's view of the stage (host first, then guests).
  final List<LiveSpeaker> stage;

  /// Whether viewers can send gifts in this room (server-enforced).
  final bool giftsEnabled;

  /// Whether viewers can request to join the stage (server-enforced).
  final bool stageRequestsEnabled;

  /// Hard cap on speakers (host + co-hosts + guests) enforced by the RPCs.
  final int maxSpeakers;

  /// Message emitted into chat whenever a listener joins this room.
  final String greetingMessage;

  /// Current room backdrop URL, or null when no custom backdrop is set.
  final String? coverImageUrl;

  /// Public audio URL and playback controls applied to every connected listener.
  final String? backgroundAudioUrl;
  final double backgroundAudioVolume;
  final bool backgroundAudioPlaying;

  /// When the current recording started (null when not recording).
  /// Used for the REC timer in the header.
  final DateTime? recordingStartedAt;

  /// Computed recording duration from [recordingStartedAt] (or zero if not recording).
  Duration get recordingDuration {
    if (isRecording && recordingStartedAt != null) {
      return DateTime.now().difference(recordingStartedAt!);
    }
    return Duration.zero;
  }

  LiveHostState copyWith({
    bool? isLive,
    bool? micMuted,
    bool? isRecording,
    bool? locked,
    String? title,
    String? category,
    List<LiveSpeaker>? stage,
    bool? giftsEnabled,
    bool? stageRequestsEnabled,
    int? maxSpeakers,
    String? greetingMessage,
    String? coverImageUrl,
    String? backgroundAudioUrl,
    double? backgroundAudioVolume,
    bool? backgroundAudioPlaying,
    DateTime? recordingStartedAt,
    bool clearRecordingStartedAt = false,
    bool clearCoverImageUrl = false,
    bool clearBackgroundAudioUrl = false,
  }) {
    return LiveHostState(
      isLive: isLive ?? this.isLive,
      micMuted: micMuted ?? this.micMuted,
      isRecording: isRecording ?? this.isRecording,
      locked: locked ?? this.locked,
      title: title ?? this.title,
      category: category ?? this.category,
      stage: stage ?? this.stage,
      giftsEnabled: giftsEnabled ?? this.giftsEnabled,
      stageRequestsEnabled: stageRequestsEnabled ?? this.stageRequestsEnabled,
      maxSpeakers: maxSpeakers ?? this.maxSpeakers,
      greetingMessage: greetingMessage ?? this.greetingMessage,
      coverImageUrl: clearCoverImageUrl
          ? null
          : (coverImageUrl ?? this.coverImageUrl),
      backgroundAudioUrl: clearBackgroundAudioUrl
          ? null
          : (backgroundAudioUrl ?? this.backgroundAudioUrl),
      backgroundAudioVolume:
          backgroundAudioVolume ?? this.backgroundAudioVolume,
      backgroundAudioPlaying:
          backgroundAudioPlaying ?? this.backgroundAudioPlaying,
      recordingStartedAt: clearRecordingStartedAt
          ? null
          : (recordingStartedAt ?? this.recordingStartedAt),
    );
  }
}

/// A listener's stage state in the currently joined room.
enum StageStatus {
  /// Not on stage and no pending request.
  listener,

  /// Stage request sent — waiting for the host.
  pending,

  /// On stage (approved / invited / co-host) — mic may publish.
  speaker,

  /// The last stage request was declined by the host.
  rejected,
}

/// A snapshot of the current user's stage state in a room.
class LiveStageStatus {
  const LiveStageStatus(this.status, {this.message, this.isMuted = false});

  final StageStatus status;

  /// Human-readable context (e.g. the decline reason).
  final String? message;

  /// Host-enforced mute state for the current speaker/co-host.
  final bool isMuted;

  bool get isOnStage => status == StageStatus.speaker;
}
