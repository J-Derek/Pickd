import 'package:flutter/material.dart';

import '../config/app_theme.dart';

void showCustomSnackBar(
  BuildContext context, {
  required String message,
  bool isError = false,
  bool isSuccess = false,
  Duration duration = const Duration(seconds: 3),
  SnackBarAction? action,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: duration,
        action: action,
        content: Row(
          children: [
            if (isError || isSuccess) ...[
              Icon(
                isError ? Icons.error_outline_rounded : Icons.check_rounded,
                color: isError ? AppTheme.error : AppTheme.pick,
                size: 22,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}
