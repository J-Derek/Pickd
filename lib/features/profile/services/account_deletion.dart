import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/user_profile_details_provider.dart';
import '../../../core/services/discovery_service.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/services/supabase_db_service.dart';
import '../../onboarding/providers/onboarding_provider.dart';
import '../../swipe/providers/swipe_provider.dart';
import '../../watchlist/providers/watched_vault_provider.dart';
import '../../watchlist/providers/watchlist_provider.dart';

/// Deletes the account on the server, then everything on this phone. False
/// means the server did not confirm it, and nothing here was touched.
///
/// Takes the app's container: signing out rebuilds the screen that asked.
Future<bool> deleteAccount(ProviderContainer app) async {
  final auth = app.read(authServiceProvider);
  // A guest who never reached the server has nothing there.
  if (auth.hasServerUser) {
    try {
      await app
          .read(supabaseDbServiceProvider)
          .deleteMyAccount()
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('Supabase delete error: $e');
      return false;
    }
  }
  await HiveService.deleteAllData();
  await auth.signOutThisPhone();
  DiscoveryService.clearCache();
  app
    ..invalidate(swipeDeckProvider)
    ..invalidate(watchlistProvider)
    ..invalidate(watchedVaultProvider)
    ..invalidate(onboardingProvider)
    ..invalidate(userProfileDetailsProvider);
  return true;
}
