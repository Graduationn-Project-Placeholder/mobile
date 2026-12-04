import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_colors.dart';

class ProfileAction extends StatelessWidget {
  const ProfileAction({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return IconButton(
      tooltip: l10n.profile,
      onPressed: () => context.push('/profile'),
      icon: const CircleAvatar(
        radius: 16,
        backgroundColor: AppColors.teal,
        child: Icon(Icons.person_outline, size: 20, color: Colors.white),
      ),
    );
  }
}
