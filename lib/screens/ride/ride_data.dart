import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/reservation.dart';
import '../../models/ride_info.dart';
import '../../models/schedule_cache.dart';
import '../../providers/auth_provider.dart';
import '../../services/reservation_service.dart';
import '../../services/ride_history_service.dart';

/// The schedule contains more than one departure at the same time. Keep the
/// resource and period on each departure, even when two labels are identical.
class Departure {
  final String route;
  final String date;
  final String time;
  final String resource;
  final String period;
  final List<Departure> _alternatives;

  const Departure({
    required this.route,
    required this.date,
    required this.time,
    required this.resource,
    required this.period,
  }) : _alternatives = const [];

  Departure._grouped(Departure trip, this._alternatives)
      : route = trip.route,
        date = trip.date,
        time = trip.time,
        resource = trip.resource,
        period = trip.period;

  // A ticket can be retried on its own. Preserve the original alternatives
  // so a retry never makes an ambiguous booking look unique.
  Departure _inSchedule(List<Departure> schedule) {
    if (_alternatives.isNotEmpty) return this;
    final alternatives = schedule
        .where((other) =>
            !identical(other, this) &&
            appointment == other.appointment &&
            (other.route == route || other.resource == resource))
        .toList();
    return alternatives.isEmpty ? this : Departure._grouped(this, alternatives);
  }

  factory Departure.fromBus(Map<String, dynamic> bus) => Departure(
        route: bus['route_name'],
        date: bus['abscissa'],
        time: bus['yaxis'],
        resource: bus['bus_id'].toString(),
        period: bus['time_id'].toString(),
      );

  String get appointment => '$date $time';
  DateTime get starts => DateTime.parse(appointment);
  DateTime get validFrom => starts.subtract(rideWindowEdge);
  DateTime get validUntil => starts.add(rideWindowEdge);
  bool get listed => period.isNotEmpty;
  bool nearby(DateTime now) =>
      starts.difference(now).abs() < rideWindowEdge &&
      route.contains('新') &&
      route.contains('燕');
}

/// time_id identifies the timetable period. hall_appointment_data_id is
/// only a cancellation/QR handle and must never be used as a period.
class _Booking {
  _Booking.fromJson(Map<String, dynamic> row)
      : reservation = Reservation.fromJson(row),
        resource = row['resource_id']?.toString(),
        period = row['time_id']?.toString();

  final Reservation reservation;
  final String? resource;
  final String? period;

  // Multiple resources can have the same displayed name. An explicitly
  // identified, sold-out resource must keep its own pass in that case.
  bool related(Departure trip) =>
      (int.tryParse(resource ?? '') == null
          ? reservation.resourceName == trip.route
          : resource == trip.resource) &&
      (reservation.appointmentTime == trip.appointment ||
          reservation.appointmentTime == '${trip.appointment}:00');

  bool matches(Departure trip) =>
      related(trip) &&
      reservation.resourceName == trip.route &&
      (resource == null || resource == trip.resource) &&
      (period == null || !trip.listed || period == trip.period);
}

enum TicketStatus {
  checking('核对中'),
  booked('乘车码'),
  temporary('临时码'),
  available('待预约'),
  unavailable('未同步');

  final String label;
  const TicketStatus(this.label);
}

/// Never cache the ticket payload. A failed fetch must not show the previous
/// reservation's code or be mistaken for an unreserved departure.
class RideTicket {
  final Departure departure;
  final TicketStatus status;
  final String? code;
  final Reservation? reservation;
  final String? issue;
  final Future<String>? _incomingCode;

  const RideTicket.checking(this.departure)
      : _incomingCode = null,
        status = TicketStatus.checking,
        code = null,
        reservation = null,
        issue = null;

  bool get needsCode =>
      code == null &&
      (status == TicketStatus.booked || status == TicketStatus.temporary);

  const RideTicket.available(this.departure)
      : _incomingCode = null,
        status = TicketStatus.available,
        code = null,
        reservation = null,
        issue = null;

