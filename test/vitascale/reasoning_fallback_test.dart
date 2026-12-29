import 'package:flutter_test/flutter_test.dart';
import 'package:mapotech/features/puskesmas/dlc/vitascale/data/vitascale_api_service.dart';
import 'package:mapotech/features/puskesmas/dlc/vitascale/logic/vitascale_reasoning_service.dart';

void main() {
  group('VitaScaleReasoningService Fallback Rules Tests', () {
    test('Obesitas fallback does NOT praise normal status or suggest healthy weight', () {
      const mlp = HasilSmartGrowthBalita(
        kategoriGiziBbtb: 'Obesitas',
        kategoriStuntingTbu: 'Sangat Pendek',
        confidenceBbtb: 98.6,
        confidenceTbu: 100.0,
        probabilitasBbtb: {'Obesitas': 0.986, 'Gizi Lebih': 0.014},
        probabilitasTbu: {'Sangat Pendek': 1.0},
        isStunting: true,
        isGiziBurukAtauKurang: false,
        inputDiproses: {},
      );

      final resId = VitaScaleReasoningService.generateClinicalFallbackForTest(
        childName: 'ARINI',
        genderLabel: 'Perempuan',
        ageMonths: 21,
        weightKg: 11.2,
        heightCm: 69.5,
        mlpResult: mlp,
        language: 'id',
      );

      expect(resId.reasoningSummary, contains('Obesitas'));
      expect(resId.nutritionalIntervention, contains('MANAJEMEN OBESITAS'));
      expect(resId.nutritionalIntervention, contains('Hentikan TOTAL minuman manis'));
      expect(resId.parentEducation.toLowerCase(), isNot(contains('hebat sekali')));

      final resEn = VitaScaleReasoningService.generateClinicalFallbackForTest(
        childName: 'ARINI',
        genderLabel: 'Perempuan',
        ageMonths: 21,
        weightKg: 11.2,
        heightCm: 69.5,
        mlpResult: mlp,
        language: 'en',
      );
      expect(resEn.reasoningSummary, contains('Obesity'));
      expect(resEn.parentEducation.toLowerCase(), isNot(contains('great job parents')));
    });

    test('Gizi Lebih + Pendek (double burden) fallback contraindicates high-calorie catch-up', () {
      const mlp = HasilSmartGrowthBalita(
        kategoriGiziBbtb: 'Gizi Lebih',
        kategoriStuntingTbu: 'Pendek',
        confidenceBbtb: 92.5,
        confidenceTbu: 100.0,
        probabilitasBbtb: {'Gizi Lebih': 0.925, 'Risiko Gizi Lebih': 0.075},
        probabilitasTbu: {'Pendek': 1.0},
        isStunting: true,
        isGiziBurukAtauKurang: false,
        inputDiproses: {},
      );

      final resId = VitaScaleReasoningService.generateClinicalFallbackForTest(
        childName: 'ARINA',
        genderLabel: 'Perempuan',
        ageMonths: 21,
        weightKg: 11.5,
        heightCm: 76.4,
        mlpResult: mlp,
        language: 'id',
      );

      expect(resId.reasoningSummary, contains('beban ganda'));
      expect(resId.nutritionalIntervention, contains('MANAJEMEN BEBAN GANDA'));
      expect(resId.nutritionalIntervention, contains('JANGAN terapkan protokol catch-up nutrisi padat kalori'));
      expect(resId.medicalProtocol, contains('Dokter Spesialis Anak'));
    });

    test('Gizi Lebih without stunting recommends weight stabilisation and no catch-up', () {
      const mlp = HasilSmartGrowthBalita(
        kategoriGiziBbtb: 'Gizi Lebih',
        kategoriStuntingTbu: 'Normal',
        confidenceBbtb: 95.0,
        confidenceTbu: 99.0,
        probabilitasBbtb: {'Gizi Lebih': 0.95},
        probabilitasTbu: {'Normal': 0.99},
        isStunting: false,
        isGiziBurukAtauKurang: false,
        inputDiproses: {},
      );

      final resId = VitaScaleReasoningService.generateClinicalFallbackForTest(
        childName: 'TES GIZI LEBIH',
        genderLabel: 'Laki-laki',
        ageMonths: 30,
        weightKg: 16.5,
        heightCm: 92.0,
        mlpResult: mlp,
        language: 'id',
      );

      expect(resId.nutritionalIntervention, contains('MANAJEMEN GIZI LEBIH'));
      expect(resId.parentEducation.toLowerCase(), isNot(contains('hebat sekali')));
    });
  });
}
