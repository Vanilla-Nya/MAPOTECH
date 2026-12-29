import 'package:flutter/material.dart';
import 'package:mapotech/shared/geo_boundary_service.dart';
import '../data/vitascale_models.dart';

/// Mengekstrak nama wilayah / desa secara ringkas dari teks alamat.
String extractWilayahFromAddress(
  String address, {
  String fallback = 'Sumber Wringin',
}) {
  final trimmed = address.trim();
  if (trimmed.isEmpty) return fallback;

  final parts = trimmed
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  for (final part in parts.reversed) {
    final lower = part.toLowerCase();
    if (lower.startsWith('kab') ||
        lower.startsWith('kota ') ||
        lower.startsWith('prov') ||
        lower.startsWith('rt ') ||
        lower.startsWith('rw ') ||
        lower.contains('rt ') ||
        lower.contains('rw ')) {
      continue;
    }
    var cleaned = part
        .replaceAll(
          RegExp(
            r'^(Desa|Kelurahan|Kel\.?|Kecamatan|Kec\.?|Dusun|Dsn\.?)\s+',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    if (cleaned.isNotEmpty) {
      return cleaned;
    }
  }

  return parts.last;
}

/// Mengembalikan titik tengah (centroid) akurat untuk desa/wilayah kerja Puskesmas
/// Sumber Wringin & sekitarnya berdasarkan batas wilayah RevGeo/BPS.
(double lat, double lng) villageCenterForWilayah(String wilayah) {
  final key = wilayah.toLowerCase();
  if (key.contains('sukorejo')) {
    return (-7.95302, 114.02776);
  } else if (key.contains('tlogosari')) {
    return (-7.99698, 113.93449);
  } else if (key.contains('rejoagung') || key.contains('rejo agung')) {
    return (-8.02485, 114.03578);
  } else if (key.contains('sukosari')) {
    return (-7.96790, 113.97337);
  } else if (key.contains('sumber gading') || key.contains('sumbergading')) {
    return (-7.95230, 113.97655);
  } else if (key.contains('tegal jati') || key.contains('tegaljati')) {
    return (-8.00639, 113.99435);
  }
  // Default: Desa Sumber Wringin (Kec. Sumber Wringin, Bondowoso)
  return (-7.98481, 113.99405);
}

/// Menghasilkan koordinat deterministik per desa/wilayah di sekitar centroid desa
/// dengan jarak sebaran yang menjaga pin pasien tidak bertumpuk di atas label wilayah.
(double lat, double lng) coordinatesForWilayah(
  String wilayah,
  String seedKey,
) {
  final (baseLat, baseLng) = villageCenterForWilayah(wilayah);

  final hash = seedKey.codeUnits.fold<int>(0, (acc, c) => (acc * 31 + c) & 0xFFFF);
  final slot = hash % 8;
  const offsets = [
    (-0.0036, 0.0032),
    (-0.0042, -0.0028),
    (-0.0024, 0.0046),
    (-0.0028, -0.0044),
    (0.0018, 0.0042),
    (0.0020, -0.0038),
    (-0.0050, 0.0008),
    (-0.0016, 0.0022),
  ];
  final (latOff, lngOff) = offsets[slot];
  return (baseLat + latOff, baseLng + lngOff);
}

/// Menentukan apakah label status TB/U tergolong stunting.
bool isStuntingStatusLabel(String status) {
  final lower = status.toLowerCase();
  return lower.contains('pendek') || lower.contains('stunting');
}

/// Menentukan apakah label status TB/U tergolong sangat pendek (severely stunted).
bool isSevereStuntingStatusLabel(String status) {
  return status.toLowerCase().contains('sangat pendek');
}

/// Record pemantauan anak beserta status stunting terbarunya untuk kebutuhan
/// peta wilayah dan kartu monitoring.
class ChildMonitoringItem {
  final ChildProfile child;
  final String wilayah;
  final String statusStunting;
  final String statusGizi;
  final double? lilaCm;
  final bool hasScreening;

  const ChildMonitoringItem({
    required this.child,
    required this.wilayah,
    required this.statusStunting,
    required this.statusGizi,
    this.lilaCm,
    this.hasScreening = true,
  });

  bool get isStunting => hasScreening && isStuntingStatusLabel(statusStunting);

  bool get isSevereStunting =>
      hasScreening && isSevereStuntingStatusLabel(statusStunting);
}

/// Agregasi monitoring stunting per bagian/wilayah.
class WilayahStuntingStats {
  final String wilayah;
  final int totalChildren;
  final int screenedCount;
  final int stuntingCount;
  final int severeStuntingCount;
  final double centerLat;
  final double centerLng;
  final List<ChildMonitoringItem> items;

  const WilayahStuntingStats({
    required this.wilayah,
    required this.totalChildren,
    required this.screenedCount,
    required this.stuntingCount,
    required this.severeStuntingCount,
    required this.centerLat,
    required this.centerLng,
    required this.items,
  });

  double get percentage =>
      totalChildren == 0 ? 0.0 : (stuntingCount / totalChildren) * 100.0;

  int get mildStuntingCount =>
      (stuntingCount - severeStuntingCount).clamp(0, totalChildren);

  int get normalCount =>
      (screenedCount - stuntingCount).clamp(0, totalChildren);

  Color get severityColor {
    if (stuntingCount == 0) return const Color(0xFF27AE60);
    if (percentage >= 20.0) return const Color(0xFFE74C3C);
    if (percentage >= 10.0) return const Color(0xFFE67E22);
    return const Color(0xFFF39C12);
  }

  String get severityHex {
    if (stuntingCount == 0) return '#27AE60';
    if (percentage >= 20.0) return '#E74C3C';
    if (percentage >= 10.0) return '#E67E22';
    return '#F39C12';
  }
}

/// Mengelompokkan data anak per wilayah untuk monitoring stunting.
/// Seluruh desa dalam lingkup wilayah Puskesmas dari [revGeoVillages] (atau
/// daftar desa standar Kecamatan Sumber Wringin saat offline) ikut ditampilkan
/// agar cakupan pemantauan wilayah lengkap.
List<WilayahStuntingStats> aggregateChildStuntingByWilayah(
  List<ChildMonitoringItem> items, {
  List<RevGeoVillageData> revGeoVillages = const [],
  String scopeDistrict = 'SUMBER WRINGIN',
}) {
  final districtVillages = GeoBoundaryService.filterDistrictVillages(
    revGeoVillages,
    scopeDistrict,
  );

  // Seed seluruh desa dalam lingkup wilayah kerja Puskesmas
  final grouped = <String, List<ChildMonitoringItem>>{};
  final keyToDisplayName = <String, String>{};
  final seededVillages = districtVillages.isNotEmpty
      ? districtVillages.map((v) => v.village).toList()
      : (GeoBoundaryService.normalizePlaceKey(scopeDistrict) == 'SUMBERWRINGIN'
            ? GeoBoundaryService.defaultSumberWringinVillageNames
            : const <String>[]);

  for (final villageName in seededVillages) {
    final normKey = GeoBoundaryService.normalizePlaceKey(villageName);
    if (normKey.isEmpty) continue;
    keyToDisplayName.putIfAbsent(normKey, () => villageName);
    grouped.putIfAbsent(villageName, () => []);
  }

  String resolveGroupName(String rawWilayah) {
    final clean = rawWilayah.trim().isEmpty ? 'Sumberwringin' : rawWilayah.trim();
    final targetKey = GeoBoundaryService.normalizePlaceKey(clean);
    if (keyToDisplayName.containsKey(targetKey)) {
      return keyToDisplayName[targetKey]!;
    }
    for (final entry in keyToDisplayName.entries) {
      if (entry.key.startsWith(targetKey) || targetKey.startsWith(entry.key)) {
        return entry.value;
      }
    }
    keyToDisplayName[targetKey] = clean;
    grouped.putIfAbsent(clean, () => []);
    return clean;
  }

  for (final item in items) {
    final groupName = resolveGroupName(item.wilayah);
    grouped.putIfAbsent(groupName, () => []).add(item);
  }

  final stats = grouped.entries.map((entry) {
    final list = entry.value;
    final total = list.length;
    final screened = list.where((e) => e.hasScreening).length;
    final stunted = list.where((e) => e.isStunting).length;
    final severe = list.where((e) => e.isSevereStunting).length;
    final revGeoMatch = GeoBoundaryService.findVillageBoundary(
      revGeoVillages,
      entry.key,
      preferredDistrict: scopeDistrict,
    );
    final (centerLat, centerLng) = revGeoMatch != null
        ? (revGeoMatch.centerPoint.latitude, revGeoMatch.centerPoint.longitude)
        : villageCenterForWilayah(entry.key);

    return WilayahStuntingStats(
      wilayah: entry.key,
      totalChildren: total,
      screenedCount: screened,
      stuntingCount: stunted,
      severeStuntingCount: severe,
      centerLat: centerLat,
      centerLng: centerLng,
      items: list,
    );
  }).toList();

  stats.sort((a, b) {
    final pctCmp = b.percentage.compareTo(a.percentage);
    if (pctCmp != 0) return pctCmp;
    final cntCmp = b.stuntingCount.compareTo(a.stuntingCount);
    if (cntCmp != 0) return cntCmp;
    final totCmp = b.totalChildren.compareTo(a.totalChildren);
    if (totCmp != 0) return totCmp;
    return a.wilayah.compareTo(b.wilayah);
  });

  return stats;
}
