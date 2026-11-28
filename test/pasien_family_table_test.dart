import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mapotech/features/landing/landing_page_data.dart';
import 'package:mapotech/features/pasien/dashboard/frontend/pasien_profile.dart';
import 'package:mapotech/shared/web_helpers.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    WebStorageHelper.removeItem(LandingPageNotifier.sessionStorageKey);
  });

  tearDown(() {
    WebStorageHelper.removeItem(LandingPageNotifier.sessionStorageKey);
  });

  Widget buildHarness(List<Map<String, dynamic>> familyMembers) {
    return ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: PasienProfile(
              initialTab: 1,
              initialFamilyMembers: familyMembers,
            ),
          ),
        ),
      ),
    );
  }

  group('PasienProfile family members table', () {
    testWidgets(
      'renders full-width Table matching app table style without GOL. DARAH column',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          buildHarness([
            {
              'id': 'fam-1',
              'nama': 'Alvin',
              'nik': '3511081208000003',
              'hubungan': 'Anak',
              'usia': '5 Thn',
              'gender': 'Laki-laki',
              'gol_darah': 'O+',
              'no_bpjs': '0001234567894 (Aktif)',
              'accept_kk': true,
            },
            {
              'id': 'fam-2',
              'member_user_id': 'user-2',
              'nama': 'Budi Santoso',
              'nik': '3511081208000009',
              'hubungan': 'Anggota KK (Permintaan Gabung)',
              'usia': '30 Thn',
              'gender': 'Laki-laki',
              'no_bpjs': '-',
              'accept_kk': false,
            },
          ]),
        );
        await tester.pumpAndSettle();

        expect(find.text('Tabel Anggota Keluarga'), findsOneWidget);

        // Must use Table rather than DataTable
        expect(find.byType(DataTable), findsNothing);
        expect(find.byType(Table), findsOneWidget);

        // GOL. DARAH column and badge must be removed
        expect(find.text('GOL. DARAH'), findsNothing);
        expect(find.text('O+'), findsNothing);

        // Remaining 7 columns
        expect(find.text('NO'), findsOneWidget);
        expect(find.text('NAMA LENGKAP & NIK'), findsOneWidget);
        expect(find.text('HUBUNGAN KELUARGA'), findsOneWidget);
        expect(find.text('USIA / GENDER'), findsOneWidget);
        expect(find.text('NO. BPJS / JKN'), findsOneWidget);
        expect(find.text('STATUS PERSETUJUAN'), findsOneWidget);
        expect(find.text('AKSI'), findsOneWidget);

        // Row contents inside Table
        final tableFinder = find.byType(Table);
        expect(
          find.descendant(of: tableFinder, matching: find.text('Alvin')),
          findsOneWidget,
        );
        expect(find.text('NIK: 3511081208000003'), findsOneWidget);
        expect(find.text('Anak'), findsOneWidget);
        expect(find.text('5 Thn (Laki-laki)'), findsOneWidget);
        expect(find.text('0001234567894 (Aktif)'), findsOneWidget);
        expect(find.text('Disetujui (Accept)'), findsOneWidget);

        expect(find.text('Budi Santoso'), findsOneWidget);
        expect(find.text('Anggota KK (Permintaan Gabung)'), findsOneWidget);
        expect(find.text('Menunggu Approval'), findsOneWidget);

        // Action icons for accepted & pending rows
        expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
        expect(
          find.descendant(
            of: tableFinder,
            matching: find.byIcon(Icons.check_circle_rounded),
          ),
          findsNWidgets(2),
        );
        expect(find.byIcon(Icons.cancel_rounded), findsOneWidget);

        // Table stretches edge-to-edge inside ProfileSectionCard on desktop
        final tableSize = tester.getSize(tableFinder);
        expect(tableSize.width, greaterThan(1100));
      },
    );

    testWidgets(
      'scrolls horizontally without overflow on narrow mobile viewport',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: PasienFamilyMembersTable(
                  familyMembers: const [
                    {
                      'id': 'fam-1',
                      'member_user_id': 'user-1',
                      'nama': 'Alvin',
                      'nik': '3511081208000003',
                      'hubungan': 'Anggota KK (Permintaan Gabung)',
                      'usia': '5 Thn',
                      'gender': 'Laki-laki',
                      'no_bpjs': '0001234567894 (Aktif)',
                      'accept_kk': false,
                    },
                  ],
                  textColor: const Color(0xFF1B4F42),
                  subtitleColor: const Color(0xFF666666),
                  borderColor: const Color(0xFFECECEC),
                  tableHeaderBg: const Color(0xFFF6F8FA),
                  accentColor: const Color(0xFF48C9B0),
                  onDeleteMember: (_, _) {},
                  onAcceptOrReject: (_, _, _, _) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(Table), findsOneWidget);
        final tableSize = tester.getSize(find.byType(Table));
        expect(tableSize.width, greaterThanOrEqualTo(860));
      },
    );

    testWidgets('shows empty state when no family members exist', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildHarness(const []));
      await tester.pumpAndSettle();

      expect(find.text('Belum Ada Anggota Keluarga Terdaftar'), findsOneWidget);
      expect(find.byType(Table), findsNothing);
    });
  });
}
