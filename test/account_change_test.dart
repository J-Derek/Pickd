import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/app.dart';

void main() {
  // Runs the rule the way the app's auth listener feeds it, one event at a time.
  List<bool> run(List<({String? id, bool anon})> events) {
    final out = <bool>[];
    var heard = false;
    var seenUser = false;
    String? owner;
    for (final e in events) {
      out.add(accountChanged(
        firstEvent: !heard,
        seenUser: seenUser,
        before: owner,
        after: e.id,
        afterAnonymous: e.anon,
      ));
      heard = true;
      seenUser = seenUser || e.id != null;
      owner = e.id;
    }
    return out;
  }

  test('the start-up session never resets the deck', () {
    expect(run([(id: 'real', anon: false)]), [false]);
    expect(run([(id: 'guest', anon: true)]), [false]);
  });

  test('a real sign-in after an offline start resets the deck', () {
    // Start-up with no user, then a real account signs in.
    expect(run([(id: null, anon: false), (id: 'real', anon: false)]),
        [false, true]);
  });

  test('a guest session arriving late keeps the deck', () {
    expect(run([(id: null, anon: false), (id: 'guest', anon: true)]),
        [false, false]);
  });

  test('switching to another account resets, the same id does not', () {
    expect(
      run([
        (id: 'a', anon: false),
        (id: 'a', anon: false),
        (id: 'b', anon: false),
      ]),
      [false, false, true],
    );
  });

  test('signing out after a session resets the deck', () {
    expect(run([(id: 'a', anon: false), (id: null, anon: false)]),
        [false, true]);
  });

  test('a sign-in that is the first change resets, a late guest does not', () {
    bool first(String id, {required bool anon}) => accountChanged(
          firstEvent: false,
          seenUser: false,
          before: null,
          after: id,
          afterAnonymous: anon,
        );
    expect(first('real', anon: false), true);
    expect(first('guest', anon: true), false);
  });
}
