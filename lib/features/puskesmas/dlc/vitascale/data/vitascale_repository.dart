import 'package:flutter/foundation.dart';
import 'package:mapotech/shared/geo_boundary_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'community_health_center_service.dart';
import 'vitascale_models.dart';
import 'wilayah_monitoring_models.dart';

class VitaScaleChildPageResult {
  final List<ChildProfile> items;
  final int totalCount;
  final int totalAll;
  final int balitaCount;
  final int under24Count;
  final int over24Count;

  const VitaScaleChildPageResult({
    required this.items,
    required this.totalCount,
    required this.totalAll,
    required this.balitaCount,
    required this.under24Count,
    required this.over24Count,
  });
}

abstract class IVitaScaleRepository {
  Future<List<ChildProfile>> searchChildren({String query = ''});
  Future<VitaScaleChildPageResult> fetchChildrenPage({
    String? facilityId,
    String query = '',
    String ageFilter = 'Semua',
    int page = 1,
    int pageSize = 10,
  });
  Future<List<ChildProfile>> searchMapotechRegisteredBalita({
    String query = '',
    String ageFilter = 'Semua',
  });
  bool isChildRegisteredInPuskesmas(ChildProfile child);
  void registerChild(ChildProfile child);
  Future<bool> saveScreeningResult(
    ScreeningSession session, {
    required String staffName,
  });
  Future<List<ScreeningSession>> fetchChildScreeningHistory(String childId);
}

class VitaScaleRepository implements IVitaScaleRepository {
  final SupabaseClient? _client;

  VitaScaleRepository({SupabaseClient? client})
    : _client = client ?? _resolveSupabaseClient();

  static SupabaseClient? _resolveSupabaseClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  // Master profil anak yang saat ini terdaftar di Faskes Puskesmas ini
  static final List<ChildProfile> _sampleChildren = [
    ChildProfile(
      id: 'ANK-001',
      name: 'Muhammad Rayyan Al-Fatih',
      nik: '3511082208230001',
      birthDate: DateTime.now().subtract(
        const Duration(days: 420),
      ), // ~14 bulan (bayi telentang)
      gender: 'L',
      parentName: 'Ahmad Fauzi & Siti Rahmawati',
      noKk: '3511080101180005',
      phone: '0812-3456-7890',
      address: 'Dusun Krajan RT 02 / RW 01, Sumber Wringin',
      latitude: -7.9875,
      longitude: 113.9972,
    ),
    ChildProfile(
      id: 'ANK-002',
      name: 'Aisyah Putri Azzahra',
      nik: '3511085511210002',
      birthDate: DateTime.now().subtract(
        const Duration(days: 1050),
      ), // ~35 bulan (balita berdiri)
      gender: 'P',
      parentName: 'Budi Santoso & Dewi Lestari',
      noKk: '3511080202190008',
      phone: '0852-9876-5432',
      address: 'Dusun Barat RT 04 / RW 02, Sukorejo',
      latitude: -7.9558,
      longitude: 114.0305,
    ),
    ChildProfile(
      id: 'ANK-003',
      name: 'Kenzo Arkananta Pratama',
      nik: '3511081504250003',
      birthDate: DateTime.now().subtract(
        const Duration(days: 210),
      ), // ~7 bulan (bayi telentang)
      gender: 'L',
      parentName: 'Rian Pratama & Anisa Putri',
      noKk: '3511080303200012',
      phone: '0813-1122-3344',
      address: 'Dusun Tengah RT 01 / RW 03, Tlogosari',
      latitude: -7.9998,
      longitude: 113.9378,
    ),
    ChildProfile(
      id: 'ANK-004',
      name: 'Nabila Syakira Ramadhani',
      nik: '3511086009180004',
      birthDate: DateTime.now().subtract(
        const Duration(days: 2200),
      ), // ~6 tahun (anak berdiri)
      gender: 'P',
      parentName: 'Hendra Wijaya & Maria Ulfa',
      noKk: '3511080404210015',
      phone: '0877-6543-2100',
      address: 'Dusun Selatan RT 03 / RW 01, Rejoagung',
      latitude: -8.0276,
      longitude: 114.0385,
    ),
  ];

