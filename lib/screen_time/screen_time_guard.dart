import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/sleep/sleep_screen.dart';
import '../profile/kid_repository.dart';
import '../router_location.dart';
import '../ui/theme/tokens.dart';
import '../voice/speaker.dart';
import 'screen_time_service.dart';

/// Root back dispatcher that lets the guard take the system back button
/// while the sleep screen is up (so it never pops the hidden kid stack).
class ScreenTimeBackDispatcher extends RootBackButtonDispatcher {
  Future<bool> Function()? intercept;

  @override
  Future<bool> didPopRoute() {
    final handler = intercept;
    return handler != null ? handler() : super.didPopRoute();
  }
}

final ScreenTimeBackDispatcher screenTimeBackDispatcher =
    ScreenTimeBackDispatcher();

/// Speaker handed to the kid screens under the guard: silent while the
/// sleep screen is shown, otherwise the real one.
class _GatedSpeaker implements Speaker {
  _GatedSpeaker(this._real, this._muted);

  final Speaker Function() _real;
  final bool Function() _muted;

  @override
  Future<void> speak(String text) async {
    if (!_muted()) await _real().speak(text);
  }

  @override
  Future<void> stop() async {
    if (!_muted()) await _real().stop();
  }
}

const Duration usageTick = Duration(seconds: 15);

/// Foreground inactivity longer than this stops accruing screen time until the
/// kid interacts or navigates again.
const Duration idleUsageTimeout = Duration(minutes: 2);

/// True while [ScreenTimeGuard] is hiding the kid stack behind [SleepScreen].
final screenTimeBlockedProvider = StateProvider<bool>((_) => false);

/// Parent corner, setup and dev screens are not kid time.
bool isKidRoute(String path) =>
    path != '/setup' &&
    path != '/parent' &&
    !path.startsWith('/parent/') &&
    !path.startsWith('/dev/');

/// Wraps the app navigator. While the app is in the foreground on a kid
/// route it adds usage every [usageTick] (and flushes when paused). The
/// status is checked only when the location changes, so a screen in progress
/// is never cut short; a non-ok status then swaps in the [SleepScreen].
class ScreenTimeGuard extends ConsumerStatefulWidget {
  const ScreenTimeGuard({
    required this.router,
    required this.child,
    super.key,
  });

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<ScreenTimeGuard> createState() => _ScreenTimeGuardState();
}

