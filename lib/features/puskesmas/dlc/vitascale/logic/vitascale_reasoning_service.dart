import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import '../data/vitascale_api_service.dart';

/// Hasil analisis penalaran klinis (Clinical Reasoning) dari AI Reasoning Model
class VitaScaleReasoningResult {
  final String reasoningSummary;
  final List<String> chainOfThoughtSteps;
  final String riskAndEtiology;
  final String nutritionalIntervention;
  final String medicalProtocol;
  final String parentEducation;
  final DateTime generatedAt;
  final String modelUsed;

  const VitaScaleReasoningResult({
    required this.reasoningSummary,
    required this.chainOfThoughtSteps,
    required this.riskAndEtiology,
    required this.nutritionalIntervention,
    required this.medicalProtocol,
    required this.parentEducation,
    required this.generatedAt,
    this.modelUsed = 'gemini-3.6-flash',
  });

  factory VitaScaleReasoningResult.fromMap(Map<String, dynamic> map, {String model = 'gemini-3.6-flash'}) {
    final rawSteps = map['chain_of_thought_steps'] ?? map['chainOfThoughtSteps'];
    List<String> steps = [];
    if (rawSteps is List) {
      steps = rawSteps.map((e) => e.toString()).toList();
    }

    return VitaScaleReasoningResult(
      reasoningSummary: map['reasoning_summary']?.toString() ??
          map['reasoningSummary']?.toString() ??
          'Analisis status pertumbuhan menunjukkan kesesuaian dengan parameter antropometri Buku KIA 2024.',
      chainOfThoughtSteps: steps.isNotEmpty
          ? steps
          : [
              'Memeriksa z-score dan kurva standar WHO 2006 / Buku KIA 2024 untuk usia dan jenis kelamin balita.',
              'Mengevaluasi kesesuaian rasio berat terhadap tinggi badan (BB/TB).',
              'Menilai risiko defisit pertumbuhan linier jangka panjang (TB/U).',
            ],
      riskAndEtiology: map['risk_and_etiology']?.toString() ??
          map['riskAndEtiology']?.toString() ??
          'Perlu evaluasi asupan energi, kecukupan protein hewani harian, dan riwayat infeksi berulang.',
      nutritionalIntervention: map['nutritional_intervention']?.toString() ??
          map['nutritionalIntervention']?.toString() ??
          'Tingkatkan asupan protein hewani harian (1 butir telur/hari, ikan lokal, daging/hati ayam) dan pastikan tekstur MP-ASI adekuat sesuai usia (Buku KIA 2024).',
      medicalProtocol: map['medical_protocol']?.toString() ??
          map['medicalProtocol']?.toString() ??
          'Jadwalkan pemantauan berat dan tinggi badan dalam 14-30 hari di Puskesmas/Posyandu. Waspadai indikasi rujukan jika terjadi weight faltering (2T) atau BGM.',
      parentEducation: map['parent_education']?.toString() ??
          map['parentEducation']?.toString() ??
          'Tetap berikan stimulasi tumbuh kembang yang hangat, jaga sanitasi lingkungan, serta utamakan protein hewani di setiap porsi makan anak.',
      generatedAt: DateTime.now(),
      modelUsed: model,
    );
  }
}

/// Service untuk memanggil Reasoning Model (Gemini 3.6 Flash)
class VitaScaleReasoningService {
  static const String _fallbackApiKey = '';

  // ─── In-memory cache ───────────────────────────────────────────────────────
  // Key = hash dari parameter input (nama + usia + BB + TB + label MLP).
  // Cache berlaku selama sesi app aktif (bukan persisten) untuk mencegah
  // request duplikat saat user tap "Reasoning" berulang pada pasien yang sama.
  static final Map<String, VitaScaleReasoningResult> _cache = {};

  static String _cacheKey({
    required String childName,
    required double ageMonths,
    required double weightKg,
    required double heightCm,
    double? lilaCm,
    required String giziBbtb,
    required String stuntingTbu,
    required String language,
  }) =>
      '${childName.trim().toLowerCase()}'
      '|${ageMonths.toStringAsFixed(1)}'
      '|${weightKg.toStringAsFixed(2)}'
      '|${heightCm.toStringAsFixed(1)}'
      '|${lilaCm != null ? lilaCm.toStringAsFixed(1) : ''}'
      '|${giziBbtb.toLowerCase()}'
      '|${stuntingTbu.toLowerCase()}'
      '|$language';

  // ─── Retry & Multi-Model Failover config ──────────────────────────────────
  // Urutan model LLM: utamakan gemini-3.6-flash; bila server mengalami lonjakan
  // beban (HTTP 503) atau rate-limit (HTTP 429), failover otomatis ke seri
  // Flash-Lite agar tetap menggunakan penalaran LLM live sebelum jatuh ke rule-based.
  static const List<String> _candidateModels = [
    'gemini-3.6-flash',
    'gemini-3.5-flash-lite',
    'gemini-3.1-flash-lite',
  ];
  static const int _maxRetriesPerModel = 2;
  static const int _baseDelaySeconds = 3;

