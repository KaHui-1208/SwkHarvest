import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swk_harvest/widgets/filter_panel.dart';

const groups = [
  FilterGroup(key: 'category', title: 'Category', options: [('Fruits', 'Fruits'), ('Spices', 'Spices')]),
  FilterGroup(key: 'rating', title: 'Seller Rating', multi: false, options: [('4.5', '4.5+'), ('4.0', '4.0+')]),
];

Future<FilterValues?> openPanel(WidgetTester tester, FilterValues start, Future<void> Function() actions) async {
  FilterValues? result;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async => result = await showFilterPanel(context, groups: groups, values: start, priceTitle: 'Price'),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await actions();
  await tester.tap(find.text('Apply'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('picking options and applying returns them', (tester) async {
    final r = await openPanel(tester, const FilterValues(), () async {
      await tester.tap(find.text('Fruits'));
      await tester.tap(find.text('Spices'));
      await tester.tap(find.text('4.5+'));
      await tester.tap(find.text('4.0+')); // single choice: replaces 4.5+
      await tester.enterText(find.byType(TextField).first, '5');
      await tester.pump();
    });
    expect(r!.of('category'), {'Fruits', 'Spices'});
    expect(r.of('rating'), {'4.0'});
    expect(r.minPrice, 5);
    expect(r.count, 4);
  });

  testWidgets('Reset clears everything', (tester) async {
    final r = await openPanel(
      tester,
      const FilterValues(selected: {'category': {'Fruits'}}, minPrice: 1),
      () async {
        await tester.tap(find.text('Reset'));
        await tester.pump();
      },
    );
    expect(r!.isEmpty, true);
  });

  test('price range and removing one choice', () {
    const v = FilterValues(selected: {'category': {'Fruits', 'Spices'}}, minPrice: 5, maxPrice: 20);
    expect(v.priceMatches(10), true);
    expect(v.priceMatches(25), false);
    expect(v.priceMatches(null), false);
    expect(v.without('category', 'Fruits').of('category'), {'Spices'});
    expect(v.withoutPrice().priceMatches(99), true);
  });

  testWidgets('sort bar: price toggles between low-to-high and high-to-low', (tester) async {
    var value = 'relevance';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => SortBar(
            value: value,
            onChanged: (v) => setState(() => value = v),
            options: const [('relevance', 'Relevance'), ('latest', 'Latest')],
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Price'));
    await tester.pump();
    expect(value, 'priceAsc');
    await tester.tap(find.text('Price'));
    await tester.pump();
    expect(value, 'priceDesc');
    await tester.tap(find.text('Latest'));
    await tester.pump();
    expect(value, 'latest');
  });
}
