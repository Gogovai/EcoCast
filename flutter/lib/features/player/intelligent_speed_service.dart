/// Podbean-style "Intelligent Speed" — scans waveform amplitude data to
/// detect silence / dead-air gaps, then produces skip markers that the
/// player engine uses to auto-seek past silent regions during playback.
///
/// Pure-Dart, no native DSP. The silence detection is heuristic: each
/// waveform sample represents a small time bucket; consecutive low-amplitude
/// buckets longer than [minGapDuration] are merged into a single skip region.
class IntelligentSpeedService {
  const IntelligentSpeedService._();

  // ── Tuning knobs ────────────────────────────────────────────────────

  /// Amplitude threshold below which a waveform sample is considered
  /// silent. The waveform is normalised 0..1; 0.01 ≈ −40 dB.
  static const double silenceThreshold = 0.01;

  /// Minimum silence duration (seconds) to create a skip marker.
  /// Gaps shorter than this are left in-place to avoid chopping speech
  /// pauses that sound natural.
  static const double minGapDuration = 0.5;

  /// Merge gaps that are closer together than this (seconds) so tiny
  /// blips of sound between two long silences don't create two separate
  /// skip regions.
  static const double mergeWindow = 0.25;

  // ── Public API ──────────────────────────────────────────────────────

  /// Analyses [waveform] (a list of normalised amplitude samples) for an
  /// episode of [durationSeconds] and returns contiguous silence regions
  /// as `({double start, double end})` skip markers (in seconds).
  ///
  /// When [waveform] is `null` or empty, returns an empty list — the
  /// caller simply doesn't skip anything.
  static List<SilenceGap> detectGaps(
    List<double>? waveform, {
    required int durationSeconds,
  }) {
    if (waveform == null || waveform.isEmpty || durationSeconds <= 0) {
      return const [];
    }

    final sampleDuration = durationSeconds / waveform.length;
    final gaps = <SilenceGap>[];

    int? gapStart; // sample index where the current silence run started

    for (var i = 0; i < waveform.length; i++) {
      final silent = waveform[i].abs() < silenceThreshold;

      if (silent) {
        gapStart ??= i;
      } else if (gapStart != null) {
        _commitGap(gaps, gapStart, i, sampleDuration);
        gapStart = null;
      }
    }
    // Handle trailing silence.
    if (gapStart != null) {
      _commitGap(gaps, gapStart, waveform.length, sampleDuration);
    }

    // Merge nearby gaps.
    return _mergeGaps(gaps);
  }

  // ── Internals ───────────────────────────────────────────────────────

  static void _commitGap(
    List<SilenceGap> gaps,
    int startSample,
    int endSample,
    double sampleDuration,
  ) {
    final startSec = startSample * sampleDuration;
    final endSec = endSample * sampleDuration;
    final duration = endSec - startSec;
    if (duration >= minGapDuration) {
      gaps.add(SilenceGap(start: startSec, end: endSec));
    }
  }

  /// Merges gaps that are separated by less than [mergeWindow] seconds.
  static List<SilenceGap> _mergeGaps(List<SilenceGap> gaps) {
    if (gaps.length <= 1) return gaps;
    final merged = <SilenceGap>[gaps.first];
    for (var i = 1; i < gaps.length; i++) {
      final prev = merged.last;
      final curr = gaps[i];
      if (curr.start - prev.end <= mergeWindow) {
        // Extend the previous gap.
        merged[merged.length - 1] = SilenceGap(
          start: prev.start,
          end: curr.end,
        );
      } else {
        merged.add(curr);
      }
    }
    return merged;
  }
}

/// A contiguous silent region in the audio — [start] and [end] are in seconds.
class SilenceGap {
  const SilenceGap({required this.start, required this.end});

  final double start;
  final double end;

  double get duration => end - start;

  @override
  String toString() =>
      'SilenceGap(${start.toStringAsFixed(1)}s – ${end.toStringAsFixed(1)}s)';
}
