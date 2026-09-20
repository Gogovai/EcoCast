import 'package:flutter/material.dart';

/// Ambient Relaxation catalogue (Podbean 2025 §2 `Ambient Relaxation`).
///
/// Podbean ships a relaxation sound library as a first-class 2025 section;
/// the Premium+ listener plan unlocks the full library ("All Premium +
/// unlimited ambient sounds"), so every entry carries [isFree] to mark the
/// small free allowance.
///
/// [streamUrl] is null for the bundled demo catalogue: the engine then runs a
/// silent ticker so the UI (progress, sleep timer, queue) is exercisable
/// without network audio — the same graceful degradation the episode player
/// uses when an episode has no `audioUrl`.
@immutable
class AmbientSound {
  const AmbientSound({
    required this.id,
    required this.name,
    required this.category,
    required this.icon,
    required this.minutes,
    this.isFree = false,
    this.streamUrl,
  });

  final String id;
  final String name;
  final AmbientCategory category;
  final IconData icon;

  /// Looping length, shown on the card.
  final int minutes;

  /// Available without a Premium+ subscription.
  final bool isFree;

  /// Remote loop to stream; null in demo mode.
  final String? streamUrl;
}

enum AmbientCategory {
  all('All'),
  rain('Rain'),
  water('Water'),
  nature('Nature'),
  sleep('Sleep'),
  noise('Noise'),
  fire('Fire');

  const AmbientCategory(this.label);

  final String label;
}

const List<AmbientSound> ambientSounds = [
  AmbientSound(
    id: 'rain-soft',
    name: 'Gentle Rain',
    category: AmbientCategory.rain,
    icon: Icons.grain_rounded,
    minutes: 60,
    isFree: true,
  ),
  AmbientSound(
    id: 'rain-heavy',
    name: 'Heavy Rainfall',
    category: AmbientCategory.rain,
    icon: Icons.water_drop_rounded,
    minutes: 60,
  ),
  AmbientSound(
    id: 'rain-window',
    name: 'Rain on Window',
    category: AmbientCategory.rain,
    icon: Icons.window_rounded,
    minutes: 45,
  ),
  AmbientSound(
    id: 'thunder',
    name: 'Distant Thunder',
    category: AmbientCategory.rain,
    icon: Icons.flash_on_rounded,
    minutes: 50,
  ),
  AmbientSound(
    id: 'ocean',
    name: 'Ocean Waves',
    category: AmbientCategory.water,
    icon: Icons.waves_rounded,
    minutes: 60,
    isFree: true,
  ),
  AmbientSound(
    id: 'river',
    name: 'Mountain River',
    category: AmbientCategory.water,
    icon: Icons.water_rounded,
    minutes: 60,
  ),
  AmbientSound(
    id: 'waterfall',
    name: 'Waterfall',
    category: AmbientCategory.water,
    icon: Icons.landscape_rounded,
    minutes: 45,
  ),
  AmbientSound(
    id: 'forest',
    name: 'Forest Birds',
    category: AmbientCategory.nature,
    icon: Icons.forest_rounded,
    minutes: 45,
    isFree: true,
  ),
  AmbientSound(
    id: 'night',
    name: 'Summer Night',
    category: AmbientCategory.nature,
    icon: Icons.nightlight_round,
    minutes: 60,
  ),
  AmbientSound(
    id: 'wind',
    name: 'Soft Wind',
    category: AmbientCategory.nature,
    icon: Icons.air_rounded,
    minutes: 50,
  ),
  AmbientSound(
    id: 'white-noise',
    name: 'White Noise',
    category: AmbientCategory.noise,
    icon: Icons.blur_on_rounded,
    minutes: 90,
    isFree: true,
  ),
  AmbientSound(
    id: 'brown-noise',
    name: 'Brown Noise',
    category: AmbientCategory.noise,
    icon: Icons.blur_linear_rounded,
    minutes: 90,
  ),
  AmbientSound(
    id: 'pink-noise',
    name: 'Pink Noise',
    category: AmbientCategory.noise,
    icon: Icons.blur_circular_rounded,
    minutes: 90,
  ),
  AmbientSound(
    id: 'fireplace',
    name: 'Fireplace',
    category: AmbientCategory.fire,
    icon: Icons.local_fire_department_rounded,
    minutes: 60,
    isFree: true,
  ),
  AmbientSound(
    id: 'campfire',
    name: 'Campfire & Crickets',
    category: AmbientCategory.fire,
    icon: Icons.outdoor_grill_rounded,
    minutes: 60,
  ),
  AmbientSound(
    id: 'cafe',
    name: 'Coffee Shop',
    category: AmbientCategory.noise,
    icon: Icons.local_cafe_rounded,
    minutes: 45,
  ),
  AmbientSound(
    id: 'train',
    name: 'Night Train',
    category: AmbientCategory.sleep,
    icon: Icons.train_rounded,
    minutes: 75,
  ),
  AmbientSound(
    id: 'lullaby',
    name: 'Sleep Piano',
    category: AmbientCategory.sleep,
    icon: Icons.piano_rounded,
    minutes: 60,
  ),
  AmbientSound(
    id: 'deep-focus',
    name: 'Deep Focus',
    category: AmbientCategory.sleep,
    icon: Icons.psychology_rounded,
    minutes: 50,
  ),
  AmbientSound(
    id: 'tibetan-bowl',
    name: 'Singing Bowl',
    category: AmbientCategory.sleep,
    icon: Icons.spa_rounded,
    minutes: 40,
  ),
];

/// Sleep-timer presets offered by the now-playing bar (minutes).
const List<int> ambientSleepPresets = [15, 30, 60, 90];
