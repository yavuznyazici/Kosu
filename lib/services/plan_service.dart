class PlanDay {
  final DateTime date;
  final String kind;
  final String description;
  const PlanDay(this.date, this.kind, this.description);
}

class PlanDecision {
  final int level;
  final String action;
  final String reason;
  const PlanDecision(this.level, this.action, this.reason);
}

class PlanService {
  static final List<List<List<int>>> _intervals = [
    [[60, 120, 8]],
    [[90, 120, 8]],
    [[120, 120, 7]],
    [[180, 120, 6]],
    [[240, 120, 5]],
    [[300, 120, 4]],
    [[480, 120, 3]],
    [[600, 120, 3]],
    [[720, 120, 2], [360, 0, 1]],
    [[900, 120, 2]],
    [[1200, 180, 1], [600, 0, 1]],
    [[1500, 0, 1]],
    [[1800, 0, 1]],
  ];

  static List<DateTime> initialDates() =>
      List.generate(90, (i) => DateTime(2026, 12, 15).add(Duration(days: i)));

  static PlanDay templateFor(DateTime date) {
    switch (date.weekday) {
      case DateTime.tuesday:
      case DateTime.thursday:
      case DateTime.saturday:
        return PlanDay(date, 'Koşu', 'Koşu-yürüyüş başlangıç antrenmanı');
      case DateTime.monday:
      case DateTime.friday:
        return PlanDay(date, 'Hafif hareket', '20–30 dakika rahat yürüyüş veya isteğe bağlı yüzme');
      default:
        return PlanDay(date, 'Dinlenme', 'Toparlanma da programın bir parçasıdır.');
    }
  }

  static List<Map<String, int>> intervalsForLevel(int level) {
    final index = (level - 1).clamp(0, _intervals.length - 1);
    final result = <Map<String, int>>[];
    for (final block in _intervals[index]) {
      final run = block[0];
      final walk = block[1];
      final repeats = block[2];
      for (var i = 0; i < repeats; i++) {
        result.add({'run': run, 'walk': walk});
      }
    }
    return result;
  }

  static PlanDecision decide({
    required int daysSinceLastWorkout,
    required int recentHardCount,
    required String pain,
    required String energy,
    required String readiness,
    required int currentLevel,
  }) {
    if (pain == 'Belirgin') {
      return PlanDecision(currentLevel, 'rest', 'Belirgin ağrı bildirdiğin için yoğunluk artışı durduruldu.');
    }
    if (readiness == 'Hayır' || energy == 'Düşük') {
      return PlanDecision(currentLevel, 'lighten', 'Bugünkü hazır oluş/enerji yanıtın nedeniyle daha hafif aktivite önerildi.');
    }
    if (recentHardCount >= 2) {
      return PlanDecision(currentLevel, 'rest', 'Son iki antrenman zor geçtiği için toparlanma önerildi.');
    }
    if (daysSinceLastWorkout >= 7) {
      return PlanDecision((currentLevel - 1).clamp(1, 13), 'return', 'Uzun aradan sonra güvenli dönüş için seviye korunuyor veya azaltılıyor.');
    }
    if (daysSinceLastWorkout >= 4) {
      return PlanDecision(currentLevel, 'same', 'Son günlerde antrenman kaydı olmadığı için koşu süresi artırılmadı.');
    }
    if (pain == 'Hafif' || energy == 'Orta' || readiness == 'Emin değilim') {
      return PlanDecision(currentLevel, 'same', 'Toparlanmayı izlemek için mevcut seviyede kalıyoruz.');
    }
    return PlanDecision((currentLevel + 1).clamp(1, 13), 'controlled_progress', 'Son antrenmanlarını rahat tamamladığın için kontrollü ilerleme önerildi.');
  }
}
