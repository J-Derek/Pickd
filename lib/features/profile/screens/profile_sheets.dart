import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/providers/user_profile_details_provider.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/services/supabase_db_service.dart';
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/clearable_text_field.dart';
import '../../../core/widgets/custom_snackbar.dart';

class ProfileAvatar extends StatelessWidget {
  final String? url;
  final double radius;

  const ProfileAvatar({super.key, required this.url, required this.radius});

  @override
  Widget build(BuildContext context) {
    final hasUrl = url != null && url!.isNotEmpty;
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppTheme.bgElevated,
      foregroundImage: hasUrl ? NetworkImage(url!) : null,
      onForegroundImageError: hasUrl ? (_, __) {} : null,
      child: Icon(LucideIcons.user,
          size: radius, color: AppTheme.textSecondary),
    );
  }
}

class _Sheet extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _Sheet({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(AppTheme.gutter, 4, AppTheme.gutter,
            MediaQuery.viewInsetsOf(context).bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: AppTheme.title(42)),
            const SizedBox(height: 20),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Name and avatar, saved together.
class EditProfileSheet extends ConsumerStatefulWidget {
  const EditProfileSheet({super.key});

  @override
  ConsumerState<EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends ConsumerState<EditProfileSheet> {
  static const _seeds = [
    'Jack', 'Luna', 'Felix', 'Jasper', 'Max', 'Abby', //
    'Simba', 'Loki', 'Bella', 'Charlie', 'Milo', 'Oliver',
  ];

  late final _details = ref.read(userProfileDetailsProvider).valueOrNull;
  late final _name = TextEditingController(text: _details?.displayName);
  late String? _avatarUrl = _details?.avatarUrl;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final user = ref.read(currentUserProvider);
    if (user == null || user.isAnonymous) return Navigator.of(context).pop();
    setState(() {
      _busy = true;
      _error = null;
    });
    final name = _name.text.trim().isEmpty ? null : _name.text.trim();
    try {
      await ref
          .read(supabaseDbServiceProvider)
          .updateProfileDetails(user.id, name, _avatarUrl);
      if (!mounted) return;
      ref
          .read(userProfileDetailsProvider.notifier)
          .updateLocally(displayName: name, avatarUrl: _avatarUrl);
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not save. Check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Sheet(
      title: 'Edit profile',
      children: [
        TextField(
          controller: _name,
          style: Theme.of(context).textTheme.titleMedium,
          decoration: InputDecoration(
            labelText: 'Username',
            helperText: ref.read(currentUserProvider)?.email,
            errorText: _error,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: 20),
        Text('Avatar', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [for (final seed in _seeds) _avatar(seed)],
        ),
        const SizedBox(height: 28),
        BusyButton(label: 'Save changes', busy: _busy, onPressed: _save),
      ],
    );
  }

  Widget _avatar(String seed) {
    final url =
        'https://api.dicebear.com/7.x/bottts/png?seed=$seed&backgroundColor=1f1f1f';
    final selected = url == _avatarUrl;
    void pick() => setState(() => _avatarUrl = url);
    return Semantics(
      button: true,
      selected: selected,
      label: 'Avatar $seed',
      onTap: pick,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: pick,
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
                width: 3, color: selected ? AppTheme.pick : Colors.transparent),
          ),
          child: ProfileAvatar(url: url, radius: 26),
        ),
      ),
    );
  }
}

class ChangePasswordSheet extends ConsumerStatefulWidget {
  const ChangePasswordSheet({super.key});

  @override
  ConsumerState<ChangePasswordSheet> createState() =>
      _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends ConsumerState<ChangePasswordSheet> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final current = _current.text.trim();
    final next = _new.text.trim();
    final error = current.isEmpty || next.isEmpty || _confirm.text.isEmpty
        ? 'Fill in all three fields.'
        : next.length < 6
            ? 'Use at least 6 characters for the new password.'
            : next != _confirm.text.trim()
                ? 'The new passwords do not match.'
                : null;
    setState(() {
      _error = error;
      _busy = error == null;
    });
    if (error != null) return;

    try {
      final auth = ref.read(authServiceProvider);
      // Signing in again proves the current password.
      await auth.signInWithEmailPassword(
          ref.read(currentUserProvider)!.email!, current);
      await auth.updatePassword(next);
      if (!mounted) return;
      showCustomSnackBar(context, message: 'Password changed', isSuccess: true);
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error =
            'That did not work. Check your current password and connection.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Sheet(
      title: 'Change password',
      children: [
        if (_error != null) ...[
          FormError(_error!),
          const SizedBox(height: 12),
        ],
        PasswordField(controller: _current, label: 'Current password'),
        const SizedBox(height: 12),
        PasswordField(controller: _new, label: 'New password', isNew: true),
        const SizedBox(height: 12),
        PasswordField(
          controller: _confirm,
          label: 'New password again',
          isNew: true,
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 20),
        BusyButton(label: 'Change password', busy: _busy, onPressed: _save),
      ],
    );
  }
}

/// Quick in-app guide covering gestures, controls, and taste tuning.
class HowToUseSheet extends StatelessWidget {
  const HowToUseSheet({super.key});

  static const _items = [
    (
      LucideIcons.bookmark,
      'Save (swipe right)',
      'Adds a title to your Watchlist and tunes future picks toward similar films and shows.',
    ),
    (
      LucideIcons.x,
      'Skip (swipe left)',
      'Moves past a title without saving it.',
    ),
    (
      LucideIcons.eye,
      'Seen it',
      'Moves a title to your Watched list and keeps it out of your deck.',
    ),
    (
      LucideIcons.undo2,
      'Undo',
      'Brings back the last card, also one you tapped Seen it on.',
    ),
    (
      LucideIcons.slidersHorizontal,
      'Moods & filters',
      'Tap Filters at the top of Discover to choose films or TV, your mood, streaming services, older films and more.',
    ),
    (
      LucideIcons.sparkles,
      'Hidden Gems & Reset',
      'Turn on Hidden gems in Filters for lesser-known picks, or use Reset recommendations in Profile whenever you want a fresh start.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return _Sheet(
      title: 'How Pickd works',
      children: [
        Text(
          'Quick guide to swiping, moods, and tuning your deck.',
          style: AppTheme.text(14, color: AppTheme.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 16),
        CinemaSurface(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < _items.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: AppTheme.line),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppTheme.bgElevated,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.line),
                        ),
                        child: Icon(_items[i].$1,
                            size: 18, color: AppTheme.pick),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _items[i].$2,
                              style: AppTheme.text(14, weight: 600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _items[i].$3,
                              style: AppTheme.text(13,
                                  color: AppTheme.textSecondary, height: 1.35),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Got it'),
        ),
      ],
    );
  }
}
