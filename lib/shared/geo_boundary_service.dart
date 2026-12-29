import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:mapotech/shared/supabase_service.dart';

/// Data batas wilayah tingkat Desa/Kelurahan dari RevGeo API beserta titik tengah interior.
class RevGeoVillageData {
  final String district;
  final String village;
  final List<List<LatLng>> polygons;
  final LatLng centerPoint;

  const RevGeoVillageData({
    required this.district,
    required this.village,
    required this.polygons,
    required this.centerPoint,
  });
}

class GeoBoundaryResult {
  final List<List<LatLng>> polygons;
  final LatLng? centerPoint;
  final String displayName;
  final List<RevGeoVillageData> villages;

  const GeoBoundaryResult({
    required this.polygons,
    this.centerPoint,
    this.displayName = '',
    this.villages = const [],
  });
}

class GeoBoundaryService {
  /// Default fallback polygon coordinates specifically for Kecamatan SUMBER WRINGIN, BONDOWOSO
  static const List<LatLng> sumberWringinPolygon = [
    LatLng(-7.9200, 113.9950),
    LatLng(-7.9530, 114.0350),
    LatLng(-8.0150, 114.0850),
    LatLng(-8.0950, 114.0950),
    LatLng(-8.1200, 114.0350),
    LatLng(-8.0300, 113.9750),
    LatLng(-7.9700, 113.9450),
    LatLng(-7.9350, 113.9550),
  ];

  static final Map<String, List<RevGeoVillageData>> _regencyVillagesCache = {};
  static final Map<String, Future<List<RevGeoVillageData>>> _inFlightRegency =
      {};

  static String _cleanName(String raw) {
    return raw
        .replaceAll(
          RegExp(
            r'^(PROVINSI|PROV\.?|KABUPATEN|KAB\.?|KOTA|KECAMATAN|KEC\.?|KELURAHAN|KEL\.?|DESA)\s+',
            caseSensitive: false,
          ),
          '',
        )
        .trim()
        .toUpperCase();
  }

  /// Daftar 6 desa resmi dalam lingkup Kecamatan Sumber Wringin (fallback offline).
  static const List<String> defaultSumberWringinVillageNames = [
    'Sumberwringin',
    'Sukorejo',
    'Rejo Agung',
    'Sukosari Kidul',
    'Sumber Gading',
    'Tegal Jati',
  ];

  /// Mengembalikan seluruh desa yang berada di dalam lingkup kecamatan [subDistrict].
  static List<RevGeoVillageData> filterDistrictVillages(
    List<RevGeoVillageData> allVillages,
    String subDistrict,
  ) {
    final distKey = normalizePlaceKey(subDistrict);
    if (distKey.isEmpty || allVillages.isEmpty) return const [];

    // Prioritaskan kecocokan persis agar kecamatan seperti "SUMBER WRINGIN"
    // tidak ikut menarik kecamatan lain yang kebetulan substring ("WRINGIN").
    final exactMatches = allVillages
        .where((v) => normalizePlaceKey(v.district) == distKey)
        .toList();
    if (exactMatches.isNotEmpty) return exactMatches;

    return allVillages.where((v) {
      final dKey = normalizePlaceKey(v.district);
      return dKey.isNotEmpty &&
          (dKey.contains(distKey) || distKey.contains(dKey));
    }).toList();
  }

