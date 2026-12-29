import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapotech/features/puskesmas/dlc/vitascale/data/vitascale_repository.dart';
import 'package:mapotech/shared/widgets/common_pagination.dart';

void main() {
  group('ReusablePagination Tests', () {
    testWidgets('Defaults to [10, 25, 50, 100] row options and clamps safe page', (
      tester,
    ) async {
      int? lastPage;
      int? lastSize;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReusablePagination(
              totalItems: 120,
              itemsPerPage: 10,
              currentPage: 1,
              onPageChanged: (p) => lastPage = p,
              onItemsPerPageChanged: (v) => lastSize = v,
              textColor: Colors.black,
              subtitleColor: Colors.grey,
              borderColor: Colors.grey.shade300,
              inputBg: Colors.white,
              activeColor: Colors.teal,
            ),
          ),
        ),
      );

      expect(find.text('Menampilkan 1 hingga 10 dari 120 data'), findsOneWidget);
      expect(find.text('1 / 12'), findsOneWidget);

      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();

      expect(find.text('10'), findsWidgets);
      expect(find.text('25'), findsOneWidget);
      expect(find.text('50'), findsOneWidget);
      expect(find.text('100'), findsOneWidget);

      await tester.tap(find.text('25').last);
      await tester.pumpAndSettle();
      expect(lastSize, 25);

      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pump();
      expect(lastPage, 2);
    });
  });

  group('VitaScaleRepository Pagination Tests', () {
    test('Slices offline fallback pool across pages accurately', () async {
      final repo = VitaScaleRepository(client: null);
      final page1 = await repo.fetchChildrenPage(page: 1, pageSize: 10);
      final page2 = await repo.fetchChildrenPage(page: 2, pageSize: 10);

      expect(page1.items.length, 10);
      expect(page1.totalCount, greaterThan(10));
      expect(page1.totalCount, page2.totalCount);
      expect(page2.items.length, page1.totalCount - 10);
    });
  });
}
