import 'package:flutter_test/flutter_test.dart';
import 'package:kosu/services/plan_service.dart';

void main() {
  group('PlanService', () {
    test('90 günlük dönem 15 Aralık 2026 - 14 Mart 2027 aralığıdır', () {
      final dates = PlanService.initialDates();
      expect(dates.length, 90);
      expect(dates.first, DateTime(2026, 12, 15));
      expect(dates.last, DateTime(2027, 3, 14));
    });

    test('başlangıç haftası gün şablonuna uyar', () {
      expect(PlanService.templateFor(DateTime(2026, 12, 15)).kind, 'Koşu');
      expect(PlanService.templateFor(DateTime(2026, 12, 16)).kind, 'Dinlenme');
      expect(PlanService.templateFor(DateTime(2026, 12, 18)).kind, 'Hafif hareket');
    });

    test('ağrı veya uzun ara yoğunluk artışını durdurur', () {
      final decision = PlanService.decide(
        daysSinceLastWorkout: 8,
        recentHardCount: 0,
        pain: 'Belirgin',
        energy: 'İyi',
        readiness: 'Evet',
        currentLevel: 3,
      );
      expect(decision.level, lessThanOrEqualTo(3));
      expect(decision.action, isNot('controlled_progress'));
    });
  });
}