  /// Mengambil wilayah kerja aktif Puskesmas (Provinsi, Kabupaten/Kota, Kecamatan)
  /// secara dinamis dari profil faskes di Supabase / data login pengguna.
  static Future<({String province, String district, String subDistrict})>
  resolveActivePuskesmasTerritory({
    String? facilityId,
    Map<String, dynamic>? loggedInUser,
  }) async {
    String prov =
        loggedInUser?['province']?.toString().trim() ?? '';
    String reg =
        loggedInUser?['district']?.toString().trim() ?? '';
    String kec =
        loggedInUser?['sub_district']?.toString().trim() ??
        loggedInUser?['kecamatan']?.toString().trim() ??
        '';

    final targetId =
        (facilityId != null && facilityId.trim().isNotEmpty)
            ? facilityId.trim()
            : (loggedInUser?['id']?.toString().trim() ?? '');

    if (targetId.isNotEmpty) {
      try {
        final detail = await SupabaseService().fetchPuskesmasDetail(targetId);
        if (detail != null) {
          final dProv = detail['province']?.toString().trim() ?? '';
          final dReg = detail['district']?.toString().trim() ?? '';
          final dKec =
              detail['sub_district']?.toString().trim() ??
              detail['kecamatan']?.toString().trim() ??
              '';
          if (dProv.isNotEmpty) prov = dProv;
          if (dReg.isNotEmpty) reg = dReg;
          if (dKec.isNotEmpty) kec = dKec;
        }
      } catch (e) {
        debugPrint('[GeoBoundary] Error resolving puskesmas territory: $e');
      }
    }

    return (
      province: prov.isNotEmpty ? prov : 'JAWA TIMUR',
      district: reg.isNotEmpty ? reg : 'KABUPATEN BONDOWOSO',
      subDistrict: kec.isNotEmpty ? kec : 'SUMBER WRINGIN',
    );
  }

  /// Normalisasi nama desa/kecamatan agar variasi spasi seperti
  /// "Rejo Agung" dan "Rejoagung" atau "Sumberwringin" dan "Sumber Wringin" cocok.
  static String normalizePlaceKey(String raw) {
    return _cleanName(raw).replaceAll(RegExp(r'[^A-Z0-9]'), '');
  }

  /// Menghitung titik tengah visual yang berada di dalam poligon (approximate pole
  /// of inaccessibility) sehingga indikator selalu jatuh di bagian tengah wilayah.
  static LatLng calculateInteriorMidpoint(List<List<LatLng>> allPolys) {
    if (allPolys.isEmpty) return const LatLng(-7.98481, 113.99405);

    double minLat = 90.0;
    double maxLat = -90.0;
    double minLng = 180.0;
    double maxLng = -180.0;
    double sumLat = 0;
    double sumLng = 0;
    int count = 0;

    for (final poly in allPolys) {
      for (final p in poly) {
        if (p.latitude < minLat) minLat = p.latitude;
        if (p.latitude > maxLat) maxLat = p.latitude;
        if (p.longitude < minLng) minLng = p.longitude;
        if (p.longitude > maxLng) maxLng = p.longitude;
        sumLat += p.latitude;
        sumLng += p.longitude;
        count++;
      }
    }

    if (count == 0) return const LatLng(-7.98481, 113.99405);

    final vertexCentroid = LatLng(sumLat / count, sumLng / count);
    final bboxCenter = LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2);

    final candidates = <LatLng>[bboxCenter, vertexCentroid];
    const gridSteps = 9;
    final latSpan = maxLat - minLat;
    final lngSpan = maxLng - minLng;
    if (latSpan > 0 && lngSpan > 0) {
      for (int i = 1; i < gridSteps; i++) {
        final lat = minLat + (latSpan * i / gridSteps);
        for (int j = 1; j < gridSteps; j++) {
          final lng = minLng + (lngSpan * j / gridSteps);
          candidates.add(LatLng(lat, lng));
        }
      }
    }

    LatLng? bestPoint;
    double bestDistSq = -1.0;

    for (final c in candidates) {
      if (!_isPointInPolygons(c, allPolys)) continue;
      final dSq = _minDistSqToPolygons(c, allPolys);
      if (dSq > bestDistSq) {
        bestDistSq = dSq;
        bestPoint = c;
      }
    }

