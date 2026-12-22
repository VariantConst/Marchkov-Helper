import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/dau_service.dart';
import '../../services/version_service.dart';
import '../../widgets/calendar_layout.dart';
import '../../widgets/confirm_cancellation.dart';
import 'bus_list.dart';
import 'bus_route_card.dart';
import 'origin_picker.dart';
import 'reservation_calendar.dart';
import 'reservation_data.dart';
import 'timetable.dart';

class ReservationPage extends StatefulWidget {
  const ReservationPage(
      {super.key, this.source, this.clock, this.active = true});

  final ScheduleSource? source;
  final DateTime Function()? clock;
  final bool active;

  @override
  State<ReservationPage> createState() => _ReservationPageState();
}

class _ReservationPageState extends State<ReservationPage>
    with WidgetsBindingObserver {
  DateTime get _now => widget.clock?.call() ?? DateTime.now();
  late final ScheduleSource _data;
  late DateTime _today;
  late DateTime _day;
  String? _origin;
  List<Departure>? _buses;
  Reservations _bookings = {};
  final _operations = <String, String>{};
  final _cooldowns = <String, Timer>{};
  Timer? _minute;
  Timer? _slow;
  Completer<void>? _sync;
  bool get _refreshing => _sync != null;
  bool _slowNetwork = false;
  bool _stale = false;
  bool _live = false;
  bool _refreshAfterChange = false;
  // A follow-up list request may reach a replica before the just-confirmed
  // booking. Retain those changes until the next authoritative refresh.
  final Set<String> _confirmed = {};
  int _revision = 0;
  bool get _mutating =>
      _operations.values.any((op) => op == 'reserving' || op == 'cancelling');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _data = widget.source ?? CampusSchedule(context.read<AuthProvider>());
    _day = _today = DateUtils.dateOnly(_now);
    _tick();
    _refresh(initial: true);
    if (widget.source == null) {
      unawaited(DauService(VersionService()).sendDailyActive());
    }
  }

  @override
  void didUpdateWidget(ReservationPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active == oldWidget.active) return;
    if (widget.active) {
      _resume();
    } else {
      _minute?.cancel();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.active) {
      _resume();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _minute?.cancel();
    }
  }

  void _resume() {
    _tick();
    _refresh();
  }

  void _tick() {
    _minute?.cancel();
    final now = _now;
    final date = DateUtils.dateOnly(now);
    if (_today != date) {
      _today = date;
      _origin = null;
      if (_day.isBefore(date) || _day.difference(date).inDays > 6) _day = date;
      _live = false;
      _buses = null;
      _bookings = {};
      _confirmed.clear();
      _sync = null;
      _revision++;
    }
    _minute = Timer(
        const Duration(minutes: 1) -
            Duration(seconds: now.second, milliseconds: now.millisecond), () {
      if (!mounted || !widget.active) return;
      final previous = _today;
      setState(_tick);
      if (previous != _today) _refresh();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _minute?.cancel();
    _slow?.cancel();
    for (final timer in _cooldowns.values) {
      timer.cancel();
    }
    super.dispose();
  }

  Future<void> _preview(int revision) async {
    try {
      final cache = await _data.cached(_now);
      if (!mounted || cache == null || !_refreshing || revision != _revision) {
        return;
      }
      setState(() {
        _buses = cache.buses;
        _bookings = {...cache.bookings};
      });
    } catch (_) {
      // A failed cache read cannot delay or replace the live schedule.
    }
  }

  Future<void> _refresh({
    bool initial = false,
    bool retry = false,
    bool afterChange = false,
  }) async {
    if (_refreshing && !afterChange) return _sync!.future;
    final sync = Completer<void>();
    bool current() => mounted && _sync == sync;
    final revision = ++_revision;
    setState(() {
      _live = false;
      _sync = sync;
      _slowNetwork = false;
      if (_buses == null) _stale = false;
    });
    _slow?.cancel();
    _slow = Timer(const Duration(seconds: 5), () {
      if (current()) {
        setState(() => _slowNetwork = true);
      }
    });
    try {
      if (initial) unawaited(_preview(revision));
      if (retry) {
        final ok =
            await _data.refreshLogin().timeout(const Duration(seconds: 12));
        if (!ok) throw StateError('请重新登录');
      }
      if (!current()) return;
      final data = await _data.load(_now).timeout(const Duration(seconds: 20));
      if (!current()) return;
      setState(() {
        // A tap supersedes only the personal snapshot. Keep the refreshed
        // timetable without restarting the full set of requests.
        _buses = data.buses;
        if (revision == _revision && !_mutating) {
          _bookings = {...data.bookings};
          _confirmed.clear();
          _live = true;
          _stale = false;
        }
      });
      _persist(includeSchedule: true);
    } catch (_) {
      if (current() && revision == _revision) {
        setState(() {
          _stale = true;
          _live = false;
        });
      }
    } finally {
      sync.complete();
      if (current()) {
        _slow?.cancel();
        setState(() {
          _sync = null;
          _slowNetwork = false;
        });
      }
    }
  }

  void _persist({bool includeSchedule = false}) {
    unawaited(_data.cache({..._bookings},
        date: includeSchedule ? dayKey(_today) : null,
        timetable: includeSchedule ? _buses : null).catchError((Object _) {}));
  }

  // A refresh can finish between drawing a button and a tap, or while the
  // cancellation dialog is open. Never flip that tap into the other action.
  bool _stillCurrent(Departure bus, Map<String, dynamic>? shown) {
    if (_stale || _buses == null || !DateUtils.isSameDay(_today, _now)) {
      return false;
    }
    final key = tripKey(bus);
    final current = _bookings[key];
    bool sameService(Departure other) =>
        tripKey(other) == key && other['route_name'] == bus['route_name'];
    bool samePeriod(Departure other) =>
        other['time_id'].toString() == bus['time_id'].toString();
    if (shown == null) {
      return current == null &&
          _buses!.any((other) => sameService(other) && samePeriod(other));
    }
    if ((!_live && !_confirmed.contains(key)) ||
        current is! Map ||
        current['multiple'] == true) {
      return false;
    }
    for (final field in ['id', 'hall_appointment_data_id']) {
      final id = current[field].toString();
      if (int.tryParse(id) == null || id != shown[field].toString()) {
        return false;
      }
    }
    return withBookedDepartures(_buses!, _bookings).any((other) =>
        sameService(other) &&
        other['unresolvedPeriod'] != true &&
        (other['time_id'] == null ||
            bus['time_id'] == null ||
            samePeriod(other)));
  }

  Future<void> _change(Departure bus, Map<String, dynamic>? booking) async {
    final key = tripKey(bus);
    if (!widget.active || _operations.containsKey(key)) return;
    if (_stale) {
      _message('请先刷新时刻表');
      return;
    }
    if (bus['unresolvedPeriod'] == true) {
      _message('同一时刻有多个时段，请到北大办事大厅核对预约。');
      return;
    }
    if (booking != null) {
      _operations[key] = 'confirming';
      try {
        if (!await confirmCancellation(context,
                date: bus['abscissa'],
                time: bus['yaxis'],
                route: routeStops(bus).map(shortStop).join(' → ')) ||
            !mounted ||
            !widget.active) {
          return;
        }
        // Open the dialog immediately. Only the destructive action needs
        // the current server IDs, never rely on the cached handles alone.
        if (!_live && _refreshing) {
          setState(() => _operations[key] = 'checking');
          await _sync!.future;
        }
      } finally {
        if (mounted) setState(() => _operations.remove(key));
      }
    }
    if (!mounted || !widget.active || _operations.containsKey(key)) return;
    if (!_stillCurrent(bus, booking)) {
      _message('班次或预约状态已更新，请重新核对');
      return;
    }
    if (booking == null && bus['time_id'] == null) {
      _message('这趟班车暂时不可预约');
      return;
    }
    if (departureAt(bus)?.isAfter(_now) != true) {
      _message('这趟班车已过发车时间');
      _refresh();
      return;
    }
    // A read started before this tap must never roll a mutation back.
    _revision++;
    setState(
        () => _operations[key] = booking == null ? 'reserving' : 'cancelling');
    var success = false;
    try {
      if (booking == null) {
        final result =
            await _data.reserve(bus).timeout(const Duration(seconds: 20));
        if (!mounted) return;
        _bookings[key] = {
          ...result,
          'time_id': bus['time_id'],
          // The last seat may disappear from the concurrent public query.
          'departure': <String, dynamic>{
            for (final field in ['bus_id', 'abscissa', 'yaxis', 'route_name'])
              field: bus[field],
          },
        };
        HapticFeedback.mediumImpact();
      } else {
        await _data.cancel({
          ...booking,
          for (final key in ['bus_id', 'abscissa', 'time_id', 'yaxis'])
            key: bus[key],
        }).timeout(const Duration(seconds: 20));
        if (!mounted) return;
        _bookings.remove(key);
        HapticFeedback.lightImpact();
      }
      _confirmed.add(key);
      success = true;
      _persist();
    } catch (error) {
      if (!mounted) return;
      _live = false;
      _stale = true;
      _refreshAfterChange = true;
      _message(error is TimeoutException
          ? '结果尚未确认，正在刷新预约'
          : '操作未完成，${error.toString().replaceFirst(RegExp(r"^(Exception|Bad state): "), "")}');
    } finally {
      if (mounted) {
        setState(() {
          if (success) {
            // Show the completed state immediately. Debounce only the tap.
            _operations[key] = 'done';
            _cooldowns[key] = Timer(const Duration(seconds: 2), () {
              _cooldowns.remove(key);
              if (mounted) setState(() => _operations.remove(key));
            });
          } else {
            _operations.remove(key);
          }
        });
        if (!_mutating) {
          if (_refreshAfterChange) {
            _refreshAfterChange = false;
            _refresh(afterChange: true);
          } else if (success) {
            _reconcile();
          }
        }
      }
    }
  }

  Future<void> _reconcile() async {
    final revision = ++_revision;
    try {
      final latest =
          await _data.reservations(_now).timeout(const Duration(seconds: 12));
      if (!mounted || revision != _revision) return;
      final reconciled = {...latest};
      for (final key in _confirmed.toList()) {
        if (_bookings.containsKey(key) == latest.containsKey(key)) {
          final previous = _bookings[key];
          final current = latest[key];
          if (previous is Map &&
              current is Map &&
              current['multiple'] != true) {
            if (current['id'].toString() != previous['id'].toString()) {
              // A lagging list can still contain a prior booking for the
              // same departure after a cancellation and deliberate rebook.
              reconciled[key] = previous;
              continue;
            }
            reconciled[key] = <String, dynamic>{
              ...current,
              for (final field in ['time_id', 'departure'])
                if (current[field] == null && previous[field] != null)
                  field: previous[field],
            };
          }
          _confirmed.remove(key);
        } else if (_bookings.containsKey(key)) {
          reconciled[key] = _bookings[key];
        } else {
          reconciled.remove(key);
        }
      }
      setState(() {
        _bookings = reconciled;
        _live = true;
      });
      _persist();
    } catch (_) {
      // The mutation itself succeeded. Keep its confirmed result.
      if (mounted && revision == _revision) setState(() => _stale = true);
    }
  }

  void _message(String text) {
    if (!mounted || !widget.active) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final now = _now;
    final displayed = {..._bookings};
    final rows = withBookedDepartures(_buses ?? const <Departure>[], _bookings)
        .where((b) => departureAt(b)?.isAfter(now) == true);
    final day = dayKey(_day);
    final visible = rows.where((b) => b['abscissa'] == day).toList();
    final origins = originCounts(visible);
    final origin =
        origins.length > 1 && origins.containsKey(_origin) ? _origin : null;
    final matching = origin == null
        ? visible
        : visible
            .where((bus) => routeStops(bus).firstOrNull == origin)
            .toList();
    final dates = {
      for (final bus in rows)
        if (_bookings.containsKey(tripKey(bus))) bus['abscissa'].toString()
    };
    final theme = Theme.of(context);
    final retry = TextButton.icon(
        onPressed: () => _refresh(retry: true),
        icon: const Icon(Icons.refresh_rounded, size: 18),
        label: const Text('重试'));
    return Scaffold(
        body: CalendarLayout(
      controls: ReservationHeader(
        focusedDay: _day,
        selectedDay: _day,
        today: _today,
        reservedDates: dates,
        onDaySelected: (date, _) => setState(() {
          _day = date;
          _origin = null;
        }),
      ),
      expandedDetails: _buses == null
          ? null
          : Column(children: [
              ReservedTrips(
                  buses: visible,
                  reserved: _bookings,
                  onDetails: (bus) => showTripDetails(context, bus)),
              if (origins.length > 1 && MediaQuery.sizeOf(context).width >= 760)
                OriginPicker(
                    origins: origins,
                    origin: origin,
                    onChange: (choice) => setState(() => _origin = choice)),
            ]),
      schedule: Builder(builder: (pane) {
        return RefreshIndicator(
          onRefresh: _refresh,
          child: _buses == null
              ? ListView(
                  padding:
                      const EdgeInsets.symmetric(vertical: 56, horizontal: 18),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                      Center(
                          child: _stale
                              ? Icon(Icons.cloud_off_rounded,
                                  size: 32, color: theme.colorScheme.primary)
                              : const SizedBox.square(
                                  dimension: 25,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2.4))),
                      const SizedBox(height: 14),
                      Text(
                          _stale
                              ? '未能更新班次'
                              : _slowNetwork
                                  ? '网络较慢，仍在加载班次'
                                  : '正在获取班次',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleSmall),
                      if (_stale) Center(child: retry),
                    ])
              : BusList(
                  key: ValueKey((day, origin)),
                  filteredBusList: matching,
                  onBusCardTap: (bus) => _change(bus, displayed[tripKey(bus)]),
                  showBusDetails: (bus) => showTripDetails(pane, bus),
                  reservedBuses: displayed,
                  buttonCooldowns: _operations,
                  isRefreshing: _refreshing,
                  separatePane: MediaQuery.sizeOf(context).width >= 760,
                  notice: !_stale
                      ? origin == null
                          ? null
                          : Align(
                              alignment: Alignment.centerLeft,
                              child: InputChip(
                                  label: Text('$origin始发'),
                                  deleteButtonTooltipMessage: '清除筛选',
                                  onDeleted: () =>
                                      setState(() => _origin = null)))
                      : Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Row(children: [
                            Expanded(
                                child: Text('未能同步，显示上次的班次',
                                    style: theme.textTheme.bodySmall)),
                            retry,
                          ])),
                ),
        );
      }),
    ));
  }
}