  // Master katalog pasien balita & anak yang sudah terdaftar di Mapotech secara keseluruhan
  static final List<ChildProfile> _mapotechMasterBalita = [
    ChildProfile(
      id: 'MAPO-BLT-001',
      name: 'Kenzo Arkananta Pratama',
      nik: '3511081504250003',
      birthDate: DateTime.now().subtract(const Duration(days: 210)), // ~7 bulan
      gender: 'L',
      parentName: 'Rian Pratama & Anisa Putri',
      noKk: '3511080303200012',
      phone: '0813-1122-3344',
      address: 'Dusun Tengah RT 01 / RW 03, Tlogosari',
    ),
    ChildProfile(
      id: 'MAPO-BLT-002',
      name: 'Gibran Hafizh Pratama',
      nik: '3511080503250009',
      birthDate: DateTime.now().subtract(const Duration(days: 245)), // ~8 bulan
      gender: 'L',
      parentName: 'Firman & Nur Halimah',
      noKk: '3511080505210019',
      phone: '0821-4455-6677',
      address: 'Dusun Krajan RT 05 / RW 03, Sumber Wringin',
    ),
    ChildProfile(
      id: 'MAPO-BLT-003',
      name: 'Althaf Ryan Wardhana',
      nik: '3511082501250011',
      birthDate: DateTime.now().subtract(const Duration(days: 280)), // ~9 bulan
      gender: 'L',
      parentName: 'Ryan Wardhana & Linda',
      noKk: '3511080606210022',
      phone: '0856-1234-9876',
      address: 'Dusun Kebun RT 03 / RW 02, Sumber Wringin',
    ),
    ChildProfile(
      id: 'MAPO-BLT-004',
      name: 'Bima Raditya Putra',
      nik: '3511081910240007',
      birthDate: DateTime.now().subtract(
        const Duration(days: 365),
      ), // ~12 bulan (1 tahun)
      gender: 'L',
      parentName: 'Joko Susilo & Ratna Dewi',
      noKk: '3511080707200033',
      phone: '0813-1122-3345',
      address: 'Dusun Selatan RT 03 / RW 02, Sukorejo',
    ),
    ChildProfile(
      id: 'MAPO-BLT-005',
      name: 'Muhammad Rayyan Al-Fatih',
      nik: '3511082208230001',
      birthDate: DateTime.now().subtract(
        const Duration(days: 420),
      ), // ~14 bulan
      gender: 'L',
      parentName: 'Ahmad Fauzi & Siti Rahmawati',
      noKk: '3511080101180005',
      phone: '0812-3456-7890',
      address: 'Dusun Krajan RT 02 / RW 01, Sumber Wringin',
    ),
    ChildProfile(
      id: 'MAPO-BLT-006',
      name: 'Naura Shakila',
      nik: '3511086508240014',
      birthDate: DateTime.now().subtract(
        const Duration(days: 435),
      ), // ~14 bulan
      gender: 'P',
      parentName: 'Faisal Akbar & Siti Rohani',
      noKk: '3511080808220044',
      phone: '0812-9988-7766',
      address: 'Dusun Timur RT 01 / RW 02, Sumber Wringin',
    ),
    ChildProfile(
      id: 'MAPO-BLT-007',
      name: 'Arka Danendra Pratama',
      nik: '3511081406240005',
      birthDate: DateTime.now().subtract(
        const Duration(days: 490),
      ), // ~16 bulan
      gender: 'L',
      parentName: 'Agus Pratama & Maya Sari',
      noKk: '3511080909210055',
      phone: '0812-3456-7891',
      address: 'Dusun Barat RT 02 / RW 01, Sumber Wringin',
    ),
    ChildProfile(
      id: 'MAPO-BLT-008',
      name: 'Kayla Almira Maritza',
      nik: '3511084203240016',
      birthDate: DateTime.now().subtract(
        const Duration(days: 560),
      ), // ~18 bulan
      gender: 'P',
      parentName: 'Dian Pramana & Linda',
      noKk: '3511081010210066',
      phone: '0858-1234-5678',
      address: 'Dusun Rejo RT 02 / RW 04, Rejoagung',
    ),
    ChildProfile(
      id: 'MAPO-BLT-009',
      name: 'Alvaro Daniswara',
      nik: '3511081105230013',
      birthDate: DateTime.now().subtract(
        const Duration(days: 870),
      ), // ~29 bulan (2 thn 5 bln)
      gender: 'L',
      parentName: 'Danang Wicaksono & Tri Wahyuni',
      noKk: '3511081111200077',
      phone: '0822-3344-5566',
      address: 'Dusun Curah RT 04 / RW 03, Sukorejo',
    ),
    ChildProfile(
      id: 'MAPO-BLT-010',
      name: 'Khadijah Al-Zahra',
      nik: '3511086102230006',
      birthDate: DateTime.now().subtract(
        const Duration(days: 970),
      ), // ~32 bulan (2 thn 8 bln)
      gender: 'P',
      parentName: 'Yusuf Mansur & Fatimah',
      noKk: '3511081212190088',
      phone: '0852-9876-5431',
      address: 'Dusun Krajan RT 01 / RW 02, Tlogosari',
    ),
    ChildProfile(
      id: 'MAPO-BLT-011',
      name: 'Bilqis Hanifa Azzahra',
      nik: '3511087012220012',
      birthDate: DateTime.now().subtract(
        const Duration(days: 1020),
      ), // ~34 bulan
      gender: 'P',
      parentName: 'Arif Rahman & Nurul Hidayah',
      noKk: '3511081313200099',
      phone: '0813-7788-9900',
      address: 'Dusun Karang RT 02 / RW 01, Tlogosari',
    ),
    ChildProfile(
      id: 'MAPO-BLT-012',
      name: 'Aisyah Putri Azzahra',
      nik: '3511085511210002',
      birthDate: DateTime.now().subtract(
        const Duration(days: 1050),
      ), // ~35 bulan (2 thn 11 bln)
      gender: 'P',
      parentName: 'Budi Santoso & Dewi Lestari',
      noKk: '3511080202190008',
      phone: '0852-9876-5432',
      address: 'Dusun Barat RT 04 / RW 02, Sukorejo',
    ),
    ChildProfile(
      id: 'MAPO-BLT-013',
      name: 'Safiya Nur Aulia',
      nik: '3511085207220008',
      birthDate: DateTime.now().subtract(
        const Duration(days: 1180),
      ), // ~39 bulan (3 thn 3 bln)
      gender: 'P',
      parentName: 'Irwan Setiawan & Rini Anggraini',
      noKk: '3511081414210100',
      phone: '0877-6543-2101',
      address: 'Dusun Tengah RT 04 / RW 01, Rejoagung',
    ),
    ChildProfile(
      id: 'MAPO-BLT-014',
      name: 'Malik Ibrahim',
      nik: '3511081709220017',
      birthDate: DateTime.now().subtract(
        const Duration(days: 1260),
      ), // ~42 bulan (3 thn 6 bln)
      gender: 'L',
      parentName: 'Rusdi & Fatmawati',
      noKk: '3511081515200111',
      phone: '0823-4567-8901',
      address: 'Dusun Krajan RT 03 / RW 01, Tlogosari',
    ),
    ChildProfile(
      id: 'MAPO-BLT-015',
      name: 'Zahra Salsabila',
      nik: '3511084809210010',
      birthDate: DateTime.now().subtract(
        const Duration(days: 1470),
      ), // ~49 bulan (4 thn 1 bln)
      gender: 'P',
      parentName: 'Hadi Prasetyo & Siti Aminah',
      noKk: '3511081616210122',
      phone: '0819-8765-4321',
      address: 'Dusun Rejo RT 01 / RW 01, Sukosari',
    ),
    ChildProfile(
      id: 'MAPO-BLT-016',
      name: 'Dhafin Raffa Al-Ghifari',
      nik: '3511081804200015',
      birthDate: DateTime.now().subtract(
        const Duration(days: 1980),
      ), // ~66 bulan (5.5 thn)
      gender: 'L',
      parentName: 'Ghifari & Annisa',
      noKk: '3511081717190133',
      phone: '0857-1122-3344',
      address: 'Dusun Barat RT 02 / RW 02, Rejoagung',
    ),
    ChildProfile(
      id: 'MAPO-BLT-017',
      name: 'Nabila Syakira Ramadhani',
      nik: '3511086009180004',
      birthDate: DateTime.now().subtract(
        const Duration(days: 2200),
      ), // ~6 tahun (72 bulan)
      gender: 'P',
      parentName: 'Hendra Wijaya & Maria Ulfa',
      noKk: '3511080404210015',
      phone: '0877-6543-2100',
      address: 'Dusun Selatan RT 03 / RW 01, Rejoagung',
    ),
    ChildProfile(
      id: 'MAPO-BLT-018',
      name: 'Farhan Maulidan Putra',
      nik: '3511081204240018',
      birthDate: DateTime.now().subtract(
        const Duration(days: 510),
      ), // ~17 bulan
      gender: 'L',
      parentName: 'Heri Kurniawan & Rini Anggraini',
      noKk: '3511081818220144',
      phone: '0821-3344-5599',
      address: 'Dusun Sumber Tengah RT 03 / RW 01, Sumber Gading',
    ),
    ChildProfile(
      id: 'MAPO-BLT-019',
      name: 'Aira Nadhira Putri',
      nik: '3511085506230019',
      birthDate: DateTime.now().subtract(
        const Duration(days: 840),
      ), // ~28 bulan
      gender: 'P',
      parentName: 'Slamet Riyadi & Siti Aminah',
      noKk: '3511081919210155',
      phone: '0853-2211-8899',
      address: 'Dusun Krajan RT 01 / RW 02, Tegal Jati',
    ),
  ];

