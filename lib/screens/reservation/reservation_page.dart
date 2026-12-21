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
  bool _refreshing = false;
  bool _slowNetwork = false;
  bool _stale = false;
  bool _live = false;
  bool _refreshAfterChange = false;
  // A follow-up list request may reach a replica before the just-confirmed
  // booking. Retain those changes until the next authoritative refresh.
  final Set<String> _confirmed = {};
  int _revision = 0;
  bool get _mutating => _operations.values.any((op) => op != 'done');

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

  Future<void> _refresh({bool initial = false, bool retry = false}) async {
    if (_mutating) {
      _refreshAfterChange = true;
      return;
    }
    if (_refreshing) return;
    final revision = ++_revision;
    setState(() {
      _live = false;
      _refreshing = true;
      _slowNetwork = false;
      _stale = false;
    });
    _slow?.cancel();
    _slow = Timer(const Duration(seconds: 5), () {
      if (mounted && _refreshing && revision == _revision) {
        setState(() => _slowNetwork = true);
      }
    });
    try {
      if (initial) {
        try {
          final cache = await _data.cached(_now);
          if (!mounted) return;
          if (cache != null && revision == _revision) {
            setState(() {
              _buses = cache.buses;
              _bookings = cache.bookings;
            });
          }
        } catch (_) {
          // Discard a corrupt cache and always try the live schedule.
        }
      }
      if (retry) {
        final ok =
            await _data.refreshLogin().timeout(const Duration(seconds: 12));
        if (!ok) throw StateError('请重新登录');
      }
      if (!mounted || revision != _revision) return;
      final data = await _data.load(_now).timeout(const Duration(seconds: 20));
      if (!mounted || revision != _revision) return;
      setState(() {
        _buses = data.buses;
        _bookings = {...data.bookings};
        _confirmed.clear();
        _live = true;
      });
      _persist(includeSchedule: true);
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(() {
          _stale = true;
          _live = false;
        });
      }
    } finally {
      _slow?.cancel();
      if (mounted) {
        setState(() {
          _refreshing = false;
          _slowNetwork = false;
        });
        if (!_live && revision != _revision) _refresh();
      }
    }
  }

  void _persist({bool includeSchedule = false}) {
    unawaited(_data.cache({..._bookings},
        date: includeSchedule ? dayKey(_today) : null,
        timetable: includeSchedule ? _buses : null).catchError((Object _) {}));
  }

  Future<void> _change(Departure bus) async {
    final key = tripKey(bus);
    if (!widget.active || _operations.containsKey(key)) return;
    if (!_live) {
      _message(_refreshing ? '正在核对预约，请稍候' : '请先刷新时刻表');
      return;
    }
    if (bus['unresolvedPeriod'] == true) {
      _message('同一时刻有多个时段，请到北大办事大厅核对预约。');
      return;
    }
    final booking = _bookings[key];
    if (booking != null) {
      if (!await confirmCancellation(context,
              date: bus['abscissa'],
              time: bus['yaxis'],
              route: routeStops(bus).map(shortStop).join(' → ')) ||
          !mounted ||
          !identical(booking, _bookings[key])) {
        return;
      }
    }
    if (!mounted || !widget.active || !_live || _operations.containsKey(key)) {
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
        _bookings[key] = {...result, 'time_id': bus['time_id']};
        HapticFeedback.mediumImpact();
      } else {
        await _data.cancel({
          ...booking as Map<String, dynamic>,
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
            _refresh();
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
              previous['id'] != null &&
              current['id'].toString() == previous['id'].toString() &&
              previous['time_id'] != null &&
              current['time_id'] == null) {
            reconciled[key] = <String, dynamic>{
              ...current,
              'time_id': previous['time_id']
            };
          }
          _confirmed.remove(key);
        } else if (_bookings.containsKey(key)) {
          reconciled[key] = _bookings[key];
        } else {
          reconciled.remove(key);
        }
      }
      setState(() => _bookings = reconciled);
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
                  onBusCardTap: _change,
                  showBusDetails: (bus) => showTripDetails(pane, bus),
                  reservedBuses: _bookings,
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
