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
  final Set<int> _checking = {};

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
      final trips = await _data.upcoming();
      if (!current() || _expired(_data.now)) return;
      final tickets = await _data.tickets(trips, includeUnlisted: true);
      if (!current()) return;
      _tickets = List.of(tickets);
      if (auto &&
          !_background &&
          !_expired(_data.now) &&
          tickets.isNotEmpty &&
          tickets.first.status == TicketStatus.available &&
          _data.allowsAutomaticReservation(tickets.first.departure)) {
        await _changeReservation(0, cancel: false);
      }
    } catch (_) {
      if (current()) _failed = true;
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
    if (_loading ||
        index >= _tickets.length ||
        _activeWrite == index ||
        _checking.contains(index)) {
      return;
    }
    final old = _tickets[index];
    if (old.status == TicketStatus.booked) return;
    final attempt = _attempt;
    setState(() => _checking.add(index));
    RideTicket ticket;
    try {
      ticket = (await _data.tickets([old.departure])).single;
    } catch (_) {
      ticket = RideTicket.unavailable(old.departure, '暂时无法同步预约状态');
    }
    if (mounted && attempt == _attempt) {
      _checking.remove(index);
      _tickets[index] = ticket;
      _checkWindow();
    }
  }

  Future<void> _changeReservation(int index, {required bool cancel}) async {
    if (_activeWrite != null ||
        _checking.contains(index) ||
        index >= _tickets.length) {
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
        // Pending reads still refer to positions in the old list.
        _attempt++;
        _checking.clear();
        _tickets.removeAt(index);
      } else {
        _tickets[index] = updated;
      }
      _activeWrite = null;
    });
    _checkWindow();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final manual = _brightnessMode == BrightnessControlMode.manual;
    final brightnessOn =
        manual && context.watch<BrightnessProvider>().isFlashlightOn;
    return RideBoard(
      clock: _clock,
      cards: [for (final ticket in _tickets) ticket.cardState],
      loading: _loading,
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
      onSelect: _check,
      onRetryTicket: _check,
      busyIndex: _activeWrite,
      checking: _checking,
      onMakeReservation: (index) => _changeReservation(index, cancel: false),
      onCancelReservation: (index) => _changeReservation(index, cancel: true),
      onToggleBrightness: manual ? () => _brightness.toggleFlashlight() : null,
      brightnessOn: brightnessOn,
    );
  }
}