  static final List<ScreeningSession> _mockHistory = [];

  /// Snapshot riwayat skrining lokal sesi aktif untuk sinkronisasi Puskesmas
  static List<ScreeningSession> get localScreeningHistory =>
      List.unmodifiable(_mockHistory);

  /// Snapshot profil anak bawaan faskes Puskesmas
  static List<ChildProfile> get registeredChildrenSnapshot =>
      List.unmodifiable(_sampleChildren);

  // Pool gabungan seluruh pasien balita terdaftar hardcode (sample faskes + katalog master Mapotech)
  static List<ChildProfile> get _allRegisteredChildren {
    final Map<String, ChildProfile> map = {};
    for (final c in _sampleChildren) {
      final key = c.nik.isNotEmpty && c.nik != '-' ? c.nik : c.id;
      map[key] = c;
    }
    for (final c in _mapotechMasterBalita) {
      final key = c.nik.isNotEmpty && c.nik != '-' ? c.nik : c.id;
      if (!map.containsKey(key)) {
        map[key] = c;
      }
    }
    return map.values.toList();
  }

  @override
  bool isChildRegisteredInPuskesmas(ChildProfile child) {
    return _allRegisteredChildren.any(
      (c) => c.id == child.id || (child.nik != '-' && c.nik == child.nik),
    );
  }

