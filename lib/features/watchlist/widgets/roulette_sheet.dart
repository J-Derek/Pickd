import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/media_meta.dart';
import '../../../core/widgets/poster.dart';

/// Picks a random item from [pool], avoiding [exclude] when at least two
/// items are available.
MediaItem pickRouletteItem(
  List<MediaItem> pool, {
  MediaItem? exclude,
  Random? random,
}) {
  final rng = random ?? Random();
  if (pool.length <= 1 || exclude == null) {
    return pool[rng.nextInt(pool.length)];
  }
  final candidates =
      pool.where((item) => item.mediaKey != exclude.mediaKey).toList();
  if (candidates.isEmpty) return pool[rng.nextInt(pool.length)];
  return candidates[rng.nextInt(candidates.length)];
}

/// Bottom sheet that picks one title from the user's watchlist with a short
/// haptic shuffle and a strict 1-reroll cap.
class RouletteSheet extends StatefulWidget {
  final List<MediaItem> items;

  const RouletteSheet({super.key, required this.items});

  @override
  State<RouletteSheet> createState() => _RouletteSheetState();
}

class _RouletteSheetState extends State<RouletteSheet> {
  static const _maxRerolls = 1;
  static const _shuffleTicks = 6;

  final _rng = Random();
  Timer? _timer;
  late MediaItem _current = pickRouletteItem(widget.items, random: _rng);
  bool _shuffling = false;
  int _rerollsLeft = _maxRerolls;

  @override
  void initState() {
    super.initState();
    _startShuffle(exclude: null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startShuffle({required MediaItem? exclude}) {
    _timer?.cancel();
    setState(() => _shuffling = true);
    var tick = 0;
    _timer = Timer.periodic(const Duration(milliseconds: 65), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      tick++;
      HapticFeedback.selectionClick();
      final isFinal = tick >= _shuffleTicks;
      setState(() {
        _current = pickRouletteItem(
          widget.items,
          exclude: isFinal ? exclude : null,
          random: _rng,
        );
        if (isFinal) _shuffling = false;
      });
      if (isFinal) timer.cancel();
    });
  }

  void _reroll() {
    if (_shuffling || _rerollsLeft <= 0) return;
    final previous = _current;
    setState(() => _rerollsLeft--);
    _startShuffle(exclude: previous);
  }

  void _openDetails() {
    final pick = _current;
    Navigator.of(context).pop();
    context.push('/movie/${pick.id}', extra: pick);
  }

  @override
  Widget build(BuildContext context) {
    final canReroll = !_shuffling && _rerollsLeft > 0;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppTheme.gutter, 4, AppTheme.gutter, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('PICK FOR TONIGHT', style: AppTheme.kicker(AppTheme.pick)),
            const SizedBox(height: 4),
            Text(
              _shuffling ? 'Shuffling your list...' : 'Watch this one',
              style: AppTheme.title(32),
            ),
            const SizedBox(height: 16),
            CinemaSurface(
              topSheen: true,
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  SizedBox(
                    width: 82,
                    child: Poster(
                      _current,
                      radius: AppTheme.radiusSmall,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _current.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.title(24),
                        ),
                        const SizedBox(height: 6),
                        MediaMeta(_current),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _shuffling ? null : _openDetails,
              icon: const Icon(LucideIcons.play, size: 16),
              label: const Text('Open details'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: canReroll ? _reroll : null,
              icon: const Icon(LucideIcons.shuffle, size: 16),
              label: Text(
                _rerollsLeft > 0
                    ? 'Reroll ($_rerollsLeft left)'
                    : 'Final pick for tonight',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