  /// Menganalisis hasil klasifikasi MLP dengan model penalaran klinis
  static Future<VitaScaleReasoningResult> generateReasoning({
    required String childName,
    required String genderLabel,
    required double ageMonths,
    required double weightKg,
    required double heightCm,
    required HasilSmartGrowthBalita mlpResult,
    double? waistCm,
    double? lilaCm,
    double? headCircumferenceCm,
    String? measurementMethod,
    bool? receivedVitA,
    bool? receivedDeworming,
    String language = 'id',
    bool forceRefresh = false,
  }) async {
    // ── 1. Cek cache terlebih dahulu (kecuali forceRefresh = true) ───────────
    final key = _cacheKey(
      childName: childName,
      ageMonths: ageMonths,
      weightKg: weightKg,
      heightCm: heightCm,
      lilaCm: lilaCm,
      giziBbtb: mlpResult.kategoriGiziBbtb,
      stuntingTbu: mlpResult.kategoriStuntingTbu,
      language: language,
    );
    if (!forceRefresh && _cache.containsKey(key)) {
      debugPrint('[VitaScaleReasoning] Cache HIT → $key');
      return _cache[key]!;
    }

    final apiKey = (dotenv.env['GEMINI_API_KEY'] != null &&
            dotenv.env['GEMINI_API_KEY']!.isNotEmpty)
        ? dotenv.env['GEMINI_API_KEY']!
        : _fallbackApiKey;

    final isEn = language == 'en';
    final langDirective = isEn
        ? 'MANDATORY LANGUAGE: ENGLISH. The user interface language is set to ENGLISH. You MUST provide the response, chain of thought, and clinical recommendations in ENGLISH. All values for keys in the JSON must be in fluent English.'
        : 'BAHASA RESPON: WAJIB BAHASA INDONESIA. Pengguna menggunakan Bahasa Indonesia. Seluruh isi nilai pada JSON wajib dalam Bahasa Indonesia yang formal, terstruktur, dan berbasis bukti.';

    final systemInstruction = Content.system('''
Anda adalah Dokter Spesialis Anak Konsultan Tumbuh Kembang & Ahli Gizi Klinis di sistem MAPOTECH VitaScale terintegrasi SATUSEHAT Kemenkes RI.
Tugas Anda adalah melakukan Clinical Reasoning (Penalaran Klinis Berbasis Bukti) terhadap data skrining balita dan hasil klasifikasi Machine Learning (Keras MLP).

$langDirective

STANDAR ACUAN RESMI:
1. Buku KIA (Kesehatan Ibu dan Anak) Edisi 2024 - Kementerian Kesehatan RI (Bagian Kesehatan & Tumbuh Kembang Balita)
2. Standar Interoperabilitas Antropometri Anak SATUSEHAT Kemenkes RI (FHIR R4 / LOINC & SNOMED CT)
3. Permenkes RI No. 2 Tahun 2020 tentang Standar Antropometri Anak
4. WHO Child Growth Standards (2006)
5. Pedoman Pencegahan dan Tata Laksana Gizi Buruk pada Balita Kemenkes RI

ATURAN KLINIS MUTLAK (GOLDEN RULES BUKU KIA 2024 & SATUSEHAT) - TIDAK BOLEH DILANGGAR:
1. ATURAN CARA PENGUKURAN ANTROPOMETRI BAKU (BUKU KIA 2024 HAL 48):
   - Balita usia < 24 bulan: Diukur Panjang Badan Telentang (PB / Infantometer). Jika diukur berdiri, hasil dikoreksi +0.7 cm.
   - Balita usia ≥ 24 bulan: Diukur Tinggi Badan Berdiri (TB / Stadiometer). Jika diukur telentang, hasil dikoreksi -0.7 cm.
   - Lingkar Kepala (LK): Diplot pada Kurva Nellhaus (Buku KIA) untuk deteksi mikrosefali (<-2 SD) atau makrosefali (>+2 SD).
   - Lingkar Lengan Atas (LiLA): Pita warna Merah (<11.5 cm = gizi buruk), Kuning (11.5-12.5 cm = gizi kurang), Hijau (>12.5 cm = normal).

2. ATURAN PEMBERIAN MAKAN & MP-ASI SESUAI KELOMPOK USIA:
   - Usia 0 - 6 bulan:
     * HANYA ASI Eksklusif sesering mungkin (on demand, minimal 8 kali sehari).
     * DILARANG merekomendasikan makanan padat/MP-ASI, air putih, teh, madu, atau susu formula tanpa instruksi medis dokter spesialis.
   - Usia 6 - 8 bulan:
     * Tekstur: Bubur lumat/kental (puree/mashed), tidak encer (tidak mudah tumpah saat sendok dimiringkan).
     * Frekuensi: 2-3 kali makan besar + 1-2 kali selingan ASI/buah.
     * Porsi: Mulai 2-3 sendok makan bertahap hingga 1/2 mangkuk ukuran 250 ml (125 ml) tiap kali makan.
     * Komposisi: Wajib Protein Hewani (telur, hati ayam, ikan, daging) + Lemak Tambahan (santan/minyak/mentega untuk densitas energi). Sayur dan buah hanya perkenalan porsi kecil.
   - Usia 9 - 11 bulan:
     * Tekstur: Makanan lembek, cincang halus (minced), cincang kasar (chopped), atau finger food yang bisa digenggam anak.
     * Frekuensi: 3-4 kali makan besar + 1-2 kali selingan bergizi.
     * Porsi: 1/2 hingga 3/4 mangkuk ukuran 250 ml (125-187 ml).
     * Komposisi: Padat protein hewani di setiap porsi makan.
   - Usia 12 - 23 bulan:
     * Tekstur: Makanan keluarga (dihaluskan bila perlu).
     * Frekuensi: 3-4 kali makan besar + 1-2 kali selingan bergizi + lanjutkan ASI sampai usia 2 tahun.
     * Porsi: 3/4 hingga 1 mangkuk penuh ukuran 250 ml (187-250 ml).
   - Usia 24 - 59 bulan:
     * Pola makan keluarga gizi seimbang mengacu prinsip "Isi Piringku Balita" (1/3 karbohidrat, 1/3 protein hewani kaya zat besi, 1/3 sayur & buah padat nutrisi).

3. PRIORITAS PROTEIN HEWANI (INTERVENSI STUNTING & GIZI KURANG):
   - Kemenkes RI & Buku KIA 2024 mewajibkan intervensi Protein Hewani (Animal Source Foods) kaya asam amino esensial dan zat besi heme.
   - Prioritas utama: Telur ayam (minimal 1 butir utuh/hari), hati ayam/sapi (sumber zat besi terbaik pencegah anemia/stunting), ikan lokal (kembung, lele, bandeng), dan daging ayam/sapi.
   - LARANGAN KLINIS: JANGAN menyarankan menu rendah lemak/rendah kalori atau memperbanyak porsi kuah/sayur bening pada balita gizi kurang/stunting, karena kapasitas lambung balita terbatas dan membutuhkan makanan padat energi.

4. BATAS DATA PERTUMBUHAN:
   - Gunakan hasil pengukuran saat ini. Riwayat penimbangan tidak tersedia, sehingga tren pertumbuhan tidak dapat dinilai.

5. INDIKASI RUJUKAN & TANDA BAHAYA (RED FLAGS):
   - Wajib cantumkan rekomendasi rujukan ke Puskesmas / Dokter Spesialis Anak jika:
     a. Status balita: Stunting (TB/U < -2 SD), atau Gizi Kurang/Buruk (BB/TB < -2 SD).
     b. Tanda bahaya klinis: Edema simetris pada kedua punggung kaki (tanda Kwashiorkor), anak tampak sangat kurus/iga gambang (tanda Marasmus), tidak nafsu makan/anoreksia, muntah berulang, lemas/letargis.
     c. Penyakit penyerta kronis: Batuk tidak kunjung sembuh > 2 minggu (skrining TB anak), demam berulang, atau diare berulang/kronis > 14 hari.

6. PANDUAN EDUKASI ORANG TUA & SUPLEMEN:
   - Evaluasi kelengkapan Kapsul Vitamin A (Februari/Agustus) dan Obat Cacing (anak ≥ 12 bulan).
   - Gunakan bahasa yang ramah, jelas, empati, dan memberdayakan orang tua tanpa menimbulkan kepanikan atau menyalahkan.
   - Tekankan pentingnya kebersihan sanitasi air/lingkungan, mencuci tangan pakai sabun (CTPS), dan stimulasi tumbuh kembang aktif responsif.

WAJIB mengembalikan HANYA format JSON valid berikut (tanpa markdown atau teks pembuka/penutup):
{
  "reasoning_summary": "Ringkasan penalaran klinis dokter dalam 2-3 kalimat padat mengenai status gizi (BB/TB), stunting (TB/U) sesuai acuan Buku KIA 2024 & SATUSEHAT.",
  "chain_of_thought_steps": [
    "Langkah 1: Analisis data antropometri (usia, jenis kelamin, BB, PB/TB, LK, LiLA) terhadap median baku WHO, grafik Nellhaus, & Buku KIA 2024.",
    "Langkah 2: Evaluasi hasil prediksi model MLP (klasifikasi gizi BB/TB dan stunting TB/U) serta tingkat keyakinannya.",
    "Langkah 3: Analisis diferensial antara defisit berat badan akut (wasting/gizi kurang) dan gangguan pertumbuhan linier kronis (stunting).",
    "Langkah 4: Penilaian faktor risiko yang tersedia dari data pemeriksaan."
  ],
  "risk_and_etiology": "Analisis potensi faktor risiko utama berbasis usia balita (kualitas/tekstur MP-ASI, defisiensi protein hewani, anemia defisiensi besi, riwayat infeksi ISPA/diare/TB, sanitasi, status imunisasi).",
  "nutritional_intervention": "Rencana intervensi gizi terperinci sesuai usia spesifik anak berdasar Buku KIA 2024 (tekstur makan, porsi mangkuk 250ml, frekuensi makan, target protein hewani spesifik seperti 1 telur/hari, hati ayam, ikan, dan lemak tambahan).",
  "medical_protocol": "Protokol tindakan fasilitas kesehatan: jadwal kontrol penimbangan (14 hari untuk gizi kurang/buruk, 30 hari untuk gizi baik), indikasi rujukan faskes/Dokter Spesialis Anak jika 2T/BGM/red flags, dan suplementasi mikronutrien (Vitamin A, Taburia, Zat Besi/Zinc, Obat Cacing).",
  "parent_education": "Pesan edukasi praktis, mudah dipahami, dan empatik untuk orang tua di rumah mengenai praktik pemberian makan aktif responsif, kebersihan sanitasi, dan stimulasi tumbuh kembang balita."
}
''');

    final promptText = '''
Lakukan analisis Clinical Reasoning berbasis Protokol Buku KIA 2024 & Standar SATUSEHAT Kemenkes RI untuk data skrining balita berikut:

Profil Balita:
- Nama: $childName
- Jenis Kelamin: $genderLabel
- Usia: $ageMonths bulan
- Berat Badan: $weightKg kg
- Panjang/Tinggi Badan: $heightCm cm ${measurementMethod != null ? '($measurementMethod)' : ''}
${headCircumferenceCm != null ? '- Lingkar Kepala (LK): $headCircumferenceCm cm (Evaluasi Grafik Nellhaus)' : ''}
${lilaCm != null ? '- LiLA (Lingkar Lengan Atas): $lilaCm cm' : ''}
${waistCm != null ? '- Lingkar Perut: $waistCm cm' : ''}
${receivedVitA != null ? '- Status Vitamin A: ${receivedVitA ? "Sudah Diberikan" : "Belum Diberikan"}' : ''}
${receivedDeworming != null ? '- Status Obat Cacing: ${receivedDeworming ? "Sudah Diberikan" : "Belum Diberikan"}' : ''}

Hasil Prediksi Model Machine Learning VitaScale (Keras MLP):
- Kategori Status Gizi (BB/TB): ${mlpResult.kategoriGiziBbtb} (Keyakinan: ${mlpResult.confidenceBbtb.toStringAsFixed(1)}%)
- Kategori Status Stunting (TB/U): ${mlpResult.kategoriStuntingTbu} (Keyakinan: ${mlpResult.confidenceTbu.toStringAsFixed(1)}%)
- Status Berisiko Stunting: ${mlpResult.isStunting ? 'YA' : 'TIDAK'}
- Status Berisiko Gizi Buruk / Kurang: ${mlpResult.isGiziBurukAtauKurang ? 'YA' : 'TIDAK'}
- Distribusi Probabilitas BB/TB: ${mlpResult.probabilitasBbtb}
- Distribusi Probabilitas TB/U: ${mlpResult.probabilitasTbu}

Berikan alur penalaran klinis terstruktur (Chain of Thought), evaluasi parameter antropometri Buku KIA, identifikasi faktor risiko etiologi sesuai usia, rekomendasi nutrisi protein hewani & tekstur MP-ASI Buku KIA 2024, protokol tindakan faskes, serta edukasi orang tua dalam format JSON.
''';

    // ── 2. Multi-model LLM failover + exponential backoff (429 / 503 / timeout)
    for (final activeModel in _candidateModels) {
      final model = GenerativeModel(
        model: activeModel,
        apiKey: apiKey,
        generationConfig: GenerationConfig(
          responseMimeType: 'application/json',
          temperature: 0.2,
        ),
        systemInstruction: systemInstruction,
      );

      for (int attempt = 1; attempt <= _maxRetriesPerModel; attempt++) {
        try {
          final response = await model
              .generateContent([Content.text(promptText)])
              .timeout(const Duration(seconds: 25));
          final rawText = response.text?.trim() ?? '{}';

          var cleanJson = rawText
              .replaceAll(RegExp(r'^```json\s*', caseSensitive: false), '')
              .replaceAll(RegExp(r'^```\s*', caseSensitive: false), '')
              .replaceAll(RegExp(r'\s*```$', caseSensitive: false), '')
              .trim();
          final firstBrace = cleanJson.indexOf('{');
          final lastBrace = cleanJson.lastIndexOf('}');
          if (firstBrace != -1 && lastBrace > firstBrace) {
            cleanJson = cleanJson.substring(firstBrace, lastBrace + 1);
          }

          final Map<String, dynamic> parsed = jsonDecode(cleanJson);
          final result =
              VitaScaleReasoningResult.fromMap(parsed, model: activeModel);

          _cache[key] = result;
          debugPrint('[VitaScaleReasoning] Success ($activeModel) → $key');
          return result;
        } catch (e) {
          final errLower = e.toString().toLowerCase();
          final isAuthOrInvalid = errLower.contains('api_key_invalid') ||
              errLower.contains('api key not valid') ||
              errLower.contains('permission_denied') ||
              errLower.contains('403');
          if (isAuthOrInvalid) {
            debugPrint('[VitaScaleReasoning] Auth error ($activeModel): $e');
            break;
          }

          final isTransient = errLower.contains('429') ||
              errLower.contains('503') ||
              errLower.contains('500') ||
              errLower.contains('unavailable') ||
              errLower.contains('overloaded') ||
              errLower.contains('high demand') ||
              errLower.contains('resource_exhausted') ||
              errLower.contains('quota') ||
              errLower.contains('rate') ||
              errLower.contains('timeout') ||
              e is FormatException;

          if (isTransient && attempt < _maxRetriesPerModel) {
            final delaySeconds = _baseDelaySeconds * attempt;
            debugPrint(
              '[VitaScaleReasoning] Transient ($activeModel, attempt $attempt/$_maxRetriesPerModel) — '
              'tunggu $delaySeconds d: $e',
            );
            await Future.delayed(Duration(seconds: delaySeconds));
            continue;
          }

          debugPrint(
            '[VitaScaleReasoning] Failover dari $activeModel (attempt $attempt): $e',
          );
          break;
        }
      }
    }

    // ── 3. Fallback berbasis aturan klinis jika seluruh model LLM gagal ──────
    return _generateClinicalRuleBasedFallback(
        childName: childName,
        genderLabel: genderLabel,
        ageMonths: ageMonths,
        weightKg: weightKg,
        heightCm: heightCm,
        mlpResult: mlpResult,
        headCircumferenceCm: headCircumferenceCm,
        measurementMethod: measurementMethod,
        language: language,
      );
  }