  @override
  void registerChild(ChildProfile child) {
    if (!isChildRegisteredInPuskesmas(child)) {
      _sampleChildren.insert(0, child);
    }
  }

  static ChildProfile childProfileFromDbRow(Map<String, dynamic> row) {
    final birthDate = row['tanggal_lahir'] != null
        ? DateTime.tryParse(row['tanggal_lahir'].toString()) ?? DateTime.now()
        : DateTime.now();
    final genderRaw =
        row['jenis_kelamin']?.toString().trim().toUpperCase() ?? 'L';
    final address = row['alamat']?.toString() ?? 'Puskesmas Sumber Wringin';
    final wilayah = extractWilayahFromAddress(address);
    final seed = row['nik']?.toString() ?? row['id']?.toString() ?? address;
    final fallbackCoords = coordinatesForWilayah(wilayah, seed);
    final rawLat = double.tryParse(row['latitude']?.toString() ?? '');
    final rawLng = double.tryParse(row['longitude']?.toString() ?? '');
    final isLegacyDefault =
        rawLat == null ||
        rawLng == null ||
        ((rawLat - (-7.9582)).abs() < 0.0005 &&
            (rawLng - 113.9123).abs() < 0.0005);
    return ChildProfile(
      id: row['id']?.toString() ?? '',
      name: row['nama_anak']?.toString() ?? 'Tanpa Nama',
      nik: row['nik']?.toString() ?? '-',
      birthDate: birthDate,
      gender: genderRaw == 'P' ? 'P' : 'L',
      parentName: row['nama_wali']?.toString() ?? 'Orang Tua / Wali',
      noKk: row['no_kk']?.toString(),
      phone: row['no_telepon']?.toString(),
      address: address,
      latitude: isLegacyDefault ? fallbackCoords.$1 : rawLat,
      longitude: isLegacyDefault ? fallbackCoords.$2 : rawLng,
    );
  }