  const RideTicket.withCode(this.departure, this.code,
      {this.reservation, Future<String>? incomingCode})
      : _incomingCode = incomingCode,
        status =
            reservation == null ? TicketStatus.temporary : TicketStatus.booked,
        issue = null;

  const RideTicket.unavailable(this.departure, this.issue)
      : _incomingCode = null,
        status = TicketStatus.unavailable,
        code = null,
        reservation = null;

  Map<String, dynamic> get cardState => {
        'routeName': departure.route,
        'departureTime': departure.time,
        'date': departure.date,
        'validFrom': departure.validFrom,
        'validUntil': departure.validUntil,
        'period': departure.period,
        'resource': departure.resource,
        'canCancel': departure.resource.isNotEmpty,
        'codeType': status.label,
        'qrCode': code,
        'loading': status == TicketStatus.checking || needsCode,
        'errorMessage': issue ?? '',
      };
}

/// Fetch a single reservation snapshot, then resolve independent QR results.
/// Preserve usage order and the ±30 minute window. When booking details
/// cannot identify a unique departure, never guess which pass to issue.
class RideData {
  static const _ambiguous = '时段无法唯一匹配，请到北大办事大厅核对预约';

  final ReservationService _reservations;
  final RideHistoryService _history;
  final DateTime Function() _now;

  RideData(ReservationService reservations, RideHistoryService history,
      {DateTime Function()? clock})
      : _reservations = reservations,
        _history = history,
        _now = clock ?? DateTime.now;

  factory RideData.forUser(AuthProvider auth) =>
      RideData(ReservationService(auth), RideHistoryService(auth));

  DateTime get now => _now();

  Future<List<Departure>> _nearby(
      {void Function()? onMiss, DateTime? at}) async {
    final prefs = await SharedPreferences.getInstance();
    final now = at ?? _now();
    final date = DateFormat('yyyy-MM-dd').format(now);
    var buses = readSchedule(prefs, date);
    if (buses == null) {
      onMiss?.call();
      final fresh = await _reservations.getAllBuses([date]);
      // An overnight response must not replace the new day's timetable.
      if (DateFormat('yyyy-MM-dd').format(_now()) != date) return [];
      await writeSchedule(prefs, date, fresh, onlyIfAbsent: true);
      buses = readSchedule(prefs, date) ?? requireSchedule(fresh);
    }

    final nearby =
        buses.map(Departure.fromBus).where((trip) => trip.nearby(now)).toList();
    return nearby.map((trip) => trip._inSchedule(nearby)).toList();
  }

  // Preserve timetable order on ties. A stale preference must never decide
  // which bus is automatically reserved.
  List<Departure> _rank(List<Departure> trips, List<RideInfo> history) {
    final counts = <(String, String), int>{};
    final timeFormat = DateFormat('HH:mm');
    for (final ride in history) {
      final key = (
        ride.resourceName,
        timeFormat.format(DateTime.parse(ride.appointmentTime))
      );
      counts.update(key, (value) => value + 1, ifAbsent: () => 1);
    }
    int count(Departure trip) => counts[(trip.route, trip.time)] ?? 0;
    final indexed = trips.indexed.toList()
      ..sort((a, b) {
        final order = count(b.$2).compareTo(count(a.$2));
        return order == 0 ? a.$1.compareTo(b.$1) : order;
      });
    return [for (final item in indexed) item.$2];
  }

  Future<List<Departure>> upcoming() async {
    final trips = await _nearby();
    if (trips.length < 2) return trips;
    return _rank(trips, await _history.getRideHistory());
  }

  List<_Booking> _bookings(List<dynamic> rows) =>
      rows.cast<Map<String, dynamic>>().map(_Booking.fromJson).toList();

  Future<List<_Booking>> _snapshot() async =>
      _bookings(await _reservations.fetchMyReservations());

