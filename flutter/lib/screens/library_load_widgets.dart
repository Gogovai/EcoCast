import '../core/widgets/skeleton.dart';

import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

class LibraryLoadingWidget extends StatelessWidget {
  final String label;

  const LibraryLoadingWidget({super.key, required this.label});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
    child: Row(
      children: [
        const SizedBox(
          width: 18,
          height: 18,
          child: SkeletonBusy(),
        ),
        const SizedBox(width: 12),
        Text(
          'Loading $label…',
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
      ],
    ),
  );
}

class LibraryLoadErrorWidget extends StatelessWidget {
  final String label;
  final VoidCallback onRetry;

  const LibraryLoadErrorWidget({
    super.key,
    required this.label,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
    child: Row(
      children: [
        Expanded(
          child: Text(
            '$label could not be loaded. Check your connection and try again.',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}
