import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:mapotech/shared/geo_boundary_service.dart';
import 'package:mapotech/shared/widgets/revgeo_wilayah_map_widget.dart';
import 'package:mapotech/shared/widgets/wilayah_monitoring_panel.dart';
import '../data/vitascale_models.dart';
import '../data/wilayah_monitoring_models.dart';

/// Custom Map Card for VitaScale Child & Infant Geotagging + Stunting Area Monitoring.
///
/// Integrates RevGeo API and Leaflet Map for spatial distribution of
/// pediatric patients, anthropometric screening targets, and stunting prevalence
/// per area/wilayah.
class VitaScaleChildMapCard extends StatefulWidget {
  final List<ChildProfile> children;
  final List<ChildMonitoringItem> monitoringItems;
  final List<WilayahStuntingStats> wilayahStats;
  final List<RevGeoVillageData> revGeoVillages;
  final String province;
  final String district;
  final String subDistrict;
  final String? selectedWilayah;
  final ValueChanged<String>? onSelectWilayah;
  final Color cardBgColor;
  final Color borderColor;
  final Color textColor;
  final Color subtitleColor;
  final Color themeAccent;
  final bool isDark;
  final bool isMobile;
  final bool isEn;

  const VitaScaleChildMapCard({
    super.key,
    required this.children,
    this.monitoringItems = const [],
    this.wilayahStats = const [],
    this.revGeoVillages = const [],
    this.province = 'JAWA TIMUR',
    this.district = 'KABUPATEN BONDOWOSO',
    this.subDistrict = 'SUMBER WRINGIN',
    this.selectedWilayah,
    this.onSelectWilayah,
    required this.cardBgColor,
    required this.borderColor,
    required this.textColor,
    required this.subtitleColor,
    required this.themeAccent,
    required this.isDark,
    required this.isMobile,
    this.isEn = false,
  });

  @override
  State<VitaScaleChildMapCard> createState() => _VitaScaleChildMapCardState();
}

class _VitaScaleChildMapCardState extends State<VitaScaleChildMapCard> {
  // 'all' = Ringkasan Wilayah + Pin Anak, 'area' = Ringkasan Wilayah, 'stunting' = Hanya Anak Stunting
  String _mapMode = 'all';
  bool _showAllWilayah = false;

  List<WilayahStuntingStats> get _visibleWilayahStats {
    if (widget.wilayahStats.isEmpty) return const [];
    if (widget.selectedWilayah != null) {
      final selKey = GeoBoundaryService.normalizePlaceKey(
        widget.selectedWilayah!,
      );
      return widget.wilayahStats
          .where(
            (w) => GeoBoundaryService.normalizePlaceKey(w.wilayah) == selKey,
          )
          .toList();
    }
    if (!_showAllWilayah && widget.wilayahStats.length > 4) {
      return widget.wilayahStats.take(4).toList();
    }
    return widget.wilayahStats;
  }

