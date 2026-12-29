import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'metric_card.dart';

/// Ringkasan monitoring per bagian/wilayah untuk ditampilkan seragam pada
/// collapsible card maupun ringkasan peta.
class WilayahMonitoringSummary {
  final String wilayah;
  final int affectedCount;
  final int totalCount;
  final String affectedLabel;
  final String totalLabel;
  final Color statusColor;
  final List<String> detailChips;
  final List<String> highlightedNames;
  final String? addressSummary;

  const WilayahMonitoringSummary({
    required this.wilayah,
    required this.affectedCount,
    required this.totalCount,
    required this.affectedLabel,
    required this.totalLabel,
    required this.statusColor,
    this.detailChips = const [],
    this.highlightedNames = const [],
    this.addressSummary,
  });

  double get percentage =>
      totalCount == 0 ? 0.0 : (affectedCount / totalCount) * 100.0;
}

/// Definisi kartu metrik teratas pada [WilayahMonitoringPanel].
class WilayahOverviewMetric {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const WilayahOverviewMetric({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });
}

/// Item chip ringkas wilayah untuk ditampilkan di bawah peta dengan tombol Show More.
class WilayahChipItem {
  final String wilayah;
  final String label;
  final Color color;

  const WilayahChipItem({
    required this.wilayah,
    required this.label,
    required this.color,
  });
}

/// Strip chip ringkasan wilayah (default menampilkan [initialLimit] wilayah
/// paling berisiko, dengan tombol Show More untuk menampilkan sisanya).
class WilayahChipStrip extends StatelessWidget {
  final String title;
  final List<WilayahChipItem> items;
  final String? selectedWilayah;
  final ValueChanged<String>? onSelectWilayah;
  final bool showAll;
  final VoidCallback onToggleShowAll;
  final int initialLimit;
  final Color textColor;
  final Color subtitleColor;
  final Color accentColor;

