import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../subscription/subscription_provider.dart';
import 'ambient_data.dart';
import 'ambient_provider.dart';

/// Ambient Relaxation (Podbean 2025 §2 / §35) — a relaxation sound library.
///
/// Free listeners get the small `isFree` allowance; Premium+ unlocks the full
/// library ("All Premium + unlimited ambient sounds"). Rendered body-only by
/// the router inside a [DetailScaffold].
class AmbientPage extends ConsumerStatefulWidget {
  const AmbientPage({super.key});

  @override
  ConsumerState<AmbientPage> createState() => _AmbientPageState();
}

class _AmbientPageState extends ConsumerState<AmbientPage> {
  AmbientCategory _category = AmbientCategory.all;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ambientProvider);
    final isPremium = ref.watch(premiumSubscriberProvider).value ?? false;
    final sounds = _category == AmbientCategory.all
        ? ambientSounds
        : ambientSounds.where((s) => s.category == _category).toList();

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.l,
              AppSpacing.l,
              AppSpacing.l,
              AppSpacing.l,
            ),
            children: [
              _PremiumBanner(isPremium: isPremium),
              const SizedBox(height: AppSpacing.l),
              SizedBox(
                height: 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: AmbientCategory.values.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: AppSpacing.s),
                  itemBuilder: (context, i) {
                    final category = AmbientCategory.values[i];
                    final selected = category == _category;
                    return GestureDetector(
                      onTap: () => setState(() => _category = category),
                      behavior: HitTestBehavior.opaque,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.m,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.amber
                              : AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(AppRadius.circle),
                        ),
                        child: Text(
                          category.label,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.caption,
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? AppColors.onAccent
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.l),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: sounds.length,
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 190,
                  mainAxisSpacing: AppSpacing.m,
                  crossAxisSpacing: AppSpacing.m,
                  childAspectRatio: 1.12,
                ),
                itemBuilder: (context, i) {
                  final sound = sounds[i];
                  final locked = !sound.isFree && !isPremium;
                  return _SoundCard(
                    sound: sound,
                    locked: locked,
                    playing: state.isPlaying && state.sound?.id == sound.id,
                    onTap: () {
                      if (locked) {
                        _showUpgrade();
                        return;
                      }
                      ref.read(ambientProvider.notifier).toggle(sound);
                    },
                  );
                },
              ),
            ],
          ),
        ),
        if (state.sound != null)
          if (state.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.l,
                0,
                AppSpacing.l,
                AppSpacing.s,
              ),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  state.error!,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
        if (state.sound != null)
          _NowPlayingBar(
            state: state,
            onToggle: () {
              final notifier = ref.read(ambientProvider.notifier);
              state.isPlaying ? notifier.pause() : notifier.resume();
            },
            onStop: () => ref.read(ambientProvider.notifier).stop(),
            onSleepTimer: (minutes) =>
                ref.read(ambientProvider.notifier).setSleepTimer(minutes),
          ),
      ],
    );
  }

  void _showUpgrade() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Premium+ unlocks the full ambient library.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}

class _PremiumBanner extends StatelessWidget {
  const _PremiumBanner({required this.isPremium});

  final bool isPremium;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.m),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.l),
        border: Border.all(
          color: isPremium ? AppColors.amberLine : AppColors.border,
        ),
      ),
      child: Row(
        children: [
          Icon(
            isPremium
                ? Icons.workspace_premium_rounded
                : Icons.lock_outline_rounded,
            size: 20,
            color: isPremium ? AppColors.amber : AppColors.textTertiary,
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: Text(
              isPremium
                  ? 'Premium+ active — the whole library is unlocked.'
                  : 'Free listeners get a starter set. Premium+ unlocks all '
                        '${ambientSounds.length} sounds.',
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                height: 1.35,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SoundCard extends StatelessWidget {
  const _SoundCard({
    required this.sound,
    required this.locked,
    required this.playing,
    required this.onTap,
  });

  final AmbientSound sound;
  final bool locked;
  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.m),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
          border: Border.all(
            color: playing ? AppColors.amber : AppColors.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: playing
                        ? AppColors.amberSoft
                        : AppColors.surfaceSubtle,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    sound.icon,
                    size: 19,
                    color: playing ? AppColors.amber : AppColors.textSecondary,
                  ),
                ),
                const Spacer(),
                Icon(
                  locked
                      ? Icons.lock_rounded
                      : (playing
                            ? Icons.volume_up_rounded
                            : Icons.play_arrow_rounded),
                  size: 18,
                  color: locked
                      ? AppColors.textTertiary
                      : (playing ? AppColors.amber : AppColors.textSecondary),
                ),
              ],
            ),
            const Spacer(),
            Text(
              sound.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
                height: 1.2,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${sound.category.label} · ${sound.minutes} min',
              style: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NowPlayingBar extends StatelessWidget {
  const _NowPlayingBar({
    required this.state,
    required this.onToggle,
    required this.onStop,
    required this.onSleepTimer,
  });

  final AmbientState state;
  final VoidCallback onToggle;
  final VoidCallback onStop;
  final ValueChanged<int?> onSleepTimer;

  @override
  Widget build(BuildContext context) {
    final sound = state.sound!;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        AppSpacing.m,
        AppSpacing.l,
        AppSpacing.m,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(sound.icon, size: 20, color: AppColors.amber),
                const SizedBox(width: AppSpacing.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sound.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.body,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (state.sleepRemaining != null)
                        Text(
                          'Stops in ${_format(state.sleepRemaining!)}',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.meta,
                            color: AppColors.textTertiary,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onToggle,
                  icon: Icon(
                    state.isPlaying
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_fill_rounded,
                    size: 34,
                    color: AppColors.amber,
                  ),
                ),
                IconButton(
                  onPressed: onStop,
                  tooltip: 'Stop',
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s),
            Row(
              children: [
                const Icon(
                  Icons.bedtime_outlined,
                  size: 15,
                  color: AppColors.textTertiary,
                ),
                const SizedBox(width: AppSpacing.s),
                for (final minutes in ambientSleepPresets)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.s),
                    child: GestureDetector(
                      onTap: () => onSleepTimer(
                        state.sleepMinutes == minutes ? null : minutes,
                      ),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.s,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: state.sleepMinutes == minutes
                              ? AppColors.amberSoft
                              : AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(AppRadius.s),
                        ),
                        child: Text(
                          '${minutes}m',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.meta,
                            fontWeight: FontWeight.w700,
                            color: state.sleepMinutes == minutes
                                ? AppColors.amber
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                const Spacer(),
                if (state.error != null)
                  Text(
                    state.error!,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      color: AppColors.coral,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _format(Duration d) {
  final minutes = d.inMinutes;
  final seconds = d.inSeconds % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}
