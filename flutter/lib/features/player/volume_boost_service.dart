/// Volume Boost service — provides volume multiplier values for each boost level.
///
/// Since pure Dart cannot do real-time audio DSP, we use `just_audio`'s
/// `setVolume()` method which accepts multipliers above 1.0 to boost volume.
/// Levels: 0 = Off (1.0×), 1 = Low (+6dB → ~2.0×), 2 = Med (+12dB → ~4.0×),
/// 3 = High (+18dB → ~8.0×).
///
/// These are approximate dB-to-linear conversions. In practice, values above
/// 1.0 boost the output gain on platforms that support it.
abstract final class VolumeBoostService {
  /// Returns the volume multiplier for the given [level] (0–3).
  ///
  /// | Level | Label | Multiplier |
  /// |-------|-------|------------|
  /// |   0   | Off   |   1.0      |
  /// |   1   | Low   |   2.0      |
  /// |   2   | Med   |   4.0      |
  /// |   3   | High  |   8.0      |
  static double multiplierForLevel(int level) => switch (level) {
        0 => 1.0,
        1 => 2.0,
        2 => 4.0,
        3 => 8.0,
        _ => 1.0,
      };

  /// Human-readable label for each boost level.
  static String labelForLevel(int level) => switch (level) {
        0 => 'Off',
        1 => 'Low',
        2 => 'Med',
        3 => 'High',
        _ => 'Off',
      };
}
