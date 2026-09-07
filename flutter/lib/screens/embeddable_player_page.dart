import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_colors.dart';

class EmbeddablePlayerPage extends StatefulWidget {
  const EmbeddablePlayerPage({super.key});

  @override
  State<EmbeddablePlayerPage> createState() => _EmbeddablePlayerPageState();
}

class _EmbeddablePlayerPageState extends State<EmbeddablePlayerPage> {
  Color _primaryColor = const Color(0xFF6A1B9A);
  Color _backgroundColor = const Color(0xFF121212);
  bool _showArtwork = true;
  bool _showProgress = true;
  String _selectedType = 'single';

  String get _embedCode => '''<iframe
  src="https://ecocast.app/embed?type=$_selectedType&color=${_primaryColor.toARGB32().toRadixString(16).substring(2)}&bg=${_backgroundColor.toARGB32().toRadixString(16).substring(2)}&artwork=$_showArtwork&progress=$_showProgress"
  width="100%"
  height="120"
  frameborder="0"
  style="border-radius: 12px; border: none;"
></iframe>''';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Embeddable Player'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Preview
              Text(
                'Preview',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _backgroundColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        if (_showArtwork)
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: _primaryColor,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.podcasts, color: Colors.white, size: 24),
                          ),
                        if (_showArtwork) const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Episode Title',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                'Podcast Name',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.6),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.play_circle_fill, color: _primaryColor, size: 36),
                      ],
                    ),
                    if (_showProgress) ...[
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: 0.35,
                          backgroundColor: Colors.white.withValues(alpha: 0.1),
                          valueColor: AlwaysStoppedAnimation(_primaryColor),
                          minHeight: 3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 32),
              // Player type
              Text(
                'Player Type',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _buildTypeChip('Single Episode', 'single'),
                  const SizedBox(width: 8),
                  _buildTypeChip('Full Podcast', 'podcast'),
                ],
              ),
              const SizedBox(height: 24),
              // Colors
              Text(
                'Colors',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _buildColorOption('Primary', _primaryColor, (c) => setState(() => _primaryColor = c)),
                  const SizedBox(width: 16),
                  _buildColorOption('Background', _backgroundColor, (c) => setState(() => _backgroundColor = c)),
                ],
              ),
              const SizedBox(height: 24),
              // Options
              SwitchListTile(
                title: const Text('Show Artwork'),
                value: _showArtwork,
                onChanged: (v) => setState(() => _showArtwork = v),
                contentPadding: EdgeInsets.zero,
              ),
              SwitchListTile(
                title: const Text('Show Progress Bar'),
                value: _showProgress,
                onChanged: (v) => setState(() => _showProgress = v),
                contentPadding: EdgeInsets.zero,
              ),
              const SizedBox(height: 24),
              // Embed code
              Text(
                'Embed Code',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  _embedCode,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: AppColors.textSecondary,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _embedCode));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Embed code copied to clipboard'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy Embed Code'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTypeChip(String label, String value) {
    final isSelected = _selectedType == value;
    return GestureDetector(
      onTap: () => setState(() => _selectedType = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.accent : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildColorOption(String label, Color color, ValueChanged<Color> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
        ),
        const SizedBox(height: 4),
        GestureDetector(
          onTap: () {
            // Simple color cycle for demo
            final colors = [
              const Color(0xFF6A1B9A),
              const Color(0xFF1565C0),
              const Color(0xFF2E7D32),
              const Color(0xFFC62828),
              const Color(0xFF121212),
              const Color(0xFFFFFFFF),
            ];
            final idx = colors.indexWhere((c) => c.toARGB32() == color.toARGB32());
            onChanged(colors[(idx + 1) % colors.length]);
          },
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border),
            ),
          ),
        ),
      ],
    );
  }
}
