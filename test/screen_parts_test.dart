import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/ui/screen_parts.dart';

void main() {
  test('page trail returns to exact earlier cursor and resets on new search', () {
    final trail = PageTrail();
    trail.loaded(0);
    trail.loaded(15);
    trail.loaded(30);
    expect(trail.number, 3);
    expect(trail.previous, 15);
    trail.loaded(15, back: true);
    expect(trail.number, 2);
    expect(trail.previous, 0);
    trail.loaded(0, back: true);
    expect(trail.number, 1);
    expect(trail.previous, isNull);
    trail.loaded(40);
    trail.loaded(0);
    expect(trail.number, 1);
    expect(trail.previous, isNull);
  });

  testWidgets('notice retry and empty action are functional', (tester) async {
    var retries = 0, actions = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [
      ScreenNotice('تعذر الاتصال', error: true, actionLabel: 'إعادة المحاولة', onAction: () => retries++),
      ScreenEmpty('لا توجد متاجر', actionLabel: 'بحث', onAction: () => actions++),
    ]))));
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.tap(find.text('بحث'));
    expect(retries, 1);
    expect(actions, 1);
  });
}