  Widget _buildLegendBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: GoogleFonts.outfit(
          fontSize: 9,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _buildModeChip(String mode, String label) {
    final active = _mapMode == mode;
    return InkWell(
      onTap: () => setState(() => _mapMode = mode),
      borderRadius: BorderRadius.circular(100),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? widget.themeAccent
              : widget.themeAccent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: active
                ? widget.themeAccent
                : widget.themeAccent.withValues(alpha: 0.25),
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.outfit(
            fontSize: 9.5,
            fontWeight: FontWeight.bold,
            color: active ? Colors.white : widget.themeAccent,
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _buildMarkers() {
    final markers = <Map<String, dynamic>>[];
    final visibleAreas = _visibleWilayahStats;
    final visibleAreaKeys = visibleAreas
        .map((w) => GeoBoundaryService.normalizePlaceKey(w.wilayah))
        .toSet();

    if (_mapMode != 'area') {
      if (widget.monitoringItems.isNotEmpty) {
        final filteredPins = <ChildMonitoringItem>[];
        for (final item in widget.monitoringItems) {
          final itemKey = GeoBoundaryService.normalizePlaceKey(item.wilayah);
          if (widget.selectedWilayah != null) {
            final targetKey = GeoBoundaryService.normalizePlaceKey(
              widget.selectedWilayah!,
            );
            final matched =
                itemKey == targetKey ||
                itemKey.startsWith(targetKey) ||
                targetKey.startsWith(itemKey);
            if (!matched) continue;
          } else if (visibleAreaKeys.isNotEmpty &&
              _mapMode != 'stunting' &&
              !visibleAreaKeys.any(
                (k) =>
                    k == itemKey ||
                    k.startsWith(itemKey) ||
                    itemKey.startsWith(k),
              )) {
            continue;
          }
          if (_mapMode == 'stunting' && !item.isStunting) {
            continue;
          }
          filteredPins.add(item);
        }

        // Batasi jumlah pin individual di peta agar tetap responsif saat ribuan anak terdata
        final stuntedPins = filteredPins
            .where((i) => i.isStunting)
            .take(80)
            .toList();
        final nonStuntedPins = filteredPins
            .where((i) => !i.isStunting)
            .take(40)
            .toList();
        final displayPins = [...stuntedPins, ...nonStuntedPins];

        for (final item in displayPins) {
          final c = item.child;
          final revGeoMatch = GeoBoundaryService.findVillageBoundary(
            widget.revGeoVillages,
            item.wilayah,
            preferredDistrict: widget.subDistrict,
          );
          final pinPos = revGeoMatch != null
              ? GeoBoundaryService.spreadPointAroundCenter(
                  revGeoMatch.centerPoint,
                  c.nik != '-' ? c.nik : c.id,
                  polygons: revGeoMatch.polygons,
                )
              : LatLng(c.latitude, c.longitude);
          final colorHex = item.isSevereStunting
              ? '#E74C3C'
              : (item.isStunting
                    ? '#E67E22'
                    : (item.hasScreening ? '#27AE60' : '#3498DB'));

          markers.add({
            'lat': pinPos.latitude,
            'lng': pinPos.longitude,
            'title': '${c.gender == 'L' ? '👦' : '👧'} ${c.name} (${c.ageLabel})',
            'subtitle': 'TB/U: ${item.statusStunting} • ${item.wilayah}',
            'info':
                '• Status Stunting: ${item.statusStunting}<br/>• Status Gizi: ${item.statusGizi}${item.lilaCm != null ? '<br/>• LiLA: ${item.lilaCm!.toStringAsFixed(1)} cm' : ''}<br/>• Wali: ${c.parentName}<br/>• NIK: ${c.nik}',
            'details': '📍 ${c.address}',
            'color': colorHex,
          });
        }
      } else {
        for (final c in widget.children) {
          final wilayah = extractWilayahFromAddress(c.address);
          final revGeoMatch = GeoBoundaryService.findVillageBoundary(
            widget.revGeoVillages,
            wilayah,
            preferredDistrict: widget.subDistrict,
          );
          final pinPos = revGeoMatch != null
              ? GeoBoundaryService.spreadPointAroundCenter(
                  revGeoMatch.centerPoint,
                  c.nik != '-' ? c.nik : c.id,
                  polygons: revGeoMatch.polygons,
                )
              : LatLng(c.latitude, c.longitude);
          final colorHex = c.isUnder24Months
              ? '#3498DB'
              : (c.isBalita ? '#1ABC9C' : '#E67E22');

          markers.add({
            'lat': pinPos.latitude,
            'lng': pinPos.longitude,
            'title': '${c.gender == 'L' ? '👦' : '👧'} ${c.name} (${c.ageLabel})',
            'subtitle': c.isUnder24Months
                ? 'Bayi < 24 Bln (PB Telentang)'
                : 'Anak ≥ 24 Bln (TB Berdiri)',
            'info':
                '• Mode Antropometri: ${c.defaultMode.code} (${c.defaultMode.label})<br/>• Wali: ${c.parentName}<br/>• NIK: ${c.nik}<br/>• Kategori: ${c.isBalita ? 'Balita (< 5 Thn)' : 'Anak (≥ 5 Thn)'}',
            'details': '📍 ${c.address}',
            'color': colorHex,
          });
        }
      }
    }

    if (_mapMode != 'stunting' && visibleAreas.isNotEmpty) {
      for (final w in visibleAreas) {
        final impactedItems = w.items.where((i) => i.isStunting).toList();
        final impactedDetails = impactedItems
            .map((i) => '${i.child.name} (${i.statusStunting} • ${i.child.address})')
            .toList();
        final allAddresses = w.items
            .map((i) => i.child.address)
            .toSet()
            .take(2)
            .join('; ');
        markers.add({
          'markerType': 'area',
          'areaName': w.wilayah,
          'lat': w.centerLat,
          'lng': w.centerLng,
          'badgeLabel':
              '${w.wilayah} • ${w.stuntingCount}/${w.totalChildren} (${w.percentage.toStringAsFixed(0)}%)',
          'title': '📊 Wilayah ${w.wilayah}',
          'subtitle':
              'Stunting: ${w.stuntingCount} dari ${w.totalChildren} anak (${w.percentage.toStringAsFixed(1)}%)',
          'info':
              '• Total Anak Terdata: ${w.totalChildren} anak<br/>• Terindikasi Stunting: ${w.stuntingCount} anak (${w.severeStuntingCount} Sangat Pendek, ${w.mildStuntingCount} Pendek)<br/>• Status Normal: ${w.normalCount} anak<br/>• Persentase Stunting: ${w.percentage.toStringAsFixed(1)}%',
          'details': impactedDetails.isNotEmpty
              ? '⚠️ Terdampak: ${impactedDetails.join(' | ')}'
              : (allAddresses.isNotEmpty
                    ? '📍 Alamat: $allAddresses'
                    : '📍 Wilayah Kec. ${widget.subDistrict} (${w.wilayah})'),
          'color': w.severityHex,
        });
      }
    }

    return markers;
  }

  List<({List<List<LatLng>> polygons, Color color})> _buildExtraAreaPolygons() {
    if (widget.revGeoVillages.isEmpty || _visibleWilayahStats.isEmpty) {
      return const [];
    }
    final overlays = <({List<List<LatLng>> polygons, Color color})>[];
    for (final w in _visibleWilayahStats) {
      final match = GeoBoundaryService.findVillageBoundary(
        widget.revGeoVillages,
        w.wilayah,
        preferredDistrict: widget.subDistrict,
      );
      if (match != null && match.polygons.isNotEmpty) {
        overlays.add((polygons: match.polygons, color: w.severityColor));
      }
    }
    return overlays;
  }

  @override
  Widget build(BuildContext context) {
    final markers = _buildMarkers();
    final extraPolygons = _buildExtraAreaPolygons();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: widget.cardBgColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: widget.borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: widget.isDark ? 0.2 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Bar with Icon, Title, and Legend Badges
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: widget.themeAccent.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.location_on_rounded,
                        size: 20,
                        color: widget.themeAccent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PETA SEBARAN STUNTING & PASIEN ANAK',
                            style: GoogleFonts.outfit(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: widget.textColor,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Pemetaan titik stunting per wilayah (jumlah terdampak dari total anak & persentase) beserta geotagging balita',
                            style: GoogleFonts.outfit(
                              fontSize: 10,
                              color: widget.subtitleColor,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (!widget.isMobile) ...[
                const SizedBox(width: 12),
                Row(
                  children: [
                    _buildLegendBadge(
                      '🔴 Sangat Pendek',
                      const Color(0xFFE74C3C),
                    ),
                    const SizedBox(width: 6),
                    _buildLegendBadge('🟠 Pendek', const Color(0xFFE67E22)),
                    const SizedBox(width: 6),
                    _buildLegendBadge('🟢 Normal', const Color(0xFF27AE60)),
                  ],
                ),
              ],
            ],
          ),

          if (widget.isMobile) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _buildLegendBadge('🔴 Sangat Pendek', const Color(0xFFE74C3C)),
                _buildLegendBadge('🟠 Pendek', const Color(0xFFE67E22)),
                _buildLegendBadge('🟢 Normal', const Color(0xFF27AE60)),
              ],
            ),
          ],

          if (widget.wilayahStats.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _buildModeChip('all', 'Semua Pin + Wilayah'),
                _buildModeChip('area', 'Ringkasan Wilayah'),
                _buildModeChip('stunting', 'Hanya Kasus Stunting'),
              ],
            ),
          ],

