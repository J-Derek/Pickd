import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../models/media_item.dart';
import 'poster.dart';

/// A title in a list: poster, name, one line of detail and an optional control.
class MediaRow extends StatelessWidget {
  final MediaItem item;
  final Widget detail;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool compact;

  const MediaRow(
    this.item, {
    super.key,
    required this.detail,
    this.onTap,
    this.trailing,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    // On a narrow phone a smaller poster keeps whole words in the title.
    final narrow = compact && MediaQuery.sizeOf(context).width < 360;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            compact ? 10 : AppTheme.gutter, 8, 8, 8),
        child: Row(
          children: [
            ExcludeSemantics(
                child: SizedBox(width: narrow ? 56 : 72, child: Poster(item))),
            SizedBox(width: narrow ? 12 : 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.title(26),
                  ),
                  const SizedBox(height: 6),
                  detail,
                ],
              ),
            ),
            trailing ??
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(Icons.chevron_right_rounded,
                      color: AppTheme.textMuted),
                ),
          ],
        ),
      ),
    );
  }
}
