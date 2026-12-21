import '../history_data.dart';

int? summaryYear(DateTime now) => switch (now.month) {
      12 => now.year,
      1 => now.year - 1,
      _ => null,
    };

typedef Favourite = ({String route, String time});

class AnnualData {
  AnnualData(RideHistory data, this.year) {
    for (final trip in data.trips) {
      if (trip.departure.year != year) continue;
      trips.add(trip);
      days.add(trip.date);
      months[trip.departure.month - 1]++;
      if (trip.checked) checked++;
      if (trip.missed) missed++;
      final key = (time: trip.time, route: trip.route);
      _frequency[key] = (_frequency[key] ?? 0) + 1;
      final minute = trip.departure.hour * 60 + trip.departure.minute;
      if (minute < 720) _mornings[trip.time] = (_mornings[trip.time] ?? 0) + 1;
      if (minute >= 1050) {
        _evenings[trip.time] = (_evenings[trip.time] ?? 0) + 1;
      }
    }
  }

  final int year;
  final trips = <Trip>[];
  final days = <DateTime>{};
  final months = List.filled(12, 0);
  int checked = 0;
  int missed = 0;
  final _frequency = <Favourite, int>{};
  final _mornings = <String, int>{};
  final _evenings = <String, int>{};
  late final favourite = _mode(_frequency);
  late final morning = _mode(_mornings);
  late final evening = _mode(_evenings);
  int get busiest => months.indexOf(months.reduce((a, b) => a > b ? a : b));
  int get activeMonths => months.where((n) => n > 0).length;

  MapEntry<T, int>? _mode<T>(Map<T, int> items) => items.isEmpty
      ? null
      : items.entries.reduce((a, b) => a.value >= b.value ? a : b);

  (String, String) get keyword {
    if (months.every((count) => count >= 10)) {
      return ('四季常客', '连续 12 个月，每月预约至少 10 次。');
    }
    if (trips.isNotEmpty && checked == trips.length) {
      return ('全勤', '每次预约都留下了签到记录。');
    }
    if (evening != null && evening!.key.compareTo('21:30') >= 0) {
      return ('夜归人', '傍晚以后，你最常预约 ${evening!.key} 的班车。');
    }
    if (morning != null && morning!.key.compareTo('08:30') <= 0) {
      return ('早鸟', '上午的班车里，你最常选择 ${morning!.key} 出发。');
    }
    if (favourite != null && favourite!.value >= 5) {
      return ('熟悉的路线', '同一趟班车，一年里你预约了 ${favourite!.value} 次。');
    }
    return ('沿途', '这一年，有 ${days.length} 天留下了班车预约。');
  }

  String get shareText =>
      '$year 年，我在 ${days.length} 天里共预约 ${trips.length} 次班车。年度关键词「${keyword.$1}」。来自 Marchkov Helper';
}
