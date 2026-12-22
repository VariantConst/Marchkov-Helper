import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../providers/auth_provider.dart';
import '../../widgets/confirm_cancellation.dart';
import '../../providers/brightness_provider.dart';
import '../settings/ride_settings_page.dart';
import 'ride_board.dart';
import 'ride_data.dart';

class RidePage extends StatefulWidget {
  const RidePage({super.key, this.onOpenSchedule, this.data});

  final VoidCallback? onOpenSchedule;
  final RideData? data;

  @override
  RidePageState createState() => RidePageState();
}

class RidePageState extends State<RidePage>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  @override
  bool get wantKeepAlive => true;

  late final _data =
      widget.data ?? RideData.forUser(context.read<AuthProvider>());
  late final _brightness = context.read<BrightnessProvider>();
  BrightnessControlMode? _brightnessMode;

  List<RideTicket> _tickets = const [];
  int? _activeWrite;
  int _attempt = 0;
  Timer? _slowTimer;
  Timer? _boundary;
  final _passDeadlines = <DateTime>{};
  late final _clock = ValueNotifier<DateTime>(_data.now);
  late DateTime _loadedAt;
  bool _background = false;
  bool _renewPending = false;
  bool _autoOnRetry = true;
  DateTime? _lastRetry;
  bool _loading = true;
  bool _failed = false;
  bool _slow = false;
  bool _relogging = false;
  final Set<RideTicket> _checking = {};
  bool _interacted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) refreshSettings();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _boundary?.cancel();
    _clock.dispose();
    _slowTimer?.cancel();
    if (_brightnessMode == BrightnessControlMode.auto) {
      _brightness.disableAutoMode();
    } else if (_brightnessMode == BrightnessControlMode.manual) {
      _brightness.cleanup();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _background = false;
      _checkWindow();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _background = true;
      _boundary?.cancel();
    }
  }

  bool _expired(DateTime now) =>
      !DateUtils.isSameDay(_loadedAt, now) ||
      _tickets.any((ticket) => !ticket.departure.nearby(now));

  // Wake only when an action expires, a pass leaves the ride window or the
  // calendar changes. Do not poll the server while someone is boarding.
  void _armBoundary(DateTime now) {
    _boundary?.cancel();
    if (_background) return;
    var next = DateTime(now.year, now.month, now.day + 1);
    // An expanded code can outlive the list behind it after a failed
    // refresh. Keep only its deadline, never the code or reservation.
    _passDeadlines.removeWhere((time) => !time.isAfter(now));
    for (final ticket in _tickets) {
      final trip = ticket.departure;
      if (ticket.code != null) _passDeadlines.add(trip.validUntil);
      final boundary = trip.starts.isAfter(now) ? trip.starts : trip.validUntil;
      if (boundary.isBefore(next)) next = boundary;
    }
    for (final deadline in _passDeadlines) {
      if (deadline.isBefore(next)) next = deadline;
    }
    _boundary = Timer(next.difference(_data.now), _checkWindow);
  }

  void _checkWindow() {
    if (!mounted) return;
    final now = _data.now;
    _clock.value = now;
    if (_renewPending || _expired(now)) {
      // Hide the stale pass immediately. If a write is pending, let its
      // result settle before reading the next snapshot, never replay it.
      if (_activeWrite != null || _relogging || _background) {
        _renewPending = true;
        setState(() => _loading = true);
      } else {
        _load(allowAuto: false);
      }
      return;
    }
    setState(() {});
    _armBoundary(now);
  }

  Future<void> refreshSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _brightnessMode =
          BrightnessControlMode.fromStoredIndex(prefs.getInt('brightnessMode'));
    });
    switch (_brightnessMode) {
      case BrightnessControlMode.auto:
        await _brightness.enableAutoMode();
      case BrightnessControlMode.manual:
        await _brightness.disableAutoMode();
      case BrightnessControlMode.none:
        await _brightness.cleanup();
      case null:
        break;
    }
  }

  /// A clock-initiated refresh and its retries are read-only. Folding,
  /// rotation and theme changes never start a booking.
  Future<void> _load({bool relogin = false, bool allowAuto = true}) async {
    if (_activeWrite != null || _relogging) return;
    final attempt = ++_attempt;
    bool current() => mounted && attempt == _attempt;
    _autoOnRetry = allowAuto;
    _renewPending = false;
    _loadedAt = _data.now;
    _clock.value = _loadedAt;
    _slowTimer?.cancel();
    setState(() {
      _checking.clear();
      _interacted = false;
      _tickets = const [];
      _loading = true;
      _failed = false;
      _slow = false;
      _relogging = relogin;
    });
    _armBoundary(_loadedAt);

    try {
      if (relogin) {
        await context.read<AuthProvider>().reloginWithSavedCredentials();
        if (!current()) return;
        setState(() => _relogging = false);
      }
      _slowTimer = Timer(const Duration(seconds: 2), () {
        if (current() && _loading && _activeWrite == null) {
          setState(() => _slow = true);
        }
      });
      final prefs = await SharedPreferences.getInstance();
      if (!current()) return;
      final auto =
          allowAuto && (prefs.getBool('autoReservationEnabled') ?? false);
      final board = await _data.board((preview) {
        if (!current() || _expired(_data.now)) return;
        setState(() => _present(preview, attempt));
        _armBoundary(_data.now);
      });
      if (!current() || _expired(_data.now)) return;
      _present(board.tickets, attempt);
      if (_expired(_data.now)) return;
      if (auto &&
          !_background &&
          _tickets.isNotEmpty &&
          _tickets.first.departure.listed) {
        unawaited(_autoBook(board.preferred, attempt));
      }
    } catch (_) {
      if (current()) {
        _tickets = const [];
        _failed = true;
      }
    } finally {
      if (current()) {
        _slowTimer?.cancel();
        setState(() {
          _loading = false;
          _relogging = false;
        });
        _checkWindow();
      }
    }
  }

  // If one departure is being booked on the timetable, other booked
  // passes can arrive early. Keep a code or its pending request only for
  // the same reservation in this exact refresh, never across refreshes.
  void _present(List<RideTicket> next, int attempt) {
    for (var i = 0; i < next.length; i++) {
      final card = next[i];
      if (!card.needsCode) continue;
      final pass = card.reservation;
      if (pass != null) {
        final existing = _tickets
            .where((t) =>
                t.reservation?.id == pass.id &&
                t.reservation?.hallAppointmentDataId ==
                    pass.hallAppointmentDataId &&
                t.departure.appointment == card.departure.appointment &&
                t.departure.resource == card.departure.resource &&
                t.departure.period == card.departure.period &&
                t.departure.route == card.departure.route)
            .firstOrNull;
        if (existing != null) {
          next[i] = existing;
          continue;
        }
      }
      unawaited(_loadCode(card, attempt));
    }
    _tickets = next;
  }

  // A refresh, another login or a removed sold-out ticket can all change
  // what is at an index. Attach each response to the original object only.
  Future<void> _loadCode(RideTicket pending, int attempt) async {
    final ready = await _data.loadCode(pending);
    if (!mounted || attempt != _attempt) return;
    final index = _tickets.indexOf(pending);
    if (index < 0) return;
    _tickets[index] = ready;
    _checkWindow();
  }

  Future<void> _autoBook(Future<Departure?> preference, int attempt) async {
    final preferred = await preference;
    if (!mounted ||
        attempt != _attempt ||
        preferred == null ||
        _background ||
        _interacted ||
        _expired(_data.now)) {
      return;
    }
    final index = _tickets.indexWhere((ticket) =>
        ticket.departure.resource == preferred.resource &&
        ticket.departure.appointment == preferred.appointment &&
        ticket.departure.period == preferred.period);
    if (index < 0 ||
        _tickets[index].status != TicketStatus.available ||
        !_data.allowsAutomaticReservation(_tickets[index].departure)) {
      return;
    }
    // A live preference can differ from the cached order. Never move the
    // list underneath a person who has started interacting with it.
    if (index != 0) {
      setState(() => _tickets.insert(0, _tickets.removeAt(index)));
    }
    await _changeReservation(0, cancel: false);
  }

  Future<void> _retryWithLogin() async {
    final now = DateTime.now();
    if (_lastRetry != null &&
        now.difference(_lastRetry!) < const Duration(seconds: 3)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请稍后再试'), duration: Duration(seconds: 2)),
      );
      return;
    }
    _lastRetry = now;
    await _load(relogin: true, allowAuto: _autoOnRetry);
  }

  Future<void> _check(int index) async {
    _interacted = true;
    if (_loading ||
        index >= _tickets.length ||
        _activeWrite == index ||
        _checking.contains(_tickets[index])) {
      return;
    }
    final old = _tickets[index];
    if (old.status == TicketStatus.booked || old.needsCode) return;
    final attempt = _attempt;
    setState(() => _checking.add(old));
    RideTicket ticket;
    try {
      ticket = (await _data.tickets([old.departure])).single;
    } catch (_) {
      ticket = RideTicket.unavailable(old.departure, '暂时无法同步预约状态');
    }
    if (mounted && attempt == _attempt) {
      _checking.remove(old);
      final position = _tickets.indexOf(old);
      if (position < 0) return;
      _tickets[position] = ticket;
      _checkWindow();
    }
  }

  Future<void> _changeReservation(int index, {required bool cancel}) async {
    _interacted = true;
    if (_loading ||
        _activeWrite != null ||
        index >= _tickets.length ||
        _checking.contains(_tickets[index])) {
      return;
    }
    final original = _tickets[index];
    if (cancel
        ? original.reservation == null
        : original.status != TicketStatus.available) {
      return;
    }
    if (cancel) {
      final trip = original.departure;
      final approved = await confirmCancellation(context,
          date: trip.date,
          time: trip.time,
          route: trip.route.replaceAll('校区', '').replaceAll('→', ' → '));
      if (!approved ||
          !mounted ||
          _activeWrite != null ||
          index >= _tickets.length ||
          !identical(_tickets[index], original)) {
        return;
      }
    }
    if (_expired(_data.now) || _background) {
      _checkWindow();
      return;
    }
    setState(() => _activeWrite = index);
    RideTicket? updated;
    try {
      updated = cancel
          ? await _data.cancel(original)
          : await _data.reserve(original.departure);
    } catch (_) {
      // A dropped response can occur after the server committed the change.
      // Retry by checking status, never by repeating the write.
      updated = RideTicket.unavailable(
          original.departure, cancel ? '未能确认取消结果，请同步班次' : '未能确认预约结果，请同步班次');
    }
    if (!mounted) return;
    setState(() {
      if (updated == null) {
        _tickets.removeAt(index);
      } else {
        _tickets[index] = updated;
      }
      _activeWrite = null;
    });
    if (updated != null && updated.needsCode) {
      unawaited(_loadCode(updated, _attempt));
    }
    _checkWindow();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final manual = _brightnessMode == BrightnessControlMode.manual;
    final brightnessOn =
        manual && context.watch<BrightnessProvider>().isFlashlightOn;
    final board = RideBoard(
      clock: _clock,
      cards: [
        for (final ticket in _tickets)
          {...ticket.cardState, if (_loading) 'canCancel': false},
      ],
      loading: _renewPending || (_loading && _tickets.isEmpty),
      failed: _failed,
      loadingLabel: _relogging
          ? '正在刷新登录状态'
          : _activeWrite != null
              ? '正在预约班车'
              : _slow
                  ? '同步时间较长，请检查网络'
                  : '正在同步班车',
      onRetryLogin: (_slow || _failed) && !_relogging && _activeWrite == null
          ? _retryWithLogin
          : null,
      onRefresh: _activeWrite == null && !_loading
          ? () => _load(allowAuto: !_failed || _autoOnRetry)
          : null,
      onOpenSchedule: widget.onOpenSchedule,
      onSelect: (index) {
        _interacted = true;
        if (index >= _tickets.length) return;
        final ticket = _tickets[index];
        if (ticket.status == TicketStatus.unavailable ||
            (ticket.status == TicketStatus.available &&
                !ticket.departure.starts.isAfter(_data.now))) {
          _check(index);
        }
      },
      onRetryTicket: _loading ? null : _check,
      busyIndex: _activeWrite,
      checking: {for (final item in _checking) _tickets.indexOf(item)},
      onMakeReservation: (index) => _changeReservation(index, cancel: false),
      onCancelReservation: (index) => _changeReservation(index, cancel: true),
      onToggleBrightness: manual ? () => _brightness.toggleFlashlight() : null,
      brightnessOn: brightnessOn,
    );
    // A delayed automatic preference must not move a trip under a finger
    // while someone is already swiping, pressing a button or opening a pass.
    return Listener(onPointerDown: (_) => _interacted = true, child: board);
  }
}