class _ScreenTimeGuardState extends ConsumerState<ScreenTimeGuard>
    with WidgetsBindingObserver {
  Timer? _timer;
  DateTime? _mark;
  DateTime? _lastActivity;
  AppLifecycleState? _lifecycleState;
  String? _lastPath;
  int? _kidId;
  ScreenTimeStatus _blocked = ScreenTimeStatus.ok;

  /// True from a route change until its async status check answers, unless
  /// the last check for this kid and day said ok (then the new screen shows
  /// at once and the check runs behind it).
  bool _pending = false;

  /// "kid/day" whose last status check answered ok.
  String? _okFor;
  int _checkGen = 0;
  bool _started = false;
  final _sleepNavigator = GlobalKey<NavigatorState>();
  // Captured early: kid screens call stop() from dispose, when this guard's
  // own ref may already be deactivated.
  late final ProviderContainer _container =
      ProviderScope.containerOf(context, listen: false);
  late final Speaker _gatedSpeaker = _GatedSpeaker(
    () => _container.read(speakerProvider),
    () => _blocked != ScreenTimeStatus.ok,
  );

  // Sees pops too, so back navigation re-checks and restarts the timer.
  RouterLocation get _location => RouterLocation.of(widget.router);
  String get _path => _location.path;

  bool get _resumed {
    final binding = WidgetsBinding.instance.lifecycleState;
    final observed = _lifecycleState;
    return (binding == null || binding == AppLifecycleState.resumed) &&
        (observed == null || observed == AppLifecycleState.resumed);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lifecycleState = WidgetsBinding.instance.lifecycleState;
    _lastActivity = ref.read(screenTimeClockProvider)();
    _kidId = ref.read(currentKidIdProvider).valueOrNull;
    _container; // capture now
    _location.addListener(_onLocation);
    _onLocation();
    _syncTimer();
    _started = true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _location.removeListener(_onLocation);
    screenTimeBackDispatcher.intercept = null;
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasResumed = _resumed;
    _lifecycleState = state;
    if (state == AppLifecycleState.resumed) {
      _noteActivity();
      _syncTimer();
      if (isKidRoute(_path) && _path != '/placement') {
        unawaited(_check());
      }
    } else {
      if (wasResumed) _flush();
      _timer?.cancel();
      _timer = null;
      _mark = null;
    }
  }

  void _update(VoidCallback fn) {
    if (_started && mounted) {
      setState(fn);
    } else {
      fn();
    }
  }

  void _noteActivity() {
    final now = ref.read(screenTimeClockProvider)();
    final last = _lastActivity;
    if (last != null && now.difference(last) > idleUsageTimeout) {
      _flush();
      if (_timer != null) _mark = now;
    }
    _lastActivity = now;
  }

  void _onLocation() {
    final path = _path;
    if (path == _lastPath) return;
    _lastPath = path;
    _flush();
    _noteActivity();
    if (!isKidRoute(path) || path == '/placement') {
      // Never interrupt the placement test; parent/setup/dev are not kid time.
      _setBlocked(ScreenTimeStatus.ok);
    } else {
      _check();
    }
    _syncTimer();
  }

  void _onKidChanged(int? kid) {
    if (kid == _kidId) return;
    _flush(); // credits the previous kid
    _kidId = kid;
    _lastPath = null;
    _onLocation();
  }

  /// The timer runs only while resumed on a kid route and not asleep.
  void _syncTimer() {
    final active =
        _resumed && isKidRoute(_path) && _blocked == ScreenTimeStatus.ok;
    if (active && _timer == null) {
      final now = ref.read(screenTimeClockProvider)();
      _mark = now;
      _lastActivity ??= now;
      _timer = Timer.periodic(usageTick, (_) {
        if (_resumed) _flush();
      });
    } else if (!active && _timer != null) {
      _timer!.cancel();
      _timer = null;
      _mark = null;
    }
  }

  /// Saves active foreground time since the last mark (capped at
  /// [idleUsageTimeout] after the last interaction); a clock jump is ignored.
  void _flush() {
    final mark = _mark;
    if (mark == null) return;
    final now = ref.read(screenTimeClockProvider)();
    _mark = now;
    final lastActivity = _lastActivity ?? mark;
    final activeUntil = lastActivity.add(idleUsageTimeout);
    final effectiveEnd = now.isBefore(activeUntil) ? now : activeUntil;
    final elapsed = effectiveEnd.difference(mark);
    if (elapsed <= Duration.zero || elapsed > const Duration(minutes: 5)) {
      return;
    }
    final kid = _kidId;
    if (kid == null) return;
    unawaited(ref.read(screenTimeServiceProvider).addUsage(kid, elapsed));
  }

  String _statusKey(int? kid) =>
      '$kid/${dayKey(ref.read(screenTimeClockProvider)())}';

  Future<void> _check() async {
    final gen = ++_checkGen;
    if (_okFor != _statusKey(_kidId)) _update(() => _pending = true);
    var status = ScreenTimeStatus.ok;
    var failed = false;
    int? kid;
    try {
      kid = await ref.read(currentKidIdProvider.future);
      if (!mounted) return;
      if (kid != null) {
        status = await ref.read(screenTimeServiceProvider).status(kid);
      }
    } catch (e) {
      // Fail open: a broken check must not leave the kid on a blank screen.
      debugPrint('Screen time check failed: $e');
      failed = true;
    }
    if (!mounted || gen != _checkGen) return;
    if (!failed) {
      _okFor = status == ScreenTimeStatus.ok ? _statusKey(kid) : null;
    }
    _setBlocked(status);
  }

  void _setBlocked(ScreenTimeStatus s) {
    _checkGen++;
    if (s != ScreenTimeStatus.ok) _flush(); // credit the time before sleeping
    _update(() {
      _pending = false;
      _blocked = s;
    });
    final blocked = s != ScreenTimeStatus.ok;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(screenTimeBlockedProvider.notifier).state = blocked;
      }
    });
    screenTimeBackDispatcher.intercept =
        s == ScreenTimeStatus.ok ? null : _handleBack;
    _syncTimer();
  }

  /// Back while asleep closes the parent gate or dialog, else does nothing.
  Future<bool> _handleBack() async {
    await _sleepNavigator.currentState?.maybePop();
    return true;
  }

  void _afterGrant() {
    widget.router.go('/');
    _setBlocked(ScreenTimeStatus.ok);
    // Re-check in case the location did not change (already at home).
    _check();
  }

  VoidCallback? get _openParent {
    final exists =
        !widget.router.configuration.findMatch(Uri.parse('/parent')).isError;
    if (!exists) return null;
    return () {
      widget.router.go('/parent');
      _setBlocked(ScreenTimeStatus.ok);
    };
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<int?>>(currentKidIdProvider, (_, next) {
      if (next.hasValue && !next.isLoading) _onKidChanged(next.value);
    });
    final asleep = _blocked != ScreenTimeStatus.ok;
    // The navigator stays mounted underneath (same tree position in every
    // state, so it keeps its state); while asleep it is hidden, frozen and
    // muted. A nested navigator gives the sleep screen its own routes.
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: asleep || _pending,
          child: TickerMode(
            enabled: !asleep,
            child: ProviderScope(
              overrides: [speakerProvider.overrideWithValue(_gatedSpeaker)],
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (_) => _noteActivity(),
                onPointerMove: (_) => _noteActivity(),
                child: widget.child,
              ),
            ),
          ),
        ),
        if (_pending && !asleep) const ColoredBox(color: AppColors.background),
        if (asleep)
          Navigator(
            key: _sleepNavigator,
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => SleepScreen(
                status: _blocked,
                onExtraGranted: _afterGrant,
                onOpenParentCorner: _openParent,
              ),
            ),
          ),
      ],
    );
  }
}