  static List<ChildProfile> _filterChildrenList(
    List<ChildProfile> source,
    String query,
    String ageFilter,
  ) {
    final cleanQ = query.trim().toLowerCase();
    final normQ = GeoBoundaryService.normalizePlaceKey(query);
    return source.where((c) {
      final normAddr = GeoBoundaryService.normalizePlaceKey(c.address);
      final normAddrWilayah = GeoBoundaryService.normalizePlaceKey(
        extractWilayahFromAddress(c.address),
      );
      final matchesPlace =
          normQ.isNotEmpty &&
          (normAddr.contains(normQ) ||
              normAddrWilayah.startsWith(normQ) ||
              normQ.startsWith(normAddrWilayah));
      final matchesQuery =
          cleanQ.isEmpty ||
          c.name.toLowerCase().contains(cleanQ) ||
          c.nik.toLowerCase().contains(cleanQ) ||
          c.id.toLowerCase().contains(cleanQ) ||
          c.parentName.toLowerCase().contains(cleanQ) ||
          c.address.toLowerCase().contains(cleanQ) ||
          matchesPlace;
      if (!matchesQuery) return false;
      if (ageFilter == 'Balita < 5 Thn') return c.isBalita;
      if (ageFilter == 'Bayi < 24 Bln') return c.isUnder24Months;
      if (ageFilter == 'Anak ≥ 24 Bln') return !c.isUnder24Months;
      return true;
    }).toList();
  }

  @override
  Future<VitaScaleChildPageResult> fetchChildrenPage({
    String? facilityId,
    String query = '',
    String ageFilter = 'Semua',
    int page = 1,
    int pageSize = 10,
  }) async {
    final cleanFacilityId = facilityId?.trim() ?? '';
    if (_client != null) {
      try {
        final chc = CommunityHealthCenterService();
        final scopedFacilityId = _isValidUuid(cleanFacilityId)
            ? cleanFacilityId
            : null;

        final results = await Future.wait([
          chc.fetchVitaScaleAnakQueuesPage(
            facilityId: scopedFacilityId,
            search: query,
            ageFilter: ageFilter,
            page: page,
            pageSize: pageSize,
          ),
          chc.fetchVitaScaleAnakStats(
            facilityId: scopedFacilityId,
            search: query,
          ),
        ]);

        final pageMap = results[0];
        final statsMap = results[1] as Map<String, int>;
        final rawItems = List<Map<String, dynamic>>.from(
          pageMap['items'] as List? ?? [],
        );
        final totalCount = (pageMap['totalCount'] as int?) ?? rawItems.length;
        final totalAll = statsMap['total'] ?? totalCount;

        if (totalAll > 0 || query.trim().isNotEmpty || ageFilter != 'Semua') {
          return VitaScaleChildPageResult(
            items: rawItems.map(childProfileFromDbRow).toList(),
            totalCount: totalCount,
            totalAll: totalAll,
            balitaCount: statsMap['balita'] ?? 0,
            under24Count: statsMap['under24'] ?? 0,
            over24Count: statsMap['over24'] ?? 0,
          );
        }
      } catch (e) {
        debugPrint('[VitaScaleRepo] Error fetchChildrenPage DB: $e');
      }
    }

    // Fallback ke pool lokal bila offline / belum ada data DB pada facility terkait
    final queryMatched = _filterChildrenList(
      _allRegisteredChildrenWithCoords,
      query,
      'Semua',
    );
    final filtered = _filterChildrenList(queryMatched, '', ageFilter);
    final safeSize = pageSize < 1 ? 10 : pageSize;
    final totalPages = filtered.isEmpty
        ? 1
        : (filtered.length / safeSize).ceil();
    final safePage = page.clamp(1, totalPages);
    final startIdx = filtered.isEmpty ? 0 : (safePage - 1) * safeSize;
    final endIdx = (startIdx + safeSize) > filtered.length
        ? filtered.length
        : (startIdx + safeSize);

    return VitaScaleChildPageResult(
      items: filtered.isEmpty ? [] : filtered.sublist(startIdx, endIdx),
      totalCount: filtered.length,
      totalAll: queryMatched.length,
      balitaCount: queryMatched.where((c) => c.isBalita).length,
      under24Count: queryMatched.where((c) => c.isUnder24Months).length,
      over24Count: queryMatched.where((c) => !c.isUnder24Months).length,
    );
  }

