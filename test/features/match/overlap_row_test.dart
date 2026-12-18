import 'package:clash_of_words/features/match/presentation/widgets/overlap_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpRow(WidgetTester tester, int count) => tester.pumpWidget(
    MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: OverlapRow(
          width: 300,
          itemWidth: 80,
          height: 100,
          children: [
            for (var i = 0; i < count; i++)
              SizedBox(key: ValueKey('item$i'), width: 80, height: 100),
          ],
        ),
      ),
    ),
  );

  testWidgets('cards that fit are placed side by side with a gap', (
    tester,
  ) async {
    await pumpRow(tester, 3);

    final first = tester.getTopLeft(find.byKey(const ValueKey('item0')));
    final second = tester.getTopLeft(find.byKey(const ValueKey('item1')));
    expect(second.dx - first.dx, 88);
  });

  testWidgets('four cards that do not fit overlap and the last one stays '
      'inside the row', (tester) async {
    await pumpRow(tester, 4);

    for (var i = 0; i < 4; i++) {
      final rect = tester.getRect(find.byKey(ValueKey('item$i')));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(300.001));
    }
    final last = tester.getRect(find.byKey(const ValueKey('item3')));
    expect(last.right, closeTo(300, 0.001));
    final third = tester.getRect(find.byKey(const ValueKey('item2')));
    expect(third.overlaps(last), isTrue);
  });

  testWidgets('a single card sits at the left edge', (tester) async {
    await pumpRow(tester, 1);

    expect(tester.getTopLeft(find.byKey(const ValueKey('item0'))).dx, 0);
  });
}
