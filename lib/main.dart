import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/env.dart';
import 'core/models/movie_model.dart';
import 'core/models/tv_model.dart';
import 'core/models/user_profile_model.dart';
import 'core/services/crash_reporting.dart';
import 'core/services/hive_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Lock to portrait orientation (non-blocking for desktop support)
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  await startUp(_startServices, _runApp);
}

void _runApp() {
  // Status bar style — dark cinematic
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF09090B),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(
    const ProviderScope(
      child: PickdApp(),
    ),
  );
}

Future<void> _startServices() async {
  if (Env.supabaseUrl.isEmpty || Env.supabaseAnonKey.isEmpty) {
    throw Exception('Missing Supabase credentials in --dart-define. Env.supabaseUrl and Env.supabaseAnonKey must be provided.');
  }

  // Neither needs the other, so the first frame does not wait for them in turn.
  await Future.wait([
    Supabase.initialize(
      url: Env.supabaseUrl,
      anonKey: Env.supabaseAnonKey,
    ),
    _openStorage(),
  ]);
}

Future<void> _openStorage() async {
  await Hive.initFlutter();
  Hive.registerAdapter(MovieModelAdapter());
  Hive.registerAdapter(TvModelAdapter());
  Hive.registerAdapter(UserProfileModelAdapter());
  await HiveService.openBoxes();
}
