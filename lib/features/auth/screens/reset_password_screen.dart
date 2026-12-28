import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/widgets/clearable_text_field.dart';
import '../../../core/widgets/custom_snackbar.dart';

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final newPwd = _newPasswordController.text.trim();
    final confirmPwd = _confirmPasswordController.text.trim();

    if (newPwd.isEmpty || confirmPwd.isEmpty) {
      setState(() => _errorMessage = 'Fill in both fields.');
      return;
    }
    if (newPwd.length < 6) {
      setState(() => _errorMessage = 'Use at least 6 characters.');
      return;
    }
    if (newPwd != confirmPwd) {
      setState(() => _errorMessage = 'The passwords do not match.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref.read(authServiceProvider).updatePassword(newPwd);

      if (mounted) {
        showCustomSnackBar(
          context,
          message: 'Password changed',
          isSuccess: true,
        );
        context.go('/swipe');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Could not change the password. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(LucideIcons.chevronLeft, size: 26),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/swipe'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
              AppTheme.gutter, 8, AppTheme.gutter, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Choose a new password', style: AppTheme.title(50)),
              const SizedBox(height: 28),
              if (_errorMessage != null) ...[
                FormError(_errorMessage!),
                const SizedBox(height: 12),
              ],
              PasswordField(
                controller: _newPasswordController,
                label: 'New password',
                isNew: true,
              ),
              const SizedBox(height: 12),
              PasswordField(
                controller: _confirmPasswordController,
                label: 'New password again',
                isNew: true,
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 20),
              BusyButton(
                label: 'Change password',
                busy: _isLoading,
                onPressed: _submit,
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => context.go('/swipe'),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