  static List<ChildProfile> get _allRegisteredChildrenWithCoords {
    return _allRegisteredChildren.map((c) {
      final hasCustomCoords =
          c.latitude < -7.90 &&
          c.latitude > -8.15 &&
          c.longitude > 113.93 &&
          c.longitude < 114.15;
      if (hasCustomCoords) return c;
      final wilayah = extractWilayahFromAddress(c.address);
      final coords = coordinatesForWilayah(
        wilayah,
        c.nik != '-' ? c.nik : c.id,
      );
      return ChildProfile(
        id: c.id,
        name: c.name,
        nik: c.nik,
        birthDate: c.birthDate,
        gender: c.gender,
        parentName: c.parentName,
        noKk: c.noKk,
        phone: c.phone,
        address: c.address,
        photoUrl: c.photoUrl,
        latitude: coords.$1,
        longitude: coords.$2,
      );
    }).toList();
  }

  static const Map<String, ({String stunting, String gizi})>
  _offlineBaselineStunting = {
    '3511082501250011': (stunting: 'Pendek', gizi: 'Gizi Kurang'), // Sumber Wringin
    '3511084203240016': (stunting: 'Sangat Pendek', gizi: 'Gizi Buruk'), // Rejoagung
    '3511081105230013': (stunting: 'Pendek', gizi: 'Gizi Baik'), // Sukorejo
    '3511087012220012': (stunting: 'Pendek', gizi: 'Gizi Kurang'), // Tlogosari
    '3511085207220008': (stunting: 'Sangat Pendek', gizi: 'Gizi Kurang'), // Rejoagung
    '3511081204240018': (stunting: 'Pendek', gizi: 'Gizi Kurang'), // Sumber Gading
  };

  /// Mengambil snapshot seluruh anak untuk monitoring stunting per wilayah
  /// (termasuk lokasi peta & rasio stunting).
  Future<List<ChildMonitoringItem>> fetchChildrenMonitoringSnapshot({
    String? facilityId,
  }) async {
    final cleanFacilityId = facilityId?.trim() ?? '';
    if (_client != null) {
      try {
        final scopedFacilityId = _isValidUuid(cleanFacilityId)
            ? cleanFacilityId
            : null;
        final rows = await CommunityHealthCenterService()
            .fetchVitaScaleAnakMonitoringRows(facilityId: scopedFacilityId);

        if (rows.isNotEmpty) {
          return rows.map((row) {
            final queue = Map<String, dynamic>.from(row['queue'] as Map);
            final latestExam = row['latest_exam'] as Map<String, dynamic>?;
            final child = childProfileFromDbRow(queue);
            final wilayah = extractWilayahFromAddress(child.address);
            final hasExam = latestExam != null;
            final stunting = hasExam
                ? (latestExam['status_stunting']?.toString() ?? 'Normal')
                : 'Belum Skrining';
            final gizi = hasExam
                ? (latestExam['status_gizi']?.toString() ?? 'Gizi Baik')
                : 'Belum Skrining';
            final lila = hasExam
                ? double.tryParse(
                    latestExam['lingkar_lengan_lila_cm']?.toString() ?? '',
                  )
                : null;

            return ChildMonitoringItem(
              child: child,
              wilayah: wilayah,
              statusStunting: stunting,
              statusGizi: gizi,
              lilaCm: lila,
              hasScreening: hasExam,
            );
          }).toList();
        }
      } catch (e) {
        debugPrint('[VitaScaleRepo] Error fetch monitoring snapshot: $e');
      }
    }

    // Fallback offline / demo dataset
    return _allRegisteredChildrenWithCoords.map((child) {
      final wilayah = extractWilayahFromAddress(child.address);
      final localSession = _mockHistory
          .where(
            (s) =>
                s.child.id == child.id ||
                (child.nik != '-' && s.child.nik == child.nik),
          )
          .firstOrNull;

      if (localSession != null) {
        final notesLower = (localSession.notes ?? '').toLowerCase();
        final stunting = notesLower.contains('sangat pendek')
            ? 'Sangat Pendek'
            : (notesLower.contains('pendek') || notesLower.contains('stunting')
                  ? 'Pendek'
                  : 'Normal');
        return ChildMonitoringItem(
          child: child,
          wilayah: wilayah,
          statusStunting: stunting,
          statusGizi: notesLower.contains('gizi kurang')
              ? 'Gizi Kurang'
              : 'Gizi Baik',
          hasScreening: true,
        );
      }

      final baseline = _offlineBaselineStunting[child.nik];
      return ChildMonitoringItem(
        child: child,
        wilayah: wilayah,
        statusStunting: baseline?.stunting ?? 'Normal',
        statusGizi: baseline?.gizi ?? 'Gizi Baik',
        hasScreening: true,
      );
    }).toList();
  }

