import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../subscription/subscription_provider.dart';
import 'audiobook_data.dart';

/// Audiobooks browse grid (Podbean 2025 §2 / §25).
///
/// Reached from the Discover `Audiobooks` filter chip. Rendered body-only by
/// the router inside a [DetailScaffold].
class AudiobooksPage extends ConsumerStatefulWidget {
  const AudiobooksPage({super.key});

  @override
  ConsumerState<AudiobooksPage> createState() => _AudiobooksPageState();
}

class _AudiobooksPageState extends ConsumerState<AudiobooksPage> {
  AudiobookGenre _genre = AudiobookGenre.all;

  @override
  Widget build(BuildContext context) {
    final isPremium = ref.watch(premiumSubscriberProvider).value ?? false;
    final books = _genre == AudiobookGenre.all
        ? audiobooks
        : audiobooks.where((b) => b.genre == _genre).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.l,
            AppSpacing.l,
            AppSpacing.l,
            AppSpacing.s,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${books.length} title${books.length == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: AppColors.textTertiary,
                  ),
                ),
              ),
              if (isPremium)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.amberSoft,
                    borderRadius: BorderRadius.circular(AppRadius.s),
                  ),
                  child: const Text(
                    'PREMIUM+',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w800,
                      letterSpacing: AppTypography.trackingWide,
                      color: AppColors.amber,
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
            itemCount: AudiobookGenre.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
            itemBuilder: (context, i) {
              final genre = AudiobookGenre.values[i];
              final selected = genre == _genre;
              return GestureDetector(
                onTap: () => setState(() => _genre = genre),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.m,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? AppColors.amber : AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(AppRadius.circle),
                  ),
                  child: Text(
                    genre.label,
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
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.l,
              AppSpacing.l,
              AppSpacing.l,
              AppSpacing.l,
            ),
            itemCount: books.length,
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisSpacing: AppSpacing.l,
              crossAxisSpacing: AppSpacing.l,
              childAspectRatio: 0.62,
            ),
            itemBuilder: (context, i) => _AudiobookCard(
              book: books[i],
              locked: !books[i].isFree && !isPremium,
            ),
          ),
        ),
      ],
    );
  }
}

/// Vertical book-cover tile: generated cover, title, author, runtime.
class _AudiobookCard extends StatelessWidget {
  const _AudiobookCard({required this.book, required this.locked});

  final Audiobook book;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push(
        AppRoutes.audiobookDetail.replaceFirst(':id', book.id),
      ),
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: AudiobookCover(book: book, locked: locked)),
          const SizedBox(height: AppSpacing.s),
          Text(
            book.title,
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
          const SizedBox(height: 2),
          Text(
            book.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              const Icon(Icons.star_rounded,
                  size: 12, color: AppColors.amber),
              const SizedBox(width: 3),
              Text(
                book.rating.toStringAsFixed(1),
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              Text(
                formatAudiobookLength(book.length),
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Generated book cover: hue-derived gradient, initials, series badge and a
/// premium lock. Avoids remote art so the section works offline.
class AudiobookCover extends StatelessWidget {
  const AudiobookCover({
    super.key,
    required this.book,
    this.locked = false,
    this.radius = AppRadius.m,
  });

  final Audiobook book;
  final bool locked;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final base = HSLColor.fromAHSL(
      1,
      book.coverHue,
      0.42,
      0.34,
    ).toColor();
    final light = HSLColor.fromAHSL(
      1,
      (book.coverHue + 28) % 360,
      0.5,
      0.46,
    ).toColor();

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [light, base],
              ),
            ),
          ),
          // Spine highlight, so the tile reads as a book rather than a card.
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 6,
              color: Colors.black.withValues(alpha: 0.18),
            ),
          ),
          Center(
            child: Text(
              book.coverInitials,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
                color: Colors.white.withValues(alpha: 0.88),
              ),
            ),
          ),
          if (book.series != null)
            Positioned(
              left: 8,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  book.series!,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          if (locked)
            Positioned(
              right: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.lock_rounded,
                  size: 12,
                  color: AppColors.amber,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
