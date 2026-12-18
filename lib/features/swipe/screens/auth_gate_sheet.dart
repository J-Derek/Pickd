import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/services/hive_service.dart';

/// Account prompt shown after five swipes. Guests can dismiss it.
class AuthGateSheet extends StatefulWidget {
  const AuthGateSheet({super.key});

  @override
  State<AuthGateSheet> createState() => _AuthGateSheetState();
}

class _AuthGateSheetState extends State<AuthGateSheet> {
  bool _dontShowAgain = false;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding:
            const EdgeInsets.fromLTRB(AppTheme.gutter, 4, AppTheme.gutter, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Keep your watchlist safe', style: AppTheme.title(42)),
            const SizedBox(height: 8),
            Text(
              'A free account syncs your picks and favorites to any phone.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                context.push('/auth');
              },
              child: const Text('Create free account'),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Keep swiping as a guest'),
            ),
            CheckboxListTile(
              value: _dontShowAgain,
              onChanged: (value) {
                setState(() => _dontShowAgain = value ?? false);
                final profile = HiveService.getProfile();
                profile.suppressAuthGate = _dontShowAgain;
                HiveService.saveProfile(profile);
              },
              title: Text("Don't show this again",
                  style: AppTheme.text(16, color: AppTheme.textSecondary)),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
          ],
        ),
      ),
    );
  }
}
