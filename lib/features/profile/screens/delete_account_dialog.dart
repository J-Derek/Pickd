import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_theme.dart';
import '../services/account_deletion.dart';

/// Says what goes and asks for the word DELETE. Stays open while it works, and
/// shows a failure in place so it can be tried again.
class DeleteAccountDialog extends StatefulWidget {
  final bool isGuest;

  const DeleteAccountDialog({super.key, required this.isGuest});

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _word = TextEditingController();
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final app = ProviderScope.containerOf(context, listen: false);
    final router = GoRouter.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _failed = false;
    });
    if (!await deleteAccount(app)) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
      return;
    }
    navigator.pop();
    // Not '/': the start screen signs in a new anonymous user at once.
    router.go('/onboarding/mood');
  }

  @override
  Widget build(BuildContext context) {
    final ready = !_busy && _word.text.trim() == 'DELETE';
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(widget.isGuest ? 'Delete my data' : 'Delete my account'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.isGuest ? 'This deletes' : 'This deletes your account, and with it'} '
              'your watchlist, watched titles, ratings, swipes, favorites and '
              'searches, on Pickd\'s server and on this phone. You cannot undo '
              'it.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _word,
              enabled: !_busy,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              // Shrinks to fit a narrow dialog rather than being cut.
              decoration: const InputDecoration(
                  label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Type DELETE to confirm'))),
              onChanged: (_) => setState(() {}),
            ),
            if (_failed) ...[
              const SizedBox(height: 12),
              Text(
                'Could not delete. Nothing on this phone was cleared. Check '
                'your connection and try again.',
                style: AppTheme.text(13, color: AppTheme.love),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppTheme.error),
            onPressed: ready ? _delete : null,
            child: Text(_busy ? 'Deleting…' : 'Delete'),
          ),
        ],
      ),
    );
  }
}
