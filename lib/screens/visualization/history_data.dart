import '../../models/ride_info.dart';
import '../../providers/visualization_settings_provider.dart';

String digits(int number) => number.toString().padLeft(2, '0');
String timeOf(DateTime time) => '${digits(time.hour)}:${digits(time.minute)}';
String dayOf(DateTime date) => '${date.month}月${date.day}日';
String weekdayOf(DateTime day) => '周${'一二三四五六日'[day.weekday - 1]}';
String dateOf(DateTime date) => '${date.year}年${dayOf(date)}';
String percentage(int count, int total) =>
    total == 0 ? '—' : '${(count / total * 100).toStringAsFixed(1)}%';

DateTime dayOnly(DateTime date) => DateTime(date.year, date.month, date.day);
DateTime shiftDay(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

// Week and month grids use calendar days even when clocks change locally.
int calendarDistance(DateTime first, DateTime last) =>
    DateTime.utc(last.year, last.month, last.day)
        .difference(DateTime.utc(first.year, first.month, first.day))
        .inDays;

enum Direction { yanyuan, changping, other }

Direction directionOf(String route) {
  // Match whole stops. 新燕园 also contains 燕园. Multi-stop departures
  // may include 200号, 肖家河 or 西二旗 on the way.
  final stops = route
      .split(RegExp(r'→|->|至|到'))
      .map((stop) => stop.trim().replaceFirst(RegExp(r'校区$'), ''))
      .where((stop) => stop.isNotEmpty)
      .toList();
  if (stops.length < 2) return Direction.other;
  if (stops.last == '燕园') return Direction.yanyuan;
  if (stops.first == '燕园' && stops.contains('新燕园')) {
    return Direction.changping;
  }
  return Direction.other;
}

class Trip {
  Trip._(this.ride, this.departure, this.checkIn);
  final RideInfo ride;
  final DateTime departure;
  final DateTime? checkIn;

  // Dart normalizes invalid dates like 2026-02-31 instead of rejecting them.
  // The service returns local campus times in YYYY-MM-DD HH:mm[:ss].
  static final _stamp =
      RegExp(r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})(?::(\d{2}))?');
  static DateTime? _parseTime(String? raw) {
    if (raw == null) return null;
    final text = raw.trim();
    final parts = _stamp.firstMatch(text);
    if (parts == null) return null;
    final day = int.parse(parts[3]!);
    final month = int.parse(parts[2]!);
    final year = int.parse(parts[1]!);
    if (year < 1 ||
        month < 1 ||
        month > 12 ||
        day < 1 ||
        day > DateTime.utc(year, month + 1, 0).day ||
        int.parse(parts[4]!) > 23 ||
        int.parse(parts[5]!) > 59 ||
        int.parse(parts[6] ?? '0') > 59) {
      return null;
    }
    return DateTime.tryParse(text)?.toLocal();
  }

  static Trip? parse(RideInfo ride) {
    final date = _parseTime(ride.appointmentTime);
    if (date == null) return null;
    final sign = _parseTime(ride.appointmentSignTime);
    return Trip._(ride, date, sign);
  }

  DateTime get date => dayOnly(departure);
  String get time => timeOf(departure);
  String get route => ride.resourceName.trim();
  bool get checked => ride.statusName.trim() == '已签到';

  // The history endpoint provides completed trips only. A reservation that
  // remains unscanned is marked 已预约 there. Ignore other statuses in rates.
  bool get missed =>
      ride.statusName.trim() == '已预约' || ride.statusName.trim() == '已违约';
  String get status => missed
      ? '已违约'
      : ride.statusName.trim().isEmpty
          ? '状态未知'
          : ride.statusName.trim();

  int? get checkInDelta =>
      checked ? checkIn?.difference(departure).inMinutes : null;
}

class DayRate {
  const DayRate(this.date, this.missed, this.total);
  final DateTime date;
  final int missed;
  final int total;
  double get rate => missed / total;
}