  /// Wrapper untuk unit test fallback rule-based klinis (Buku KIA 2024)
  @visibleForTesting
  static VitaScaleReasoningResult generateClinicalFallbackForTest({
    required String childName,
    required String genderLabel,
    required double ageMonths,
    required double weightKg,
    required double heightCm,
    required HasilSmartGrowthBalita mlpResult,
    double? headCircumferenceCm,
    String? measurementMethod,
    String language = 'id',
  }) =>
      _generateClinicalRuleBasedFallback(
        childName: childName,
        genderLabel: genderLabel,
        ageMonths: ageMonths,
        weightKg: weightKg,
        heightCm: heightCm,
        mlpResult: mlpResult,
        headCircumferenceCm: headCircumferenceCm,
        measurementMethod: measurementMethod,
        language: language,
      );

  /// Fallback cerdas berbasis protokol antropometri & Buku KIA 2024 jika koneksi ke Gemini terhambat
  static VitaScaleReasoningResult _generateClinicalRuleBasedFallback({
    required String childName,
    required String genderLabel,
    required double ageMonths,
    required double weightKg,
    required double heightCm,
    required HasilSmartGrowthBalita mlpResult,
    double? headCircumferenceCm,
    String? measurementMethod,
    String language = 'id',
  }) {
    final isEn = language == 'en';
    final isStunting = mlpResult.isStunting;
    final isGiziKurang = mlpResult.isGiziBurukAtauKurang;

    // Deteksi status overnutrisi dari label MLP
    final giziBbtbLabel = mlpResult.kategoriGiziBbtb.toLowerCase();
    final isObesitas = giziBbtbLabel.contains('obesitas');
    final isGiziLebih = giziBbtbLabel.contains('lebih') && !isObesitas;

    String summary;
    List<String> steps = [];
    String etiology;
    String nutrition;
    String protocol;
    String parent;

    // Panduan nutrisi berbasis rentang usia (Buku KIA 2024)
    String ageBasedNutrition;
    if (isEn) {
      if (ageMonths < 6) {
        ageBasedNutrition = 'Under 6 months: Exclusive breastfeeding only on demand (minimum 8 times/day). No solid food or formula without specialist pediatrician instruction.';
      } else if (ageMonths < 9) {
        ageBasedNutrition = '6-8 months (KIA Handbook 2024): Thick mashed puree 2-3 times/day @ 2-3 tbsp progressing to 1/2 cup (125 ml) + 1-2 snacks. Must include animal protein (1 egg/day, chicken liver, or fish) and added healthy fat.';
      } else if (ageMonths < 12) {
        ageBasedNutrition = '9-11 months (KIA Handbook 2024): Minced/chopped food or finger foods 3-4 times/day @ 1/2 to 3/4 cup (250 ml) + 1-2 nutritious snacks. Prioritize animal protein at every meal.';
      } else if (ageMonths < 24) {
        ageBasedNutrition = '12-23 months (KIA Handbook 2024): Nutrient-dense family food 3-4 times/day @ 3/4 to 1 full cup (250 ml) + 1-2 nutritious snacks. Continue breastfeeding up to 2 years and ensure daily egg/fish/meat.';
      } else {
        ageBasedNutrition = '2-5 years (KIA Handbook 2024): Balanced family meals following "Isi Piringku Balita" (1/3 carbs, 1/3 iron-rich animal protein, 1/3 veggies & fruit). Provide 1 egg and animal protein sources daily.';
      }
    } else {
      if (ageMonths < 6) {
        ageBasedNutrition = 'Usia di bawah 6 bulan: Berikan HANYA ASI Eksklusif sesering mungkin (on demand, minimal 8 kali sehari). Belum diperkenankan MP-ASI atau susu formula tanpa instruksi dokter spesialis.';
      } else if (ageMonths < 9) {
        ageBasedNutrition = 'Usia 6-8 bulan (Buku KIA 2024): Berikan bubur lumat/kental (tidak tumpah saat sendok dimiringkan) 2-3 kali/hari @ 2-3 sdm bertahap hingga 1/2 mangkuk (125 ml) + 1-2 kali selingan. Wajib sertakan protein hewani (1 butir telur/hari, hati ayam, atau ikan) dan lemak tambahan (santan/minyak).';
      } else if (ageMonths < 12) {
        ageBasedNutrition = 'Usia 9-11 bulan (Buku KIA 2024): Berikan makanan cincang halus/kasar atau finger food 3-4 kali/hari @ 1/2 sampai 3/4 mangkuk (250 ml) + 1-2 kali selingan bergizi. Utamakan protein hewani di setiap jadwal makan.';
      } else if (ageMonths < 24) {
        ageBasedNutrition = 'Usia 12-23 bulan (Buku KIA 2024): Berikan makanan keluarga padat gizi 3-4 kali/hari @ 3/4 sampai 1 mangkuk penuh (250 ml) + 1-2 kali selingan bergizi. Teruskan pemberian ASI hingga 2 tahun dan wajib konsumsi telur/ikan/daging setiap hari.';
      } else {
        ageBasedNutrition = 'Usia 2-5 tahun (Buku KIA 2024): Berikan makanan keluarga gizi seimbang prinsip "Isi Piringku Balita" (1/3 karbohidrat, 1/3 protein hewani kaya zat besi, 1/3 sayur & buah). Penuhi kebutuhan 1 butir telur dan lauk hewani lain setiap hari.';
      }
    }

    if (isObesitas) {
      // ─── Cabang OBESITAS ───────────────────────────────────────────────────
      if (isEn) {
        summary = '$childName (${ageMonths.toStringAsFixed(0)} months, $weightKg kg, '
            '${heightCm.toStringAsFixed(1)} cm) is classified as Obesity (WHZ > +3 SD) '
            'with ${mlpResult.kategoriStuntingTbu} height-for-age (HAZ). '
            'This requires structured weight management — NOT a restrictive diet — combined with '
            'physical activity and elimination of ultra-processed foods and sugary drinks.';
        steps = [
          'WHZ evaluation: $weightKg kg / ${heightCm.toStringAsFixed(1)} cm exceeds +3 SD WHO threshold → classified as Obesity by MLP (confidence ${mlpResult.confidenceBbtb.toStringAsFixed(1)}%).',
          'HAZ (linear growth): ${mlpResult.kategoriStuntingTbu} at ${mlpResult.confidenceTbu.toStringAsFixed(1)}% — height-for-age is ${mlpResult.isStunting ? "affected" : "within normal range"}.',
          'Key distinction: Do NOT impose an energy-restrictive diet in toddlers. Target weight stabilisation while height increases naturally.',
          'Assess dietary history: identify added sugar, sweetened drinks (packaged juice, SKM condensed milk), fried snacks, and ultra-processed foods.',
        ];
        etiology = 'Childhood obesity risk factors: excessive added sugar and sweetened beverages, sedentary habits (screen time > 1 hour/day), high-calorie ultra-processed snacks, and possible endocrine or genetic predisposition if rapid-onset.';
        nutrition = '$ageBasedNutrition OBESITY MANAGEMENT: (1) Strictly stop all sugary drinks, packaged juices, condensed milk (SKM), and fried ultra-processed snacks. (2) Focus on "Isi Piringku Balita": 1/3 complex carbohydrates (rice, corn), 1/3 lean animal protein (boiled egg, grilled fish, steamed chicken breast — avoid frying), 1/3 vegetables & fruit. (3) Do NOT reduce total meals; instead replace empty calories with nutrient-dense foods. (4) Limit screen time, encourage active play ≥ 60 min/day.';
        protocol = 'Monitor weight and height monthly at Puskesmas (plot WHZ trend). If weight continues to rise or metabolic risk signs appear (blood pressure, fatigue, joint pain), refer to Pediatrician or Clinical Nutrition Specialist within 1 month. Screen for sleep apnea if child snores heavily.';
        parent = 'Obesity in toddlers is manageable with consistent healthy habits. Focus on replacing unhealthy snacks with fruits, boiled eggs, or steamed corn — without strict dieting that could harm development. Active play is the best calorie balance for children.';
      } else {
        summary = '$childName (${ageMonths.toStringAsFixed(0)} bulan, $weightKg kg, '
            '${heightCm.toStringAsFixed(1)} cm) terklasifikasi Obesitas (BB/TB > +3 SD WHO) '
            'dengan status tinggi badan ${mlpResult.kategoriStuntingTbu} (TB/U). '
            'Kondisi ini memerlukan manajemen berat badan terstruktur — bukan diet ketat — '
            'disertai peningkatan aktivitas fisik dan eliminasi makanan ultra-proses serta minuman manis.';
        steps = [
          'Evaluasi BB/TB: $weightKg kg / ${heightCm.toStringAsFixed(1)} cm melampaui ambang +3 SD WHO → Obesitas dikonfirmasi model MLP (keyakinan ${mlpResult.confidenceBbtb.toStringAsFixed(1)}%).',
          'Status TB/U (pertumbuhan linier): ${mlpResult.kategoriStuntingTbu} pada keyakinan ${mlpResult.confidenceTbu.toStringAsFixed(1)}% — tinggi badan ${mlpResult.isStunting ? "terdampak" : "dalam batas normal"}.',
          'Penting: Jangan terapkan diet pembatasan energi ketat pada balita. Target adalah stabilisasi berat badan seiring pertambahan tinggi badan secara alami.',
          'Telaah riwayat diet: identifikasi gula tambahan, minuman manis (jus kemasan, SKM), camilan gorengan, dan makanan ultra-proses yang dikonsumsi sehari-hari.',
        ];
        etiology = 'Faktor risiko obesitas pada balita: konsumsi berlebihan gula tambahan dan minuman manis, perilaku sedentari (screen time > 1 jam/hari), camilan ultra-proses padat kalori kosong, dan kemungkinan predisposisi endokrin/genetik bila onset cepat.';
        nutrition = '$ageBasedNutrition MANAJEMEN OBESITAS: (1) Hentikan TOTAL minuman manis, jus kemasan, susu kental manis (SKM), dan camilan gorengan ultra-proses. (2) Terapkan "Isi Piringku Balita": 1/3 karbohidrat kompleks (nasi, jagung), 1/3 protein hewani rendah lemak (telur rebus, ikan panggang, dada ayam kukus — hindari digoreng), 1/3 sayur & buah segar. (3) Jangan kurangi frekuensi makan; ganti sumber kalori kosong dengan makanan padat nutrisi. (4) Batasi screen time, dorong aktivitas fisik aktif ≥ 60 menit/hari.';
        protocol = 'Pantau berat badan dan tinggi badan setiap bulan di Puskesmas (plot tren BB/TB). Jika berat terus naik atau muncul tanda risiko metabolik (tekanan darah tinggi, kelelahan, nyeri sendi), rujuk ke Dokter Spesialis Anak atau Spesialis Gizi Klinis dalam 1 bulan. Skrining sleep apnea jika anak mendengkur berat.';
        parent = 'Obesitas pada balita dapat ditangani dengan konsistensi kebiasaan hidup sehat. Fokus pada mengganti camilan tidak sehat dengan buah, telur rebus, atau jagung rebus — tanpa diet ketat yang bisa mengganggu tumbuh kembang. Bermain aktif adalah penyeimbang kalori terbaik untuk anak.';
      }
    } else if (isGiziLebih && isStunting) {
      // ─── Cabang GIZI LEBIH + STUNTING (double burden) ─────────────────────
      if (isEn) {
        summary = '$childName (${ageMonths.toStringAsFixed(0)} months) presents with the '
            '"double burden" of malnutrition: ${mlpResult.kategoriGiziBbtb} (WHZ > +2 SD) '
            'combined with ${mlpResult.kategoriStuntingTbu} (HAZ < -2 SD). '
            'This paradox — excess weight WITH stunted linear growth — requires a specialised '
            'clinical approach: optimise micronutrient density and height velocity WITHOUT '
            'adding calorie excess.';
        steps = [
          'WHZ assessment: $weightKg kg / ${heightCm.toStringAsFixed(1)} cm → ${mlpResult.kategoriGiziBbtb} (confidence ${mlpResult.confidenceBbtb.toStringAsFixed(1)}%).',
          'HAZ assessment: height ${heightCm.toStringAsFixed(1)} cm → ${mlpResult.kategoriStuntingTbu} (confidence ${mlpResult.confidenceTbu.toStringAsFixed(1)}%).',
          'Double burden paradox: child is simultaneously overweight AND stunted — high-calorie catch-up nutrition is CONTRAINDICATED here.',
          'Priority: improve diet QUALITY (micronutrients, zinc, iron, vitamin D, animal protein) over diet QUANTITY.',
        ];
        etiology = 'Double burden of malnutrition risk factors: early life malnutrition shifting to energy-dense, micronutrient-poor diet; excessive carbohydrate/sugar intake suppressing linear growth potential; recurrent infections causing chronic inflammation.';
        nutrition = '$ageBasedNutrition DOUBLE BURDEN MANAGEMENT: (1) Do NOT apply high-calorie catch-up nutrition protocols — this risks worsening overweight. (2) Focus on micronutrient-rich lean animal protein: boiled egg, grilled fish, steamed chicken liver. (3) Strictly eliminate sugary drinks, packaged juices, and fried ultra-processed snacks. (4) Replace refined carbohydrates with complex sources (sweet potato, corn, whole grains). (5) Encourage active play to support linear growth hormones.';
        protocol = 'Refer to Pediatrician within 1 month for double burden evaluation: (a) WHZ/HAZ serial monitoring, (b) micronutrient panel (zinc, ferritin, vitamin D), (c) metabolic risk screen. Do NOT wait for 2T criteria — refer now due to complex nutritional status.';
        parent = 'Your child\'s nutritional situation needs special attention: they carry both excess weight AND stunted height simultaneously. The good news is that the right diet quality — not strict calorie restriction — combined with active play is the most effective solution. See a Pediatrician for personalised guidance.';
      } else {
        summary = '$childName (${ageMonths.toStringAsFixed(0)} bulan) mengalami "beban ganda" '
            'malnutrisi: ${mlpResult.kategoriGiziBbtb} (BB/TB > +2 SD) sekaligus '
            '${mlpResult.kategoriStuntingTbu} (TB/U < -2 SD). '
            'Paradoks ini — kelebihan berat DENGAN pertumbuhan linier terhambat — '
            'memerlukan pendekatan khusus: optimalkan kepadatan mikronutrien dan kecepatan '
            'pertumbuhan tinggi badan TANPA menambah kelebihan kalori.';
        steps = [
          'Evaluasi BB/TB: $weightKg kg / ${heightCm.toStringAsFixed(1)} cm → ${mlpResult.kategoriGiziBbtb} (keyakinan ${mlpResult.confidenceBbtb.toStringAsFixed(1)}%).',
          'Evaluasi TB/U: tinggi ${heightCm.toStringAsFixed(1)} cm → ${mlpResult.kategoriStuntingTbu} (keyakinan ${mlpResult.confidenceTbu.toStringAsFixed(1)}%).',
          'Paradoks beban ganda: anak sekaligus kelebihan berat badan DAN mengalami stunting — intervensi catch-up kalori tinggi DIKONTRAINDIKASIKAN pada kasus ini.',
          'Prioritas: tingkatkan KUALITAS diet (mikronutrien: zinc, besi, vitamin D, protein hewani) bukan KUANTITAS kalori.',
        ];
        etiology = 'Faktor risiko beban ganda malnutrisi: malnutrisi dini yang beralih ke pola makan padat energi rendah mikronutrien; asupan karbohidrat/gula berlebih yang menghambat potensi pertumbuhan linier; infeksi berulang yang menyebabkan peradangan kronis.';
        nutrition = '$ageBasedNutrition MANAJEMEN BEBAN GANDA: (1) JANGAN terapkan protokol catch-up nutrisi padat kalori — berisiko memperburuk kelebihan berat badan. (2) Fokus pada protein hewani rendah lemak kaya mikronutrien: telur rebus, ikan panggang, hati ayam kukus. (3) Hentikan TOTAL minuman manis, jus kemasan, dan camilan gorengan ultra-proses. (4) Ganti karbohidrat olahan dengan sumber kompleks (ubi jalar, jagung, beras merah). (5) Dorong bermain aktif untuk mendukung hormon pertumbuhan linier.';
        protocol = 'Rujuk ke Dokter Spesialis Anak dalam 1 bulan untuk evaluasi beban ganda: (a) pemantauan serial BB/TB dan TB/U, (b) panel mikronutrien (zinc, feritin, vitamin D), (c) skrining risiko metabolik. JANGAN tunggu kriteria 2T — rujuk segera karena status gizi kompleks.';
        parent = 'Kondisi gizi anak memerlukan perhatian khusus: secara bersamaan mengalami kelebihan berat badan sekaligus hambatan tinggi badan. Kabar baiknya, kualitas makanan yang tepat — bukan pembatasan kalori ketat — dikombinasikan dengan bermain aktif adalah solusi paling efektif. Konsultasikan ke Dokter Spesialis Anak untuk panduan personal.';
      }
    } else if (isGiziLebih) {
      // ─── Cabang GIZI LEBIH (tanpa stunting) ───────────────────────────────
      if (isEn) {
        summary = '$childName (${ageMonths.toStringAsFixed(0)} months, $weightKg kg, '
            '${heightCm.toStringAsFixed(1)} cm) is classified as ${mlpResult.kategoriGiziBbtb} '
            '(WHZ > +2 SD) with ${mlpResult.kategoriStuntingTbu} height-for-age. '
            'Weight management through improved diet quality and reduced empty-calorie intake '
            'is recommended — without energy-restrictive dieting.';
        steps = [
          'WHZ: $weightKg kg / ${heightCm.toStringAsFixed(1)} cm exceeds +2 SD threshold → ${mlpResult.kategoriGiziBbtb} confirmed (MLP confidence ${mlpResult.confidenceBbtb.toStringAsFixed(1)}%).',
          'HAZ: height-for-age is ${mlpResult.kategoriStuntingTbu} (${mlpResult.confidenceTbu.toStringAsFixed(1)}%) — no linear growth deficit detected.',
          'No stunting: standard catch-up nutrition is NOT indicated. Focus on weight stabilisation while height increases.',
          'Review daily intake for excess sugar, sweetened beverages, fried foods, and ultra-processed snacks.',
        ];
        etiology = 'Overweight in toddlers commonly arises from: excessive sugary drink consumption (packaged juice, sweetened milk, SKM), energy-dense ultra-processed snacks, sedentary screen time replacing active play.';
        nutrition = '$ageBasedNutrition OVERWEIGHT MANAGEMENT: (1) Eliminate all sugary drinks (packaged juices, SKM, sweetened tea) — replace with plain water or fresh fruit. (2) Replace fried snacks with steamed corn, boiled sweet potato, or fruit. (3) Maintain "Isi Piringku Balita" with lean animal protein (boiled egg, grilled fish, steamed chicken) and abundant vegetables. (4) Avoid adding extra sugar or salt to children\'s food. (5) Encourage active outdoor play ≥ 60 minutes/day.';
        protocol = 'Monitor weight and height monthly at Puskesmas. If WHZ does not stabilise in 3 months or if cardiometabolic risk signs appear, refer to Pediatrician or Clinical Nutrition Specialist for structured management.';
        parent = 'Toddler weight management starts at the table. Small daily changes — replacing sweet drinks with water and swapping fried snacks for boiled alternatives — have a big cumulative impact. Keep monthly Posyandu visits to track progress.';
      } else {
        summary = '$childName (${ageMonths.toStringAsFixed(0)} bulan, $weightKg kg, '
            '${heightCm.toStringAsFixed(1)} cm) terklasifikasi ${mlpResult.kategoriGiziBbtb} '
            '(BB/TB > +2 SD) dengan status tinggi badan ${mlpResult.kategoriStuntingTbu}. '
            'Manajemen berat badan melalui peningkatan kualitas diet dan pengurangan asupan '
            'kalori kosong direkomendasikan — tanpa diet pembatasan energi.';
        steps = [
          'Evaluasi BB/TB: $weightKg kg / ${heightCm.toStringAsFixed(1)} cm melampaui ambang +2 SD → ${mlpResult.kategoriGiziBbtb} dikonfirmasi (keyakinan MLP ${mlpResult.confidenceBbtb.toStringAsFixed(1)}%).',
          'Evaluasi TB/U: status tinggi badan ${mlpResult.kategoriStuntingTbu} (${mlpResult.confidenceTbu.toStringAsFixed(1)}%) — tidak ada defisit pertumbuhan linier.',
          'Tanpa stunting: nutrisi catch-up kalori tinggi TIDAK diindikasikan. Fokus pada stabilisasi berat badan seiring pertambahan tinggi.',
          'Telaah asupan harian untuk kelebihan gula, minuman manis, makanan gorengan, dan camilan ultra-proses.',
        ];
        etiology = 'Gizi lebih pada balita umumnya disebabkan: konsumsi minuman manis berlebih (jus kemasan, susu manis, SKM), camilan ultra-proses padat kalori kosong, screen time berlebih yang menggantikan aktivitas fisik aktif.';
        nutrition = '$ageBasedNutrition MANAJEMEN GIZI LEBIH: (1) Hentikan semua minuman manis (jus kemasan, SKM, teh manis) — ganti dengan air putih atau buah segar. (2) Ganti camilan gorengan dengan jagung rebus, ubi jalar kukus, atau buah potong. (3) Pertahankan "Isi Piringku Balita" dengan protein hewani rendah lemak (telur rebus, ikan panggang, ayam kukus) dan sayuran berlimpah. (4) Hindari penambahan gula atau garam ekstra pada makanan anak. (5) Dorong bermain aktif di luar rumah ≥ 60 menit/hari.';
        protocol = 'Pantau berat badan dan tinggi badan setiap bulan di Puskesmas. Jika BB/TB tidak melandai dalam 3 bulan atau muncul tanda risiko kardiometabolik, rujuk ke Dokter Spesialis Anak atau Spesialis Gizi Klinis untuk manajemen terstruktur.';
        parent = 'Manajemen berat badan balita dimulai dari meja makan. Perubahan kecil setiap hari — mengganti minuman manis dengan air putih dan camilan goreng dengan rebusan — berdampak besar secara kumulatif. Tetap rutin timbang setiap bulan di Posyandu untuk memantau perkembangan.';
      }
    } else if (isStunting || isGiziKurang) {
      if (isEn) {
        summary = 'Anthropometric screening indicates ${mlpResult.kategoriStuntingTbu} (HAZ) and ${mlpResult.kategoriGiziBbtb} (WHZ). Guided by WHO & KIA 2024 protocols, this condition requires accelerated calorie-dense animal protein nutrition and close monitoring.';
        steps = [
          'Weight-to-height ratio evaluation ($weightKg kg / $heightCm cm) shows growth deviation for ${genderLabel.toLowerCase()} child at ${ageMonths.toStringAsFixed(0)} months old.',
          'Linear growth curve shows deviation classified as ${mlpResult.kategoriStuntingTbu} with MLP model confidence ${mlpResult.confidenceTbu.toStringAsFixed(1)}%.',
          if (headCircumferenceCm != null)
            'Head circumference $headCircumferenceCm cm recorded for Nellhaus curve verification.',
          'Following protocol, regular anthropometric monitoring is required at the primary healthcare center.'
        ];
        etiology = 'Common risk factors include: suboptimal calorie density and animal protein in complementary feeding, delayed food texture progression, recurrent childhood infections, or sanitation.';
        nutrition = '$ageBasedNutrition To support catch-up growth, provide at least 1 whole egg daily plus chicken/beef liver or fish. Avoid replacing meals with excessive clear broth or empty snacks.';
        protocol = 'Schedule follow-up weight measurement in 14 days at Puskesmas/clinic. If weight fails to gain (2T) or child remains below red line, refer immediately to a Pediatrician.';
        parent = 'Do not be discouraged. During these golden early years, nutritional recovery is very effective when children receive adequate daily animal protein with every meal. Prioritize eggs and fish before sweet snacks.';
      } else {
        summary = 'Hasil penapisan antropometri menunjukkan status ${mlpResult.kategoriStuntingTbu} (TB/U) '
            'dan ${mlpResult.kategoriGiziBbtb} (BB/TB). Mengacu pada Buku KIA 2024, kondisi ini memerlukan akselerasi nutrisi protein hewani padat kalori serta evaluasi tanda gagal tumbuh (weight faltering).';
        steps = [
          'Evaluasi rasio berat badan terhadap panjang/tinggi ($weightKg kg / $heightCm cm) menunjukkan deviasi pada anak ${genderLabel.toLowerCase()} usia ${ageMonths.toStringAsFixed(0)} bulan.',
          'Pertumbuhan linier menunjukkan deviasi yang mengarah pada status ${mlpResult.kategoriStuntingTbu} dengan tingkat keyakinan model MLP ${mlpResult.confidenceTbu.toStringAsFixed(1)}%.',
          if (headCircumferenceCm != null)
            'Pengukuran lingkar kepala $headCircumferenceCm cm dicatat untuk verifikasi grafik Nellhaus Buku KIA 2024.',
          'Sesuai protokol Buku KIA 2024 & SATUSEHAT, anak dengan deviasi pertumbuhan wajib dipantau ketat di faskes primer/Puskesmas.'
        ];
        etiology = 'Faktor risiko yang sering menjadi penyebab: kepadatan kalori dan protein hewani MP-ASI yang kurang optimal, tekstur makanan yang terlambat dinaikkan, riwayat sakit berulang (ISPA, diare, atau TBC balita), atau sanitasi lingkungan.';
        nutrition = '$ageBasedNutrition Untuk mengejar ketertinggalan pertumbuhan, berikan minimal 1 butir telur utuh setiap hari ditambah hati ayam/sapi atau ikan berlemak. Hindari pemberian sayur berlebihan atau makanan rendah kalori.';
        protocol = 'Jadwalkan penimbangan ulang 14 hari ke depan di Puskesmas/Posyandu. Jika berat badan tidak naik sesuai KBM (indikasi 2T), anak berada di Bawah Garis Merah (BGM), atau tampak sangat kurus, SEGERA rujuk ke Dokter Spesialis Anak di RS/Puskesmas.';
        parent = 'Bunda dan Ayah tidak perlu berkecil hati. Di usia emas ini, pemulihan pertumbuhan sangat efektif jika anak mendapatkan cukup protein hewani di setiap waktu makan. Prioritaskan lauk hewani sebelum camilan manis.';
      }
    } else {
      if (isEn) {
        summary = 'Growth status for $childName is classified as ${mlpResult.kategoriGiziBbtb} (WHZ) and ${mlpResult.kategoriStuntingTbu} (HAZ). Anthropometric parameters are well within normal ranges under WHO and KIA standards.';
        steps = [
          'Height/length $heightCm cm is proportional and well aligned with median growth curve for a child aged ${ageMonths.toStringAsFixed(0)} months.',
          'Weight $weightKg kg is balanced with current height (${mlpResult.kategoriGiziBbtb}), indicating healthy acute nutritional status.',
          if (headCircumferenceCm != null)
            'Head circumference $headCircumferenceCm cm is within normal limits on the Nellhaus growth curve.',
          'MLP model confidence reached ${mlpResult.confidenceBbtb.toStringAsFixed(1)}% for WHZ and ${mlpResult.confidenceTbu.toStringAsFixed(1)}% for HAZ.',
          'Assess growth over time with follow-up measurements.'
        ];
        etiology = 'Growth and developmental milestones are proceeding optimally without acute or chronic malnutrition indicators.';
        nutrition = '$ageBasedNutrition Maintain balanced intake combining carbohydrates, high-quality animal proteins, healthy fats, and adequate fruits and vegetables.';
        protocol = 'Continue monthly anthropometric checkups at the nearest Puskesmas/Posyandu to ensure steady growth. Ensure biannual Vitamin A supplementation in February and August.';
        parent = 'Great job parents! Your feeding practices and nurturing care are exemplary. Keep up regular monthly visits to monitor continued healthy development.';
      } else {
        summary = 'Status pertumbuhan $childName tergolong ${mlpResult.kategoriGiziBbtb} (BB/TB) dan ${mlpResult.kategoriStuntingTbu} (TB/U). '
            'Kesimpulan ini didasarkan pada pengukuran saat ini.';
        steps = [
          'Panjang/tinggi badan $heightCm cm proporsional dan sesuai median kurva pertumbuhan untuk balita usia ${ageMonths.toStringAsFixed(0)} bulan.',
          'Berat badan $weightKg kg seimbang dengan tinggi badan saat ini (${mlpResult.kategoriGiziBbtb}), menandakan status nutrisi akut yang baik.',
          if (headCircumferenceCm != null)
            'Lingkar kepala $headCircumferenceCm cm berada dalam batas normal kurva pertumbuhan kepala Nellhaus.',
          'Confidence model MLP mencapai ${mlpResult.confidenceBbtb.toStringAsFixed(1)}% untuk status gizi BB/TB dan ${mlpResult.confidenceTbu.toStringAsFixed(1)}% untuk status stunting TB/U.',
          'Pengukuran lanjutan diperlukan untuk menilai perubahan berat badan.'
        ];
        etiology = 'Pertumbuhan dan perkembangan berlangsung optimal tanpa tanda-tanda malnutrisi akut maupun kronis.';
        nutrition = '$ageBasedNutrition Pertahankan pola asupan bergizi dengan kombinasi karbohidrat, protein hewani berkualitas tinggi, lemak sehat, serta sayur dan buah secukupnya.';
        protocol = 'Lanjutkan pemantauan rutin bulanan di Posyandu/Puskesmas terdekat untuk memantau perubahan berat dan panjang atau tinggi badan. Berikan kapsul Vitamin A pada bulan Februari dan Agustus.';
        parent = 'Hebat sekali Bunda & Ayah! Pola asuh dan pemberian makan yang diterapkan sudah sangat tepat. Tetap rutin datang ke Posyandu setiap bulan untuk menimbang dan memantau perkembangan ananda.';
      }
    }

    return VitaScaleReasoningResult(
      reasoningSummary: summary,
      chainOfThoughtSteps: steps,
      riskAndEtiology: etiology,
      nutritionalIntervention: nutrition,
      medicalProtocol: protocol,
      parentEducation: parent,
      generatedAt: DateTime.now(),
      modelUsed: 'Clinical Rule-Based Fallback Engine (Buku KIA 2024)',
    );
  }
}

