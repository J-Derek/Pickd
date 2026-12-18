import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:open_mail_app/open_mail_app.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/widgets/custom_snackbar.dart';
import '../../../core/widgets/clearable_text_field.dart';
import '../services/migration_service.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  // Every way in says "Create free account".
  bool _isSignUp = true;
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String _friendlyAuthError(dynamic e) {
    final msg = e.toString().toLowerCase();
    if (msg.contains('invalid login credentials') || msg.contains('invalid_credentials')) {
      return 'Incorrect email or password. Please try again.';
    }
    if (msg.contains('email not confirmed')) {
      return 'Please verify your email before signing in. Check your inbox.';
    }
    if (msg.contains('user not found') || msg.contains('no user found')) {
      return 'No account found with that email. Try creating an account.';
    }
    if (msg.contains('email rate limit') || msg.contains('rate limit')) {
      return 'Too many attempts. Please wait a moment and try again.';
    }
    if (msg.contains('weak password') || msg.contains('password should be')) {
      return 'Password is too weak. Use at least 6 characters.';
    }
    if (msg.contains('already registered') || msg.contains('user already exists')) {
      return 'An account with this email already exists. Try signing in instead.';
    }
    if (msg.contains('network') || msg.contains('socket') || msg.contains('connection')) {
      return 'Connection error. Please check your internet and try again.';
    }
    return 'Authentication error. Please check your details and try again.';
  }

  Future<void> _openEmailApp() async {
    final result = await OpenMailApp.openMailApp();
    
    if (!result.didOpen && !result.canOpen) {
      if (mounted) {
        showCustomSnackBar(
          context,
          message: 'No mail apps installed',
          isError: true,
        );
      }
    } else if (!result.didOpen && result.canOpen) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (_) => MailAppPickerDialog(
            mailApps: result.options,
          ),
        );
      }
    }
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Fill in every field.');
      return;
    }

    if (_isSignUp && password != _confirmPasswordController.text.trim()) {
      setState(() => _error = 'The passwords do not match.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = ref.read(authServiceProvider);
      if (_isSignUp) {
        final response = await authService.signUp(email, password);
        final needsConfirmation = response.session == null || response.user?.newEmail != null;
        if (needsConfirmation) {
          if (mounted) {
            showCustomSnackBar(
              context,
              message: 'Check your inbox to confirm your email.',
              isSuccess: true,
              duration: const Duration(seconds: 8),
              action: SnackBarAction(
                label: 'Open Email',
                onPressed: _openEmailApp,
              ),
            );
            setState(() => _isSignUp = false);
            return;
          }
        }
      } else {
        await authService.signInWithEmailPassword(email, password);
        
        // Ask to perform migration of local data to Supabase on Sign In if local data exists
        if (mounted) {
          final history = HiveService.getSwipeHistoryList();
          final profile = HiveService.getProfile();
          final hasLocalData = history.isNotEmpty ||
              profile.tasteSeedMovieIds.isNotEmpty ||
              profile.tasteSeedTvIds.isNotEmpty;

          if (hasLocalData) {
            final shouldSync = await showDialog<bool>(
              context: context,
              barrierDismissible: false,
              builder: (ctx) => AlertDialog(
                title: const Text('Add your guest picks?'),
                content: const Text(
                  'This phone has swipes and a watchlist from before you signed in. Add them to your account?',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text('Not now'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('Add them'),
                  ),
                ],
              ),
            );

            if (shouldSync == true) {
              await ref.read(migrationServiceProvider).migrateGuestDataToSupabase();
            }
          }
        }
      }

      if (mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/');
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = _friendlyAuthError(e));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleForgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _error = 'Type your email first, then tap Forgot password.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      await ref.read(authServiceProvider).resetPasswordForEmail(email);
      if (mounted) {
        showCustomSnackBar(
          context,
          message: 'Password reset email sent to $email',
          isSuccess: true,
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: 'Open Email',
            onPressed: _openEmailApp,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = _friendlyAuthError(e));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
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
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(_isSignUp ? 'Create your account' : 'Welcome back',
                    style: AppTheme.title(50)),
                const SizedBox(height: 8),
                Text(
                  _isSignUp
                      ? 'Free, and your watchlist follows you to any phone.'
                      : 'Sign in to get your watchlist back.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 28),
                if (_error != null) ...[
                  FormError(_error!),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  autocorrect: false,
                  style: Theme.of(context).textTheme.titleMedium,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                PasswordField(
                  controller: _passwordController,
                  label: 'Password',
                  isNew: _isSignUp,
                  onSubmitted: _isSignUp ? null : (_) => _submit(),
                ),
                if (_isSignUp) ...[
                  const SizedBox(height: 12),
                  PasswordField(
                    controller: _confirmPasswordController,
                    label: 'Password again',
                    isNew: true,
                    onSubmitted: (_) => _submit(),
                  ),
                ] else
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _isLoading ? null : _handleForgotPassword,
                      child: const Text('Forgot password?'),
                    ),
                  ),
                const SizedBox(height: 20),
                BusyButton(
                  label: _isSignUp ? 'Create account' : 'Sign in',
                  busy: _isLoading,
                  onPressed: _submit,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => setState(() {
                    _isSignUp = !_isSignUp;
                    _error = null;
                  }),
                  child: Text(
                    _isSignUp
                        ? 'Already have an account? Sign in'
                        : 'New here? Create an account',
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
