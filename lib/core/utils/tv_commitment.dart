import '../models/media_item.dart';

/// Estimated viewing commitment and cancellation status for a TV series.
class TvCommitmentInfo {
  final String label;
  final String detail;
  final bool isWarning;

  const TvCommitmentInfo({
    required this.label,
    required this.detail,
    this.isWarning = false,
  });
}

/// Returns a commitment summary for a TV series, or null for movies and
/// series missing episode counts.
TvCommitmentInfo? tvCommitmentFor(MediaItem item) {
  if (!item.isTv) return null;
  final episodes = item.numberOfEpisodes ?? 0;
  if (episodes <= 0) return null;

  final runtimes = item.episodeRunTime ?? const <int>[];
  final avgMin = runtimes.isEmpty
      ? 42
      : (runtimes.reduce((a, b) => a + b) / runtimes.length).round();
  final totalHours = ((episodes * avgMin) / 60).round().clamp(1, 9999);
  final statusLower = (item.status ?? '').toLowerCase();

  if (statusLower.contains('canceled') || statusLower.contains('cancelled')) {
    return TvCommitmentInfo(
      label: 'Heads up: Canceled',
      detail: '$episodes eps · ~${totalHours}h total',
      isWarning: true,
    );
  }

  final label = totalHours <= 8
      ? 'Weekend binge'
      : totalHours <= 24
          ? 'Short run'
          : 'Long haul';
  final statusTag = statusLower.contains('ended')
      ? 'Ended'
      : statusLower.contains('returning')
          ? 'Returning'
          : null;

  return TvCommitmentInfo(
    label: label,
    detail: [
      '~${totalHours}h total',
      '$episodes eps',
      if (statusTag != null) statusTag,
    ].join(' · '),
  );
}