  Future<List<RideInfo>?> _preferences({bool cached = false}) async {
    try {
      final rides = await (cached
          ? _history.cachedRideHistory()
          : _history.getRideHistory());
      if (rides
          .any((ride) => DateTime.tryParse(ride.appointmentTime) == null)) {
        return null;
      }
      return rides;
    } catch (_) {
      // History is an ordering hint. A failure must not hide a valid pass.
      return null;
    }
  }

  /// Show the timetable without waiting for account data. The booking read
  /// and both history queries overlap with a cold timetable request. Never
  /// use the public list alone to decide availability or issue a code.
  Future<({List<RideTicket> tickets, Future<Departure?> preferred})> board(
      void Function(List<RideTicket>) showSchedule) async {
    final now = _now();
    Future<List<RideInfo>?>? history;
    void startRanking() => history ??= _preferences();
    Future<Departure?> preferred(List<Departure> trips) async {
      if (trips.length < 2) return trips.firstOrNull;
      final fresh = await history;
      if (fresh == null) return null;
      return _rank(trips, fresh).first;
    }

    List<Departure>? visible;
    List<_Booking> unaffected = const [];
    void preview() {
      final trips = visible;
      if (trips == null) return;
      final partial = _match(trips, unaffected, includeUnlisted: true);
      if (partial.isEmpty) return;
      showSchedule([
        for (final ticket in partial)
          if (ticket.status == TicketStatus.booked)
            ticket
          else
            RideTicket.checking(ticket.departure),
      ]);
    }

    final timetable =
        _nearby(onMiss: startRanking, at: now).then((trips) async {
      if (trips.length > 1) startRanking();
      final cached = trips.length > 1 ? await _preferences(cached: true) : null;
      final ordered = cached == null ? trips : _rank(trips, cached);
      visible = ordered;
      preview();
      return (ordered, preferred(trips));
    });
    final reservations = _reservations.fetchMyReservations(
        nearby: now,
        onUnchanged: (rows) {
          unaffected = _bookings(rows);
          preview();
        });
    final ((trips, choice), rows) = await (timetable, reservations).wait;
    final cards = _match(trips, _bookings(rows), includeUnlisted: true);
    return (tickets: cards, preferred: choice);
  }

  Future<List<RideTicket>> tickets(List<Departure> trips,
      {bool includeUnlisted = false}) async {
    if (trips.isEmpty && !includeUnlisted) return [];
    final bookings = await _snapshot();
    return Future.wait(_match(trips, bookings, includeUnlisted: includeUnlisted)
        .map(loadCode));
  }

  List<RideTicket> _match(List<Departure> trips, List<_Booking> bookings,
      {required bool includeUnlisted}) {
    final missing = <Departure>[];
    final now = _now();
    for (final booking in bookings) {
      if (!includeUnlisted ||
          trips.any(booking.related) ||
          missing.any(booking.related)) {
        continue;
      }
      // Availability omits full buses. A personal booking is still a valid
      // ticket but must not become a new offer or enter the public cache.
      final start = DateTime.tryParse(booking.reservation.appointmentTime);
      if (start == null) continue;
      final resource = booking.resource ?? '';
      final trip = Departure(
        date: DateFormat('yyyy-MM-dd').format(start),
        time: DateFormat('HH:mm').format(start),
        resource: int.tryParse(resource) == null ? '' : resource,
        period: '',
        route: booking.reservation.resourceName,
      );
      if (booking.matches(trip) && trip.nearby(now)) missing.add(trip);
    }
    final schedule = [...missing, ...trips];
    return [
      for (final trip in schedule)
        _resolve(trip._inSchedule(schedule), bookings)
    ];
  }

