import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Full-screen or section loading indicator with optional message.
class LoadingOverlay extends StatelessWidget {
  final String? message;
  final bool translucent;

  const LoadingOverlay({
    super.key,
    this.message,
    this.translucent = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: translucent
          ? Colors.black.withOpacity(0.25)
          : Theme.of(context).scaffoldBackgroundColor,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 40,
            height: 40,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: AppColors.teal,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 16),
            Text(
              message!,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// Compact inline loading indicator.
class InlineLoader extends StatelessWidget {
  final double size;
  const InlineLoader({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: const CircularProgressIndicator(
        strokeWidth: 2.5,
        color: AppColors.teal,
      ),
    );
  }
}
