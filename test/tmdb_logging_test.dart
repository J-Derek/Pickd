import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/services/tmdb_service.dart';

void main() {
  test('the TMDB client never logs request headers, which hold the token', () {
    final logs = TmdbService.client.interceptors.whereType<LogInterceptor>();
    expect(logs.where((log) => log.requestHeader), isEmpty);
  });
}