  RideTicket _resolve(Departure trip, List<_Booking> bookings,
      {bool expectBooking = false}) {
    final candidates = bookings.where((b) => b.related(trip)).toList();
    if (candidates.isNotEmpty) {
      if (candidates.length != 1 ||
          !candidates.single.matches(trip) ||
          trip._alternatives.any(candidates.single.matches)) {
        return RideTicket.unavailable(trip, _ambiguous);
      }
      return RideTicket.withCode(trip, null,
          reservation: candidates.single.reservation);
    }
    if (expectBooking) {
      return RideTicket.unavailable(trip, '预约已提交，暂未同步到班次');
    }
    if (!trip.listed) {
      return RideTicket.unavailable(trip, '该班次已不在预约列表中，请下拉刷新');
    }
    if (trip.starts.isAfter(_now())) return RideTicket.available(trip);
    // Temporary codes take only resource and start time. The endpoint has
    // no period argument, so it cannot distinguish these alternatives.
    if (trip._alternatives.any((other) => other.resource == trip.resource)) {
      return RideTicket.unavailable(trip, _ambiguous);
    }
    return RideTicket.withCode(trip, null);
  }

  Future<RideTicket> loadCode(RideTicket ticket) async {
    if (!ticket.needsCode) return ticket;
    final trip = ticket.departure;
    final reservation = ticket.reservation;
    try {
      final code = await (ticket._incomingCode ??
          (reservation == null
              ? _reservations.getTempQRCode(trip.resource, trip.appointment)
              : _reservations.getReservationQRCode(reservation.id.toString(),
                  reservation.hallAppointmentDataId.toString())));
      if (code.isNotEmpty) {
        return RideTicket.withCode(trip, code, reservation: reservation);
      }
    } catch (_) {
      // A code error doesn't invalidate a reservation or another pass.
    }
    return RideTicket.unavailable(
        trip, reservation == null ? '暂时无法获取临时码' : '已预约，暂时无法获取乘车码');
  }

  bool allowsAutomaticReservation(Departure trip) =>
      trip.listed &&
      trip._alternatives.isEmpty &&
      trip.starts.isAfter(_now()) &&
      _reservations.allowsAutomaticReservation(
          trip.resource, trip.date, trip.period, trip.time);

  Future<RideTicket> reserve(Departure trip) async {
    if (!trip.listed) throw StateError('请先刷新时刻表');
    if (!trip.starts.isAfter(_now())) return (await tickets([trip])).single;
    final response = await _reservations.makeReservation(
        trip.resource, trip.date, trip.period,
        departureTime: trip.time);
    // A successful POST can supply both QR handles. Fetch the code while
    // confirming the booking, but don't expose it until both IDs and the
    // departure match. Never speculate for an ambiguous period.
    final id = int.tryParse(response['id'].toString());
    final detail =
        int.tryParse(response['hall_appointment_data_id'].toString());
    final incoming = id != null &&
            id > 0 &&
            detail != null &&
            detail > 0 &&
            trip._alternatives.isEmpty
        ? _reservations
            .getReservationQRCode('$id', '$detail')
            .catchError((Object _) => '')
        : null;
    final checked = _resolve(trip, await _snapshot(), expectBooking: true);
    final booking = checked.reservation;
    if (booking == null) return checked;
    if ((id != null && id != booking.id) ||
        (detail != null && detail != booking.hallAppointmentDataId)) {
      return RideTicket.unavailable(trip, '预约已提交，暂未同步到班次');
    }
    return RideTicket.withCode(trip, null,
        reservation: booking, incomingCode: incoming);
  }

  /// A record that came only from personal bookings disappears on cancel.
  /// Its absent period ID must never be used to make a second reservation.
  Future<RideTicket?> cancel(RideTicket ticket) async {
    final reservation = ticket.reservation!;
    final trip = ticket.departure;
    if (trip.resource.isEmpty) throw StateError('请先核对班次');
    if (!trip.starts.isAfter(_now())) return (await tickets([trip])).single;
    await _reservations.cancelReservation(
      reservation.id.toString(),
      reservation.hallAppointmentDataId.toString(),
      resourceId: trip.resource,
      date: trip.date,
      period: trip.listed ? trip.period : null,
      departureTime: trip.time,
    );
    return trip.listed ? _resolve(trip, const []) : null;
  }
}
