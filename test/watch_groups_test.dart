import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/features/detail/screens/movie_detail_screen.dart';

/// "Name: shop, shop" per group, so the lists compare by value.
List<String> _lines(Map<String, List<String>> providers) => [
      for (final (name, shops) in watchGroups(providers))
        '$name: ${shops.join(', ')}',
    ];

void main() {
  test('Rent and Buy with the same shops become one group', () {
    expect(
      _lines({
        'flatrate': ['Netflix'],
        'rent': ['Apple TV', 'Google Play'],
        'buy': ['Google Play', 'Apple TV'],
      }),
      ['Stream: Netflix', 'Rent or buy: Apple TV, Google Play'],
    );
  });

  test('Rent and Buy with different shops stay apart', () {
    expect(
      _lines({
        'rent': ['Apple TV'],
        'buy': ['Google Play'],
      }),
      ['Rent: Apple TV', 'Buy: Google Play'],
    );
  });
}
