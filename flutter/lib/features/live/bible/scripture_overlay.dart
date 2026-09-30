import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import 'bible_models.dart';

/// ═══════════════════════════════════════════════════════════════════════
/// Scripture Overlay — displays on-screen during live streams.
///
/// Host sees:  ←  reference  →  ✕  (can navigate verses for the audience)
/// Listener sees: reference only (follows host navigation)
/// ═══════════════════════════════════════════════════════════════════════

class ScriptureOverlay extends StatefulWidget {
  const ScriptureOverlay({
    super.key,
    required this.passage,
    this.isHost = false,
    this.onDismiss,
    this.onPreviousVerse,
    this.onNextVerse,
    this.navLoading = false,
    this.duration = Duration.zero,
  });

  final ScripturePassage passage;
  final bool isHost;
  final VoidCallback? onDismiss;
  final VoidCallback? onPreviousVerse;
  final VoidCallback? onNextVerse;
  final bool navLoading;
  final Duration duration;

  @override
  State<ScriptureOverlay> createState() => _ScriptureOverlayState();
}

class _ScriptureOverlayState extends State<ScriptureOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeIn;
  late Animation<Offset> _slideUp;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _fadeIn = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slideUp = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

    _controller.forward();

    if (widget.duration != Duration.zero) {
      Future.delayed(widget.duration, () {
        if (mounted) _dismiss();
      });
    }
  }

  @override
  void didUpdateWidget(ScriptureOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    // New passage arrived (host navigated) — replay entrance animation.
    if (oldWidget.passage.reference != widget.passage.reference) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _dismiss() {
    // Without a dismiss callback there is nothing to tear down — never fade
    // the card to opacity 0 while state still says it should be visible.
    if (widget.onDismiss == null) return;
    _controller.reverse().then((_) {
      if (mounted) widget.onDismiss?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeIn,
      child: SlideTransition(
        position: _slideUp,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFFE63946).withValues(alpha: 0.3),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.5),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header with nav controls (host) or simple header (listener)
              _buildHeader(),

              const SizedBox(height: 12),

              // ── Scripture text ──────────────────────────────────
              ...widget.passage.verses.map((verse) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${verse.verse} ',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFE63946),
                          ),
                        ),
                        TextSpan(
                          text: verse.text,
                          style: const TextStyle(
                            fontSize: 15,
                            height: 1.6,
                            fontWeight: FontWeight.w400,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),

              // ── Dismiss hint (listener) or spacer (host)
              if (!widget.isHost) ...[
                const SizedBox(height: 8),
                Center(
                  child: GestureDetector(
                    onTap: _dismiss,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Text(
                        'Tap to dismiss',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.textTertiary.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    if (widget.isHost) {
      // Host:  ←  reference  →  ✕
      return Row(
        children: [
          IconButton(
            onPressed: widget.navLoading ? null : widget.onPreviousVerse,
            icon: widget.navLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFFE63946),
                    ),
                  )
                : const Icon(Icons.chevron_left, color: AppColors.textPrimary, size: 24),
            splashRadius: 20,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  widget.passage.reference,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFE63946),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 2),
                Text(
                  widget.passage.version.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: widget.navLoading ? null : widget.onNextVerse,
            icon: widget.navLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFFE63946),
                    ),
                  )
                : const Icon(Icons.chevron_right, color: AppColors.textPrimary, size: 24),
            splashRadius: 20,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: _dismiss,
            child: const Icon(Icons.close, color: AppColors.textTertiary, size: 20),
          ),
        ],
      );
    }

    // Listener: simple header
    return Row(
      children: [
        const Icon(Icons.menu_book, color: Color(0xFFE63946), size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            widget.passage.reference,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFFE63946),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFE63946).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            widget.passage.version.toUpperCase(),
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: Color(0xFFE63946),
            ),
          ),
        ),
      ],
    );
  }
}