  @override
  Future<List<ChildProfile>> searchChildren({String query = ''}) async {
    final cleanQ = query.trim().toLowerCase();

    // 1. Coba ambil dari Supabase (`vitascale_anak_queue` + `public.user`)
    if (_client != null) {
      try {
        final Map<String, ChildProfile> merged = {};
        final chcPage = await CommunityHealthCenterService()
            .fetchVitaScaleAnakQueuesPage(search: query, page: 1, pageSize: 50);
        final chcRows = List<Map<String, dynamic>>.from(
          chcPage['items'] as List? ?? [],
        );
        for (final row in chcRows) {
          final c = childProfileFromDbRow(row);
          final key = c.nik.isNotEmpty && c.nik != '-' ? c.nik : c.id;
          merged[key] = c;
        }

        var req = _client
            .from('user')
            .select('id, name, nik, gender, birth_date, phone_number, address')
            .or('role.eq.pasien,role.eq.patient');

        if (cleanQ.isNotEmpty) {
          req = req.or('name.ilike.%$cleanQ%,nik.ilike.%$cleanQ%');
        }

        final res = await req.limit(30);
        for (final row in (res as List)) {
          final bDateStr = row['birth_date']?.toString();
          if (bDateStr != null) {
            final bDate = DateTime.tryParse(bDateStr);
            if (bDate != null) {
              final ageMonths = ChildProfile.calculateCompletedMonths(bDate);
              if (ageMonths <= 144) {
                final c = ChildProfile(
                  id: row['id']?.toString() ?? '',
                  name: row['name']?.toString() ?? 'Tanpa Nama',
                  nik: row['nik']?.toString() ?? '-',
                  birthDate: bDate,
                  gender:
                      (row['gender']?.toString().toLowerCase().startsWith(
                            'l',
                          ) ??
                          true)
                      ? 'L'
                      : 'P',
                  parentName: 'Wali Terdaftar',
                  phone: row['phone_number']?.toString(),
                  address: row['address']?.toString() ?? 'Puskesmas',
                );
                final key = c.nik.isNotEmpty && c.nik != '-' ? c.nik : c.id;
                merged.putIfAbsent(key, () => c);
              }
            }
          }
        }

        if (merged.isNotEmpty) {
          for (final c in _allRegisteredChildren) {
            final key = c.nik.isNotEmpty && c.nik != '-' ? c.nik : c.id;
            merged.putIfAbsent(key, () => c);
          }
          return _filterChildrenList(merged.values.toList(), query, 'Semua');
        }
      } catch (e) {
        debugPrint('Supabase searchChildren error: $e');
      }
    }

    // 2. Filter dari master sample hardcode
    return _filterChildrenList(_allRegisteredChildren, query, 'Semua');
  }