          const SizedBox(height: 14),

          // RevGeo Wilayah Map Widget with Interactive Boundary, Area Summaries & Child Pins
          RevGeoWilayahMapWidget(
            initialProvince: widget.province,
            initialDistrict: widget.district,
            initialSubDistrict: widget.subDistrict,
            initialVillage: widget.selectedWilayah ?? '',
            fieldBg: widget.isDark
                ? const Color(0xFF141824)
                : const Color(0xFFF1F5F9),
            textColor: widget.textColor,
            subtitleColor: widget.subtitleColor,
            borderColor: widget.borderColor,
            dropdownColor: widget.isDark
                ? const Color(0xFF1B1B1E)
                : Colors.white,
            themeAccent: widget.themeAccent,
            isDark: widget.isDark,
            isEn: widget.isEn,
            height: 420,
            showOnlyMap: true,
            markers: markers,
            extraAreaPolygons: extraPolygons,
            onMarkerTap: (markerData) {
              if (markerData['markerType'] == 'area' &&
                  markerData['areaName'] != null &&
                  widget.onSelectWilayah != null) {
                widget.onSelectWilayah!(markerData['areaName'].toString());
              }
            },
            onChanged: (_, _, _, _) {},
          ),

          if (widget.wilayahStats.isNotEmpty) ...[
            const SizedBox(height: 14),
            WilayahChipStrip(
              title:
                  'RINGKASAN STUNTING PER BAGIAN WILAYAH (4 PALING BERISIKO • KLIK UNTUK FILTER)',
              items: widget.wilayahStats
                  .map(
                    (w) => WilayahChipItem(
                      wilayah: w.wilayah,
                      label:
                          '${w.wilayah}: ${w.stuntingCount}/${w.totalChildren} (${w.percentage.toStringAsFixed(1)}%)',
                      color: w.severityColor,
                    ),
                  )
                  .toList(),
              selectedWilayah: widget.selectedWilayah,
              onSelectWilayah: widget.onSelectWilayah,
              showAll: _showAllWilayah,
              onToggleShowAll: () =>
                  setState(() => _showAllWilayah = !_showAllWilayah),
              textColor: widget.textColor,
              subtitleColor: widget.subtitleColor,
              accentColor: widget.themeAccent,
            ),
          ],
        ],
      ),
    );
  }
}
