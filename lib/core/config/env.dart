// Environment configuration - API keys loaded via --dart-define
class Env {
  static const tmdbReadAccessToken = String.fromEnvironment(
    'TMDB_TOKEN',
    defaultValue: '',
  );

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  /// Optional. Without it the details page leaves out the outside scores.
  static const omdbApiKey = String.fromEnvironment(
    'OMDB_API_KEY',
    defaultValue: '',
  );

  /// Optional. Without it no crash reports are sent.
  static const sentryDsn = String.fromEnvironment(
    'SENTRY_DSN',
    defaultValue: '',
  );

  /// Optional. The invite site's host, without https://. Without it an invite
  /// holds the code only. The Android build reads the same value.
  static const inviteHost = String.fromEnvironment(
    'INVITE_HOST',
    defaultValue: '',
  );

  static const tmdbBaseUrl = 'https://api.themoviedb.org/3';
  static const tmdbImageBaseW185 = 'https://image.tmdb.org/t/p/w185';
  static const tmdbImageBaseW342 = 'https://image.tmdb.org/t/p/w342';
  static const tmdbImageBaseW500 = 'https://image.tmdb.org/t/p/w500';
  static const tmdbImageBaseOriginal = 'https://image.tmdb.org/t/p/original';

  // Hidden gem thresholds (from CONTEXT.md)
  static const hiddenGemMaxPopularity = 30.0;
  static const hiddenGemMaxYear = 2020;
  static const hiddenGemMaxVotes = 2000; // more raters than this is no secret
}