class RideHistory {
  RideHistory._(this.trips, this.today, this.start) {
    for (final trip in trips) {
      (days[trip.date] ??= []).add(trip);
    }
  }

  factory RideHistory(Iterable<RideInfo> source, {DateTime? now}) {
    final instant = now ?? DateTime.now();
    final trips = source
        .map(Trip.parse)
        .whereType<Trip>()
        .where((e) => !e.departure.isAfter(instant))
        .toList()
      ..sort((a, b) {
        final order = a.departure.compareTo(b.departure);
        return order == 0 ? a.ride.id.compareTo(b.ride.id) : order;
      });
    final today = dayOnly(instant);
    return RideHistory._(
        trips, today, trips.isEmpty ? shiftDay(today, -30) : trips.first.date);
  }

  final DateTime today;
  final DateTime start;
  final List<Trip> trips;
  final Map<DateTime, List<Trip>> days = {};
  late final int checked = trips.where((trip) => trip.checked).length;
  late final int missed = trips.where((trip) => trip.missed).length;
  int get classified => checked + missed;
  DateTime get lastDay => trips.isEmpty ? today : trips.last.date;

  RideHistory filtered(TimeRange range) {
    final length = switch (range) {
      TimeRange.threeMonths => 90,
      TimeRange.sixMonths => 180,
      TimeRange.oneYear => 365,
      TimeRange.all => null,
    };
    if (length == null) return this;
    final cutoff = shiftDay(today, 1 - length);
    return RideHistory._(
        trips.where((t) => !t.departure.isBefore(cutoff)).toList(),
        today,
        cutoff);
  }

  // Include the observation date and the preceding 29 calendar days.
  // Each booking has the same weight, even on days with multiple trips.
  late final List<DayRate> trend = _trend();
  List<DayRate> _trend() {
    final observations = <DayRate>[];
    var missed = 0;
    var total = 0;
    var first = 0;
    for (final group in days.entries) {
      final cutoff = shiftDay(group.key, -29);
      while (first < trips.length && trips[first].departure.isBefore(cutoff)) {
        final trip = trips[first++];
        if (trip.missed) missed--;
        if (trip.checked || trip.missed) total--;
      }
      if (!group.value.any((trip) => trip.checked || trip.missed)) continue;
      for (final trip in group.value) {
        if (trip.missed) missed++;
        if (trip.checked || trip.missed) total++;
      }
      observations.add(DayRate(group.key, missed, total));
    }
    return observations;
  }
}

class DepartureCounts {
  DepartureCounts(RideHistory history) {
    for (final trip in history.trips) {
      final direction = directionOf(trip.route);
      hours[trip.departure.hour][direction.index]++;
      totals[direction.index]++;
    }
  }
  final hours =
      List.generate(24, (_) => List.filled(Direction.values.length, 0));
  final totals = List.filled(Direction.values.length, 0);
  int countAt(int index) => hours[index].fold(0, (sum, value) => sum + value);
  int get firstHour {
    final first = hours.indexWhere((item) => item.any((count) => count > 0));
    return first < 0 || first > 6 ? 6 : first;
  }
}

class SignCounts {
  SignCounts(RideHistory history) {
    for (final trip in history.trips) {
      final delta = trip.checkInDelta;
      if (delta == null) continue;
      minutes[delta.clamp(-10, 10) + 10]++;
      delta < 0
          ? early++
          : delta > 0
              ? after++
              : near++;
    }
  }
  final minutes = List.filled(21, 0);
  int early = 0;
  int near = 0;
  int after = 0;
  int get total => early + near + after;

  static String label(int offset) {
    if (offset == 0) return '相差不足 1 分钟';
    final suffix = offset.abs() == 10 ? '以上' : '';
    return '${offset < 0 ? '提前' : '晚于发车'} ${offset.abs()} 分钟$suffix';
  }
}
