import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mapotech/features/puskesmas/dlc/vitascale/data/vitascale_models.dart';
import 'package:mapotech/features/puskesmas/dlc/vitascale/data/vitascale_repository.dart';
import 'package:mapotech/features/puskesmas/dlc/vitascale/data/wilayah_monitoring_models.dart';
import 'package:mapotech/shared/geo_boundary_service.dart';
import 'package:mapotech/shared/widgets/custom_collapsible_card.dart';
import 'package:mapotech/shared/widgets/wilayah_monitoring_panel.dart';

void main() {
  group('Wilayah Stunting Monitoring Aggregation Tests', () {
    test('extractWilayahFromAddress extracts village name cleanly', () {
      expect(
        extractWilayahFromAddress('Dusun Krajan RT 02 / RW 01, Sumber Wringin'),
        'Sumber Wringin',
      );
      expect(
        extractWilayahFromAddress('Desa Sukorejo, Kec. Sumber Wringin'),
        'Sumber Wringin',
      );
      expect(
        extractWilayahFromAddress('Dusun Selatan RT 03/RW 02, Rejoagung'),
        'Rejoagung',
      );
    });

    test('aggregateChildStuntingByWilayah computes exact counts & percentages', () {
      final childA = ChildProfile(
        id: '1',
        name: 'Anak A',
        nik: '111',
        birthDate: DateTime(2024, 1, 1),
        gender: 'L',
        parentName: 'Wali A',
        address: 'Dusun 1, Rejoagung',
        latitude: -7.9698,
        longitude: 113.8990,
      );
      final childB = ChildProfile(
        id: '2',
        name: 'Anak B',
        nik: '222',
        birthDate: DateTime(2024, 2, 1),
        gender: 'P',
        parentName: 'Wali B',
        address: 'Dusun 2, Rejoagung',
        latitude: -7.9690,
        longitude: 113.8980,
      );
      final childC = ChildProfile(
        id: '3',
        name: 'Anak C',
        nik: '333',
        birthDate: DateTime(2024, 3, 1),
        gender: 'L',
        parentName: 'Wali C',
        address: 'Dusun 1, Sukosari',
        latitude: -7.9465,
        longitude: 113.9165,
      );

      final stats = aggregateChildStuntingByWilayah([
        ChildMonitoringItem(
          child: childA,
          wilayah: 'Rejoagung',
          statusStunting: 'Sangat Pendek',
          statusGizi: 'Gizi Kurang',
        ),
        ChildMonitoringItem(
          child: childB,
          wilayah: 'Rejoagung',
          statusStunting: 'Normal',
          statusGizi: 'Gizi Baik',
        ),
        ChildMonitoringItem(
          child: childC,
          wilayah: 'Sukosari',
          statusStunting: 'Normal',
          statusGizi: 'Gizi Baik',
        ),
      ]);

      // Seluruh 6 desa lingkup Puskesmas Sumber Wringin ikut tampil
      expect(stats.length, 6);
      expect(stats.first.wilayah, 'Rejo Agung');
      expect(stats.first.stuntingCount, 1);
      expect(stats.first.totalChildren, 2);
      expect(stats.first.severeStuntingCount, 1);
      expect(stats.first.percentage, closeTo(50.0, 0.01));

      final sukosari = stats.firstWhere(
        (w) => w.wilayah == 'Sukosari Kidul',
      );
      expect(sukosari.stuntingCount, 0);
      expect(sukosari.totalChildren, 1);
      expect(sukosari.percentage, 0.0);

      final sumberGading = stats.firstWhere(
        (w) => w.wilayah == 'Sumber Gading',
      );
      expect(sumberGading.totalChildren, 0);
      expect(sumberGading.percentage, 0.0);
    });

    test('VitaScaleRepository offline monitoring snapshot returns multi-area stats', () async {
      final repo = VitaScaleRepository(client: null);
      final snapshot = await repo.fetchChildrenMonitoringSnapshot();
      expect(snapshot, isNotEmpty);

      final stats = aggregateChildStuntingByWilayah(snapshot);
      expect(stats.length, greaterThanOrEqualTo(6));
      expect(stats.any((w) => w.stuntingCount > 0), isTrue);
      expect(
        stats.where((w) => w.wilayah == 'Sumber Gading').single.totalChildren,
        greaterThan(0),
      );
      expect(
        stats.where((w) => w.wilayah == 'Tegal Jati').single.totalChildren,
        greaterThan(0),
      );

      for (final desa in ['Sumber Wringin', 'Sukorejo', 'Rejoagung', 'Sukosari']) {
        final (cLat, cLng) = villageCenterForWilayah(desa);
        final (pLat, pLng) = coordinatesForWilayah(desa, 'test-seed-1');
        expect(cLat, inInclusiveRange(-8.08, -7.93));
        expect(cLng, inInclusiveRange(113.95, 114.12));
        expect((pLat - cLat).abs() + (pLng - cLng).abs(), greaterThan(0.001));
      }
    });

    test('GeoBoundaryService finds village boundary by normalized name and computes interior midpoint', () {
      final rejoAgungPoly = [
        const LatLng(-8.00, 114.02),
        const LatLng(-8.00, 114.06),
        const LatLng(-8.06, 114.06),
        const LatLng(-8.06, 114.02),
      ];
      final midpoint = GeoBoundaryService.calculateInteriorMidpoint([rejoAgungPoly]);
      expect(midpoint.latitude, inInclusiveRange(-8.045, -8.015));
      expect(midpoint.longitude, inInclusiveRange(114.03, 114.05));

      final villages = [
        RevGeoVillageData(
          district: 'Sumber Wringin',
          village: 'Rejo Agung',
          polygons: [rejoAgungPoly],
          centerPoint: midpoint,
        ),
        const RevGeoVillageData(
          district: 'Sumber Wringin',
          village: 'Sumberwringin',
          polygons: [],
          centerPoint: LatLng(-7.98481, 113.99405),
        ),
      ];

      final foundRejo = GeoBoundaryService.findVillageBoundary(
        villages,
        'Rejoagung',
        preferredDistrict: 'SUMBER WRINGIN',
      );
      expect(foundRejo?.village, 'Rejo Agung');
      expect(foundRejo?.centerPoint, midpoint);

      for (final seed in ['s1', 's2', 's3', 's4', 's5']) {
        final spread = GeoBoundaryService.spreadPointAroundCenter(
          midpoint,
          seed,
          polygons: [rejoAgungPoly],
        );
        expect(
          GeoBoundaryService.isPointInPolygons(spread, [rejoAgungPoly]),
          isTrue,
        );
      }

      final foundSw = GeoBoundaryService.findVillageBoundary(
        villages,
        'Sumber Wringin',
        preferredDistrict: 'SUMBER WRINGIN',
      );
      expect(foundSw?.village, 'Sumberwringin');

      final child = ChildProfile(
        id: '10',
        name: 'Bayi Uji',
        nik: '999',
        birthDate: DateTime(2025, 1, 1),
        gender: 'P',
        parentName: 'Ibu Uji',
        address: 'Dusun Selatan, Rejoagung',
      );
      final stats = aggregateChildStuntingByWilayah(
        [
          ChildMonitoringItem(
            child: child,
            wilayah: 'Rejoagung',
            statusStunting: 'Pendek',
            statusGizi: 'Gizi Kurang',
          ),
        ],
        revGeoVillages: villages,
      );
      final rejoStats = stats.firstWhere((w) => w.wilayah == 'Rejo Agung');
      expect(rejoStats.centerLat, midpoint.latitude);
      expect(rejoStats.centerLng, midpoint.longitude);
    });

    test('filterDistrictVillages exact-matches SUMBER WRINGIN without matching WRINGIN', () {
      const all = [
        RevGeoVillageData(
          district: 'Wringin',
          village: 'Wringin',
          polygons: [],
          centerPoint: LatLng(-7.83, 113.78),
        ),
        RevGeoVillageData(
          district: 'Sumber Wringin',
          village: 'Rejo Agung',
          polygons: [],
          centerPoint: LatLng(-8.02, 114.03),
        ),
        RevGeoVillageData(
          district: 'Sumber Wringin',
          village: 'Sukorejo',
          polygons: [],
          centerPoint: LatLng(-7.95, 114.02),
        ),
      ];

      final filtered = GeoBoundaryService.filterDistrictVillages(
        all,
        'SUMBER WRINGIN',
      );
      expect(filtered.length, 2);
      expect(filtered.any((v) => v.district == 'Wringin'), isFalse);
      expect(
        filtered.every((v) => v.district == 'Sumber Wringin'),
        isTrue,
      );
    });
  });

  group('WilayahMonitoringPanel Collapsible Card Widget Tests', () {
    testWidgets('Collapsed by default and expands to display ratios, percentages, and filter callback', (
      tester,
    ) async {
      String? selected;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CustomCollapsibleCard(
                title: 'Monitoring Stunting & Sebaran Wilayah',
                initiallyExpanded: false,
                previewBadge: const Text('2/5 Stunting (40.0%)'),
                child: WilayahMonitoringPanel(
                  overviewMetrics: const [
                    WilayahOverviewMetric(
                      icon: Icons.groups_rounded,
                      label: 'TOTAL ANAK',
                      value: '5 Anak',
                      color: Colors.black,
                    ),
                  ],
                  areaSummaries: const [
                    WilayahMonitoringSummary(
                      wilayah: 'Rejoagung',
                      affectedCount: 2,
                      totalCount: 5,
                      affectedLabel: 'stunting',
                      totalLabel: 'anak',
                      statusColor: Color(0xFFE74C3C),
                      addressSummary: 'Dusun Selatan RT 03/RW 01, Rejoagung',
                      detailChips: ['Sangat Pendek: 1', 'Pendek: 1'],
                      highlightedNames: ['Kayla', 'Safiya'],
                    ),
                    WilayahMonitoringSummary(
                      wilayah: 'Sukorejo',
                      affectedCount: 1,
                      totalCount: 3,
                      affectedLabel: 'stunting',
                      totalLabel: 'anak',
                      statusColor: Color(0xFFE67E22),
                      addressSummary: 'Dusun Tengah RT 05/RW 02, Sukorejo',
                    ),
                    WilayahMonitoringSummary(
                      wilayah: 'Sumber Gading',
                      affectedCount: 1,
                      totalCount: 4,
                      affectedLabel: 'stunting',
                      totalLabel: 'anak',
                      statusColor: Color(0xFFE67E22),
                      addressSummary: 'Dusun Sumber Tengah, Sumber Gading',
                    ),
                    WilayahMonitoringSummary(
                      wilayah: 'Tlogosari',
                      affectedCount: 1,
                      totalCount: 4,
                      affectedLabel: 'stunting',
                      totalLabel: 'anak',
                      statusColor: Color(0xFFE67E22),
                      addressSummary: 'Dusun Barat RT 01/RW 03, Tlogosari',
                    ),
                    WilayahMonitoringSummary(
                      wilayah: 'Sukosari Kidul',
                      affectedCount: 0,
                      totalCount: 2,
                      affectedLabel: 'stunting',
                      totalLabel: 'anak',
                      statusColor: Color(0xFF27AE60),
                      addressSummary: 'Dusun Karang, Sukosari Kidul',
                    ),
                    WilayahMonitoringSummary(
                      wilayah: 'Tegal Jati',
                      affectedCount: 0,
                      totalCount: 1,
                      affectedLabel: 'stunting',
                      totalLabel: 'anak',
                      statusColor: Color(0xFF27AE60),
                      addressSummary: 'Dusun Krajan, Tegal Jati',
                    ),
                  ],
                  sectionTitle: 'SEBARAN PER WILAYAH',
                  selectedWilayah: selected,
                  onSelectWilayah: (w) => selected = w,
                  cardBgColor: Colors.white,
                  borderColor: Colors.grey.shade300,
                  textColor: Colors.black,
                  subtitleColor: Colors.grey,
                  accentColor: Colors.teal,
                  isDark: false,
                  isMobile: false,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Monitoring Stunting & Sebaran Wilayah'), findsOneWidget);
      expect(find.text('2/5 Stunting (40.0%)'), findsOneWidget);
      expect(find.text('2 stunting dari 5 anak'), findsNothing);

      await tester.tap(find.text('Monitoring Stunting & Sebaran Wilayah'));
      await tester.pumpAndSettle();

      expect(find.text('2 stunting dari 5 anak'), findsOneWidget);
      expect(find.text('40.0%'), findsOneWidget);
      expect(find.text('Alamat: Dusun Selatan RT 03/RW 01, Rejoagung'), findsOneWidget);
      expect(find.text('Terdampak: Kayla, Safiya'), findsOneWidget);
      expect(find.text('Sukosari Kidul'), findsNothing);
      expect(find.text('Tegal Jati'), findsNothing);
      final showMoreBtn = find.text('Show More (+2 Wilayah Lainnya)');
      expect(showMoreBtn, findsOneWidget);

      await tester.ensureVisible(showMoreBtn);
      await tester.tap(showMoreBtn);
      await tester.pumpAndSettle();

      expect(find.text('Sukosari Kidul'), findsOneWidget);
      expect(find.text('Tegal Jati'), findsOneWidget);

      await tester.ensureVisible(find.text('Rejoagung'));
      await tester.tap(find.text('Rejoagung'));
      await tester.pump();
      expect(selected, 'Rejoagung');
    });
  });
}