  const WilayahChipStrip({
    super.key,
    required this.title,
    required this.items,
    required this.selectedWilayah,
    required this.onSelectWilayah,
    required this.showAll,
    required this.onToggleShowAll,
    this.initialLimit = 4,
    required this.textColor,
    required this.subtitleColor,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    final hasMore = items.length > initialLimit;
    final visible = (!showAll && hasMore)
        ? items.take(initialLimit).toList()
        : items;
    final remaining = items.length - visible.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.outfit(
            fontSize: 9.5,
            fontWeight: FontWeight.w900,
            color: subtitleColor,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ...visible.map((item) {
              final isSelected =
                  selectedWilayah != null &&
                  selectedWilayah!.toLowerCase() == item.wilayah.toLowerCase();
              return InkWell(
                onTap: onSelectWilayah != null
                    ? () => onSelectWilayah!(item.wilayah)
                    : null,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? item.color.withValues(alpha: 0.18)
                        : item.color.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? item.color
                          : item.color.withValues(alpha: 0.35),
                      width: isSelected ? 1.6 : 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.pin_drop_rounded,
                        size: 13,
                        color: item.color,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        item.label,
                        style: GoogleFonts.outfit(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: isSelected ? item.color : textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
            if (hasMore)
              InkWell(
                onTap: onToggleShowAll,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        showAll
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 14,
                        color: accentColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        showAll
                            ? 'Tampilkan 4 Teratas'
                            : 'Show More (+$remaining Wilayah)',
                        style: GoogleFonts.outfit(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: accentColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Panel monitoring wilayah yang dapat dipakai ulang di dalam
/// [CustomCollapsibleCard] pada halaman daftar pasien Anak/Stunting maupun Ibu Hamil.
/// Secara default menampilkan [initialVisibleCount] wilayah paling berisiko
/// dengan tombol Show More untuk melihat seluruh wilayah.
class WilayahMonitoringPanel extends StatefulWidget {
  final List<WilayahOverviewMetric> overviewMetrics;
  final List<WilayahMonitoringSummary> areaSummaries;
  final String sectionTitle;
  final String emptyMessage;
  final String? selectedWilayah;
  final ValueChanged<String>? onSelectWilayah;
  final int initialVisibleCount;
  final Color cardBgColor;
  final Color borderColor;
  final Color textColor;
  final Color subtitleColor;
  final Color accentColor;
  final bool isDark;
  final bool isMobile;

  const WilayahMonitoringPanel({
    super.key,
    required this.overviewMetrics,
    required this.areaSummaries,
    required this.sectionTitle,
    this.emptyMessage = 'Belum ada data monitoring wilayah.',
    this.selectedWilayah,
    this.onSelectWilayah,
    this.initialVisibleCount = 4,
    required this.cardBgColor,
    required this.borderColor,
    required this.textColor,
    required this.subtitleColor,
    required this.accentColor,
    required this.isDark,
    required this.isMobile,
  });

  @override
  State<WilayahMonitoringPanel> createState() => _WilayahMonitoringPanelState();
}

class _WilayahMonitoringPanelState extends State<WilayahMonitoringPanel> {
  bool _showAllAreas = false;

  @override
  Widget build(BuildContext context) {
    final innerBg = widget.isDark
        ? const Color(0xFF1B1B26)
        : const Color(0xFFF8FAFC);

    final hasMore = widget.areaSummaries.length > widget.initialVisibleCount;
    final visibleAreas = (!_showAllAreas && hasMore)
        ? widget.areaSummaries.take(widget.initialVisibleCount).toList()
        : widget.areaSummaries;
    final remainingCount = widget.areaSummaries.length - visibleAreas.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.overviewMetrics.isNotEmpty) ...[
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: widget.isMobile ? 2 : 4,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: widget.isMobile ? 1.45 : 1.75,
            children: widget.overviewMetrics
                .map(
                  (m) => MetricCard(
                    icon: m.icon,
                    label: m.label,
                    count: m.value,
                    subtitleColor: widget.subtitleColor,
                    countColor: m.color,
                    cardBgColor: innerBg,
                    borderColor: widget.borderColor,
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),
        ],

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                widget.sectionTitle,
                style: GoogleFonts.outfit(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: widget.subtitleColor,
                  letterSpacing: 0.6,
                ),
              ),
            ),
            if (widget.selectedWilayah != null &&
                widget.selectedWilayah!.isNotEmpty &&
                widget.onSelectWilayah != null)
              InkWell(
                onTap: () => widget.onSelectWilayah!(widget.selectedWilayah!),
                borderRadius: BorderRadius.circular(100),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: widget.accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(
                      color: widget.accentColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    'Reset Filter Wilayah (${widget.selectedWilayah})',
                    style: GoogleFonts.outfit(
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      color: widget.accentColor,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),

        if (widget.areaSummaries.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: innerBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: widget.borderColor),
            ),
            child: Text(
              widget.emptyMessage,
              style: GoogleFonts.outfit(
                fontSize: 11,
                color: widget.subtitleColor,
              ),
            ),
          )
        else ...[
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: widget.isMobile ? 1 : 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              mainAxisExtent: widget.isMobile ? 176 : 172,
            ),
            itemCount: visibleAreas.length,
            itemBuilder: (context, index) {
              final area = visibleAreas[index];
              final isSelected =
                  widget.selectedWilayah != null &&
                  widget.selectedWilayah!.toLowerCase() ==
                      area.wilayah.toLowerCase();
              final pct = area.percentage.clamp(0.0, 100.0);

              return InkWell(
                onTap: widget.onSelectWilayah != null
                    ? () => widget.onSelectWilayah!(area.wilayah)
                    : null,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: innerBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected
                          ? widget.accentColor
                          : area.affectedCount > 0
                          ? area.statusColor.withValues(alpha: 0.4)
                          : widget.borderColor,
                      width: isSelected ? 1.8 : 1.0,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: area.statusColor.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.location_on_rounded,
                              size: 14,
                              color: area.statusColor,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              area.wilayah,
                              style: GoogleFonts.outfit(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: widget.textColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: area.statusColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: Text(
                              '${pct.toStringAsFixed(1)}%',
                              style: GoogleFonts.outfit(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                color: area.statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${area.affectedCount} ${area.affectedLabel} dari ${area.totalCount} ${area.totalLabel}',
                            style: GoogleFonts.outfit(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: widget.textColor,
                            ),
                          ),
                          if (widget.onSelectWilayah != null)
                            Text(
                              isSelected ? 'Terfilter ✓' : 'Filter ➔',
                              style: GoogleFonts.outfit(
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                                color: isSelected
                                    ? widget.accentColor
                                    : widget.subtitleColor,
                              ),
                            ),
                        ],
                      ),

                      ClipRRect(
                        borderRadius: BorderRadius.circular(100),
                        child: LinearProgressIndicator(
                          value: (pct / 100.0).clamp(0.0, 1.0),
                          minHeight: 7,
                          backgroundColor: widget.borderColor.withValues(
                            alpha: 0.35,
                          ),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            area.statusColor,
                          ),
                        ),
                      ),

                      if (area.detailChips.isNotEmpty)
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: area.detailChips.take(3).map((chip) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: widget.cardBgColor,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: widget.borderColor),
                              ),
                              child: Text(
                                chip,
                                style: GoogleFonts.outfit(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w600,
                                  color: widget.subtitleColor,
                                ),
                              ),
                            );
                          }).toList(),
                        ),

                      if (area.addressSummary != null &&
                          area.addressSummary!.trim().isNotEmpty)
                        Tooltip(
                          message: area.addressSummary!,
                          child: Row(
                            children: [
                              Icon(
                                Icons.home_outlined,
                                size: 11,
                                color: widget.subtitleColor,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  'Alamat: ${area.addressSummary}',
                                  style: GoogleFonts.outfit(
                                    fontSize: 9,
                                    color: widget.subtitleColor,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),

                      if (area.highlightedNames.isNotEmpty)
                        Text(
                          'Terdampak: ${area.highlightedNames.join(', ')}',
                          style: GoogleFonts.outfit(
                            fontSize: 9.5,
                            color: area.statusColor,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      else
                        Text(
                          area.totalCount == 0
                              ? 'Belum ada pasien terdata di wilayah ini.'
                              : 'Tidak ada kasus berisiko terdeteksi di wilayah ini.',
                          style: GoogleFonts.outfit(
                            fontSize: 9.5,
                            color: widget.subtitleColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (hasMore) ...[
            const SizedBox(height: 12),
            Center(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                    color: widget.accentColor.withValues(alpha: 0.45),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(100),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 9,
                  ),
                ),
                onPressed: () {
                  setState(() {
                    _showAllAreas = !_showAllAreas;
                  });
                },
                icon: Icon(
                  _showAllAreas
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 16,
                  color: widget.accentColor,
                ),
                label: Text(
                  _showAllAreas
                      ? 'Tampilkan ${widget.initialVisibleCount} Wilayah Paling Berisiko'
                      : 'Show More (+$remainingCount Wilayah Lainnya)',
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: widget.accentColor,
                  ),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}