  /// Mencari data pasien balita & anak yang sudah terdaftar di ekosistem Mapotech
  /// Mendukung pencarian berdasarkan NIK (16 digit), Nama, dan difilter berdasarkan usia (Balita < 5 Thn, Bayi < 24 Bln, dll)
  @override
  Future<List<ChildProfile>> searchMapotechRegisteredBalita({
    String query = '',
    String ageFilter = 'Semua',
  }) async {
    final cleanQ = query.trim().toLowerCase();
    final Map<String, ChildProfile> candidatesMap = {};

    // 1. Coba query dari Supabase jika koneksi online
    if (_client != null) {
      try {
        var queryBuilder = _client
            .from('user')
            .select('id, name, nik, gender, birth_date, phone_number, address')
            .or('role.eq.pasien,role.eq.patient');

        if (cleanQ.isNotEmpty) {
          queryBuilder = queryBuilder.or(
            'name.ilike.%$cleanQ%,nik.ilike.%$cleanQ%',
          );
        }

        final res = await queryBuilder.limit(40);
        for (final row in (res as List)) {
          final bDateStr = row['birth_date']?.toString();
          if (bDateStr != null) {
            final bDate = DateTime.tryParse(bDateStr);
            if (bDate != null) {
              final ageMonths = ChildProfile.calculateCompletedMonths(bDate);
              if (ageMonths <= 144) {
                final child = ChildProfile(
                  id:
                      row['id']?.toString() ??
                      'USR-${DateTime.now().millisecondsSinceEpoch}',
                  name: row['name']?.toString() ?? 'Tanpa Nama',
                  nik: row['nik']?.toString() ?? '-',
                  birthDate: bDate,
                  gender:
                      (row['gender']?.toString().toLowerCase().startsWith(
                            'l',
                          ) ??
                          true)
                      ? 'L'
                      : 'P',
                  parentName: 'Wali Terdaftar Mapotech',
                  phone: row['phone_number']?.toString(),
                  address: row['address']?.toString() ?? 'Bondowoso',
                );
                final key = child.nik != '-' ? child.nik : child.id;
                candidatesMap[key] = child;
              }
            }
          }
        }
      } catch (e) {
        debugPrint('Supabase searchMapotechRegisteredBalita error: $e');
      }
    }

    // 2. Gabungkan dengan data master pool pasien Mapotech
    for (final child in _mapotechMasterBalita) {
      final key = child.nik != '-' ? child.nik : child.id;
      if (!candidatesMap.containsKey(key)) {
        candidatesMap[key] = child;
      }
    }

    // 3. Terapkan Filter Pencarian (NIK atau Nama atau Wali)
    List<ChildProfile> resultList = candidatesMap.values.toList();

    if (cleanQ.isNotEmpty) {
      resultList = resultList.where((child) {
        final matchNik = child.nik.toLowerCase().contains(cleanQ);
        final matchName = child.name.toLowerCase().contains(cleanQ);
        final matchParent = child.parentName.toLowerCase().contains(cleanQ);
        return matchNik || matchName || matchParent;
      }).toList();
    }

    // 4. Terapkan Filter Usia
    if (ageFilter == 'Balita (< 5 Thn)' || ageFilter == 'Balita') {
      resultList = resultList.where((c) => c.isBalita).toList();
    } else if (ageFilter == 'Bayi (< 24 Bln)' || ageFilter == 'Bayi') {
      resultList = resultList.where((c) => c.isUnder24Months).toList();
    } else if (ageFilter == 'Anak (≥ 24 Bln)' || ageFilter == 'Anak') {
      resultList = resultList.where((c) => !c.isUnder24Months).toList();
    } else {
      // 'Semua' -> Semua usia 0 - 12 tahun
      resultList = resultList.where((c) => c.ageInMonths <= 144).toList();
    }

    // 5. Urutkan dari usia termuda ke yang lebih tua
    resultList.sort((a, b) => a.ageInMonths.compareTo(b.ageInMonths));

    return resultList;
  }

  static bool _isValidUuid(String value) {
    return RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(value.trim());
  }

  @override
  Future<bool> saveScreeningResult(
    ScreeningSession session, {
    required String staffName,
  }) async {
    _mockHistory.insert(0, session);

    if (_client != null &&
        !session.isDemo &&
        _isValidUuid(session.facilityId)) {
      try {
        final modeDb = session.mode == AnthropometryMode.recumbentLength
            ? 'recumbent_length'
            : 'standing_height';

        await _client.schema('vitascale').from('screening_sessions').upsert({
          'id': session.sessionId,
          'facility_id': session.facilityId,
          'child_id': session.child.id,
          'child_name': session.child.name,
          'child_nik': session.child.nik,
          'child_gender': session.child.gender,
          'child_birth_date': session.child.birthDate.toIso8601String().split(
            'T',
          )[0],
          'mode': modeDb,
          'is_mode_manual_override': session.isModeManualOverride,
          'is_demo': session.isDemo,
          'status': 'verified',
          'start_time': session.startTime.toIso8601String(),
          'end_time': (session.endTime ?? DateTime.now()).toIso8601String(),
        });

        await _client.schema('vitascale').from('screening_results').insert({
          'session_id': session.sessionId,
          'facility_id': session.facilityId,
          'child_id': session.child.id,
          'child_name': session.child.name,
          'child_nik': session.child.nik,
          'child_age_months': session.child.ageInMonths,
          'mode': session.mode.code,
          'weight_kg': session.weight.value,
          'height_cm': session.height.value,
          'waist_cm': session.waist.value,
          'whtr_ratio': session.calculatedWHtR,
          'verified_by': staffName,
          'verified_at': DateTime.now().toIso8601String(),
          'notes': session.notes,
        });
      } catch (e) {
        debugPrint('[VitaScaleRepo] Error saving to vitascale schema: $e');
      }
    }

    return true;
  }

  @override
  Future<List<ScreeningSession>> fetchChildScreeningHistory(
    String childId,
  ) async {
    return _mockHistory.where((s) => s.child.id == childId).toList();
  }
}