    return bestPoint ?? vertexCentroid;
  }

  static bool _isPointInPolygons(LatLng pt, List<List<LatLng>> polys) {
    for (final poly in polys) {
      if (_isPointInRing(pt, poly)) return true;
    }
    return false;
  }

  static bool _isPointInRing(LatLng pt, List<LatLng> ring) {
    if (ring.length < 3) return false;
    bool inside = false;
    for (int i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final xi = ring[i].longitude;
      final yi = ring[i].latitude;
      final xj = ring[j].longitude;
      final yj = ring[j].latitude;
      final intersect =
          ((yi > pt.latitude) != (yj > pt.latitude)) &&
          (pt.longitude <
              (xj - xi) * (pt.latitude - yi) / ((yj - yi) == 0 ? 1e-12 : (yj - yi)) +
                  xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }

  static double _minDistSqToPolygons(LatLng pt, List<List<LatLng>> polys) {
    double minSq = double.infinity;
    for (final poly in polys) {
      if (poly.length < 2) continue;
      for (int i = 0; i < poly.length; i++) {
        final a = poly[i];
        final b = poly[(i + 1) % poly.length];
        final dSq = _pointToSegmentDistSq(pt, a, b);
        if (dSq < minSq) minSq = dSq;
      }
    }
    return minSq;
  }

  static double _pointToSegmentDistSq(LatLng p, LatLng a, LatLng b) {
    final dx = b.longitude - a.longitude;
    final dy = b.latitude - a.latitude;
    if (dx == 0 && dy == 0) {
      final px = p.longitude - a.longitude;
      final py = p.latitude - a.latitude;
      return px * px + py * py;
    }
    final t = (((p.longitude - a.longitude) * dx +
                (p.latitude - a.latitude) * dy) /
            (dx * dx + dy * dy))
        .clamp(0.0, 1.0);
    final projX = a.longitude + t * dx;
    final projY = a.latitude + t * dy;
    final distX = p.longitude - projX;
    final distY = p.latitude - projY;
    return distX * distX + distY * distY;
  }

  /// Mengambil dan meng-cache seluruh poligon desa/kelurahan beserta titik tengahnya
  /// dari RevGeo API untuk kabupaten/kota tertentu.
  static Future<List<RevGeoVillageData>> fetchRegencyVillages({
    required String province,
    required String regency,
  }) async {
    final cleanProv = _cleanName(province);
    final cleanReg = _cleanName(regency);
    final cacheKey = '$cleanProv|$cleanReg';

    final cached = _regencyVillagesCache[cacheKey];
    if (cached != null) return cached;

    final pending = _inFlightRegency[cacheKey];
    if (pending != null) return pending;

    final future = _loadRegencyVillagesFromRevGeo(cleanProv, cleanReg);
    _inFlightRegency[cacheKey] = future;
    try {
      final result = await future;
      if (result.isNotEmpty) {
        _regencyVillagesCache[cacheKey] = result;
      }
      return result;
    } finally {
      _inFlightRegency.remove(cacheKey);
    }
  }

  static Future<List<RevGeoVillageData>> _loadRegencyVillagesFromRevGeo(
    String cleanProv,
    String cleanReg,
  ) async {
    try {
      final provRes = await http
          .get(Uri.parse('https://revgeo.relvastudio.com/provinces.json'))
          .timeout(const Duration(seconds: 5));
      if (provRes.statusCode != 200) return const [];

      final List provList = jsonDecode(provRes.body);
      dynamic targetProv;
      for (final p in provList) {
        if (_cleanName(p['name']?.toString() ?? '') == cleanProv) {
          targetProv = p;
          break;
        }
      }
      if (targetProv == null || targetProv['folderName'] == null) {
        return const [];
      }

      final provFolder = targetProv['folderName'].toString();
      final regRes = await http
          .get(
            Uri.parse(
              'https://revgeo.relvastudio.com/provinces/$provFolder.json',
            ),
          )
          .timeout(const Duration(seconds: 5));
      if (regRes.statusCode != 200) return const [];

      final Map<String, dynamic> regData = jsonDecode(regRes.body);
      final List dists = regData['districts'] ?? [];
      dynamic targetReg;
      for (final r in dists) {
        if (_cleanName(r['name']?.toString() ?? '') == cleanReg) {
          targetReg = r;
          break;
        }
      }
      if (targetReg == null || targetReg['folderName'] == null) {
        return const [];
      }

      final regFolder = targetReg['folderName'].toString();
      final dataRes = await http
          .get(
            Uri.parse(
              'https://revgeo.relvastudio.com/provinces/$provFolder/$regFolder/data.json',
            ),
          )
          .timeout(const Duration(seconds: 8));
      if (dataRes.statusCode != 200) return const [];

      final dynamic rawData = jsonDecode(dataRes.body);
      final List<RevGeoVillageData> villages = [];

      void collectFromContainer(dynamic container, {String fallbackDistrict = ''}) {
        if (container is! Map) return;
        final map = Map<String, dynamic>.from(container);
        final props = map['properties'] is Map
            ? Map<String, dynamic>.from(map['properties'] as Map)
            : <String, dynamic>{};
        final containerDistrict =
            (map['name'] ?? props['district'] ?? props['WADMKC'] ?? fallbackDistrict)
                .toString();

        if (map['type'] == 'FeatureCollection' && map['features'] is List) {
          for (final f in map['features'] as List) {
            collectFromContainer(f, fallbackDistrict: containerDistrict);
          }
          return;
        }

        if (map['type'] == 'Feature') {
          final fProps = map['properties'] is Map
              ? Map<String, dynamic>.from(map['properties'] as Map)
              : <String, dynamic>{};
          final distName =
              (fProps['district'] ?? fProps['WADMKC'] ?? fallbackDistrict)
                  .toString();
          final villName =
              (fProps['village'] ?? fProps['NAMOBJ'] ?? fProps['WADMKD'] ?? '')
                  .toString();
          final polys = _extractPolygonsFromGeoJson(map);
          if (polys.isNotEmpty) {
            villages.add(
              RevGeoVillageData(
                district: distName,
                village: villName.isNotEmpty ? villName : distName,
                polygons: polys,
                centerPoint: calculateInteriorMidpoint(polys),
              ),
            );
          }
        }
      }

      if (rawData is List) {
        for (final item in rawData) {
          collectFromContainer(item);
        }
      } else if (rawData is Map) {
        collectFromContainer(rawData);
      }

      return villages;
    } catch (e) {
      debugPrint('RevGeo regency villages fetch error: $e');
      return const [];
    }
  }

  /// Mencari poligon & titik tengah desa dari daftar desa RevGeo
  /// berdasarkan nama tempat (mendukung variasi spasi/prefix seperti
  /// "Rejo Agung" ↔ "Rejoagung", "Sukosari" ↔ "Sukosari Kidul").
  static RevGeoVillageData? findVillageBoundary(
    List<RevGeoVillageData> villages,
    String villageName, {
    String? preferredDistrict,
  }) {
    final targetKey = normalizePlaceKey(villageName);
    if (targetKey.isEmpty || villages.isEmpty) return null;

    final prefDistKey = preferredDistrict != null
        ? normalizePlaceKey(preferredDistrict)
        : '';

    int scoreCandidate(RevGeoVillageData v) {
      final vKey = normalizePlaceKey(v.village);
      int score = 0;
      if (vKey == targetKey) {
        score = 100;
      } else if (vKey.startsWith(targetKey) || targetKey.startsWith(vKey)) {
        score = 70;
      } else if (vKey.contains(targetKey) || targetKey.contains(vKey)) {
        score = 45;
      }
      if (score > 0 && prefDistKey.isNotEmpty) {
        final dKey = normalizePlaceKey(v.district);
        if (dKey == prefDistKey) {
          score += 20;
        } else if (dKey.contains(prefDistKey) || prefDistKey.contains(dKey)) {
          score += 10;
        }
      }
      return score;
    }

    RevGeoVillageData? best;
    int bestScore = 0;
    for (final v in villages) {
      final s = scoreCandidate(v);
      if (s > bestScore) {
        bestScore = s;
        best = v;
      }
    }
    return best;
  }

  /// Fetches real administrative boundary polygon coordinates for a specific
  /// Kecamatan (or a specific village when [village] is provided)
  /// using RevGeo API (Relvastudio Indonesian Wilayah GeoJSON) and OpenStreetMap Nominatim fallback.
  static Future<GeoBoundaryResult> fetchKecamatanBoundary({
    required String province,
    required String regency,
    required String subDistrict,
    String village = '',
    double? latitude,
    double? longitude,
  }) async {
    final cleanProv = _cleanName(province);
    final cleanReg = _cleanName(regency);
    final cleanDist = _cleanName(subDistrict);
    final cleanVillage = _cleanName(village);

    // 1. Try RevGeo API (relvastudio.com) via village-aware cache
    try {
      final allVillages = await fetchRegencyVillages(
        province: province,
        regency: regency,
      );

      if (allVillages.isNotEmpty) {
        final districtVillages = filterDistrictVillages(allVillages, cleanDist);

        if (cleanVillage.isNotEmpty) {
          final matchedVillage = findVillageBoundary(
            allVillages,
            cleanVillage,
            preferredDistrict: cleanDist,
          );
          if (matchedVillage != null) {
            return GeoBoundaryResult(
              polygons: matchedVillage.polygons,
              centerPoint: matchedVillage.centerPoint,
              displayName:
                  'Desa ${matchedVillage.village}, Kec. ${matchedVillage.district}',
              villages: districtVillages.isNotEmpty
                  ? districtVillages
                  : [matchedVillage],
            );
          }
        }

        if (districtVillages.isNotEmpty) {
          final extractedPolys = districtVillages
              .expand((v) => v.polygons)
              .toList();
          final center = calculateInteriorMidpoint(extractedPolys);
          return GeoBoundaryResult(
            polygons: extractedPolys,
            centerPoint: center,
            displayName: 'Kecamatan $cleanDist, $cleanReg',
            villages: districtVillages,
          );
        }
      }
    } catch (e) {
      debugPrint('RevGeo API fetch error: $e');
    }

    // 2. Try Nominatim Search targeting village or subdistrict level specifically
    try {
      final query = cleanVillage.isNotEmpty
          ? '$cleanVillage, $cleanDist, $cleanReg, $cleanProv, Indonesia'
          : 'Kecamatan $cleanDist, $cleanReg, $cleanProv, Indonesia';
      final encodedQuery = Uri.encodeComponent(query);
      final searchUrl = Uri.parse(
        'https://nominatim.openstreetmap.org/search?q=$encodedQuery&format=json&polygon_geojson=1&limit=3',
      );

      final response = await http
          .get(
            searchUrl,
            headers: {
              'User-Agent': 'MAPOTECH-HealthApp/1.0 (contact@mapotech.app)',
            },
          )
          .timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        final matchTarget = cleanVillage.isNotEmpty ? cleanVillage : cleanDist;
        for (final item in data) {
          final String disp = (item['display_name'] ?? '').toString();
          if (disp.toLowerCase().contains(matchTarget.toLowerCase()) &&
              item['geojson'] != null) {
            final polys = _extractPolygonsFromGeoJson(
              item['geojson'] as Map<String, dynamic>,
            );
            if (polys.isNotEmpty) {
              LatLng? center;
              if (item['lat'] != null && item['lon'] != null) {
                final lat = double.tryParse(item['lat'].toString());
                final lon = double.tryParse(item['lon'].toString());
                if (lat != null && lon != null) center = LatLng(lat, lon);
              }
              return GeoBoundaryResult(
                polygons: polys,
                centerPoint: center ?? calculateInteriorMidpoint(polys),
                displayName: cleanVillage.isNotEmpty
                    ? 'Desa $cleanVillage, Kec. $cleanDist'
                    : 'Kecamatan $cleanDist, $cleanReg',
              );
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Nominatim search error: $e');
    }

    // 3. Fallback to default Kecamatan SUMBER WRINGIN polygon
    return GeoBoundaryResult(
      polygons: [sumberWringinPolygon],
      centerPoint: latitude != null && longitude != null
          ? LatLng(latitude, longitude)
          : const LatLng(-7.98481, 113.99405),
      displayName: 'Kecamatan $subDistrict, $regency',
    );
  }

  static bool isPointInPolygons(LatLng pt, List<List<LatLng>> polys) {
    return _isPointInPolygons(pt, polys);
  }

  /// Mengambil koordinat acuan sebaran pin pasien di sekitar titik tengah desa.
  /// Bila [polygons] diberikan, titik akan dipastikan tetap berada di dalam poligon desa.
  static LatLng spreadPointAroundCenter(
    LatLng center,
    String seedKey, {
    List<List<LatLng>>? polygons,
  }) {
    final hash =
        seedKey.codeUnits.fold<int>(0, (acc, c) => (acc * 31 + c) & 0xFFFF);
    final baseAngle = ((hash % 12) / 12.0) * 2 * math.pi;

    if (polygons == null || polygons.isEmpty) {
      final radius = 0.0024 + ((hash ~/ 12) % 3) * 0.0008;
      return LatLng(
        center.latitude + math.sin(baseAngle) * radius,
        center.longitude + math.cos(baseAngle) * radius,
      );
    }

    const radii = [0.0032, 0.0022, 0.0014, 0.0008];
    for (final r in radii) {
      for (int step = 0; step < 8; step++) {
        final angle = baseAngle + step * (math.pi / 4);
        final candidate = LatLng(
          center.latitude + math.sin(angle) * r,
          center.longitude + math.cos(angle) * r,
        );
        if (_isPointInPolygons(candidate, polygons)) {
          return candidate;
        }
      }
    }
    return center;
  }

  static List<List<LatLng>> _extractPolygonsFromGeoJson(
    Map<String, dynamic> geojson,
  ) {
    List<List<LatLng>> results = [];
    final type = geojson['type'];

    if (type == 'FeatureCollection' && geojson['features'] is List) {
      for (final f in geojson['features']) {
        if (f is Map) {
          results.addAll(
            _extractPolygonsFromGeoJson(Map<String, dynamic>.from(f)),
          );
        }
      }
      return results;
    }

    if (type == 'Feature' && geojson['geometry'] is Map) {
      return _extractPolygonsFromGeoJson(
        Map<String, dynamic>.from(geojson['geometry']),
      );
    }

    final coords = geojson['coordinates'];
    if (coords == null) return results;

    if (type == 'Polygon' && coords is List) {
      if (coords.isNotEmpty && coords.first is List) {
        final List<LatLng> ring = [];
        for (final pt in coords.first) {
          if (pt is List && pt.length >= 2) {
            final double lng = (pt[0] as num).toDouble();
            final double lat = (pt[1] as num).toDouble();
            ring.add(LatLng(lat, lng));
          }
        }
        if (ring.isNotEmpty) results.add(ring);
      }
    } else if (type == 'MultiPolygon' && coords is List) {
      for (final poly in coords) {
        if (poly is List && poly.isNotEmpty && poly.first is List) {
          final List<LatLng> ring = [];
          for (final pt in poly.first) {
            if (pt is List && pt.length >= 2) {
              final double lng = (pt[0] as num).toDouble();
              final double lat = (pt[1] as num).toDouble();
              ring.add(LatLng(lat, lng));
            }
          }
          if (ring.isNotEmpty) results.add(ring);
        }
      }
    }
    return results;
  }
}
