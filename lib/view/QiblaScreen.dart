import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:myadhan/services/app_logger.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/svg.dart';
import 'package:myadhan/controller/QiblahController.dart';
import 'package:myadhan/theme/app_colors.dart';
import 'package:myadhan/view/AppBackground.dart';
import 'package:myadhan/view/AppOrnaments.dart';
import 'package:myadhan/view/CompassCalibrationHint.dart';
import 'package:myadhan/view/AppToast.dart';
import 'package:myadhan/view/CompassDialPainter.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_compass_v2/flutter_compass_v2.dart';
import 'package:flutter_qiblah/flutter_qiblah.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Kaaba coordinates, used only to show the user a "distance to Mecca" info
// card — the actual Qibla bearing itself comes from flutter_qiblah, not from
// this.
const double _kaabaLat = 21.4225;
const double _kaabaLon = 39.8262;

/// Which way, and how far, the user has to turn to face the Kaaba.
///
/// [qiblah] is flutter_qiblah's angle from where the phone points round to the
/// Kaaba, measured **anticlockwise**: the plugin computes it as
/// `heading + (360 − bearing)`, and both its own example and this screen draw
/// the Kaaba marker rotated by `−qiblah`. The clockwise turn is therefore
/// `360 − qiblah`, and under 180° that is a turn to the right.
///
/// This used to read `qiblah` itself as the clockwise angle, so the
/// instruction was mirrored: in Algiers, facing 38°, the marker sat 67° to the
/// right while the text said «أدر يسارًا 67°».
@visibleForTesting
({bool turnRight, int degrees}) qiblaTurn(double qiblah) {
  // Dart's `%` is never negative for a positive divisor.
  final clockwise = (360 - qiblah) % 360;
  final turnRight = clockwise <= 180;
  return (
    turnRight: turnRight,
    degrees: (turnRight ? clockwise : 360 - clockwise).round(),
  );
}

class QiblaScreen extends StatefulWidget {
  final bool isActive;

  const QiblaScreen({super.key, this.isActive = true});

  @override
  State<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends State<QiblaScreen> {
  final QiblahController _controller = QiblahController();
  StreamSubscription? _compassSubscription;
  QiblahDirection? _qiblahDirection;

  bool _hasPermission = false;
  bool _loading = true;
  bool _isCompassSupported = true;

  /// The sensor is nominally there, but nothing usable is coming out of it.
  ///
  /// Distinct from [_isCompassSupported] on purpose. That one answers "does
  /// this hardware have a magnetometer at all", which is a question the
  /// platform can be asked. This one covers every way that answer can be yes
  /// and the compass still not work: the plugin's support probe returning
  /// `null` rather than a bool, the stream erroring, or — the common one on
  /// cheap hardware — a magnetometer the OS reports but which never actually
  /// emits a reading. Without this the screen sat on a bare spinner forever,
  /// with nothing on screen to explain it and no way to retry.
  bool _sensorUnavailable = false;

  /// Ceiling on any single platform-channel call made while the screen is
  /// showing a spinner. Generous enough never to trip on a slow device, short
  /// enough that a wedged channel surfaces as a retryable error state rather
  /// than an indefinite load.
  static const _platformCallTimeout = Duration(seconds: 5);

  /// Longer, because this one legitimately waits on a human: the system
  /// permission dialog stays up until it is answered.
  static const _permissionPromptTimeout = Duration(minutes: 2);

  /// How long to wait for the *first* reading before treating the compass as
  /// unavailable. Generous: a cold magnetometer on a slow device can take a
  /// couple of seconds, and a false "no compass" is worse than a slow one.
  static const _firstReadingGrace = Duration(seconds: 6);
  Timer? _firstReadingTimeout;

  double _lastDirection = 0;
  int _lastHapticTime = 0;
  bool _wasPointingToQibla = false;

  double _lastCompassTurns = 0.0;
  double _lastQiblaTurns = 0.0;

  final AudioPlayer _audioPlayer = AudioPlayer();
  final AudioPlayer _bigAudioPlayer = AudioPlayer();

  double _lastTickDirection = 0;
  int _lastCardinalZone = -1;
  bool _isPlayingTick = false;
  bool _isPlayingBigTick = false;

  double? _distanceToMeccaKm;

  /// Bearing to the Kaaba computed from coordinates alone — no sensor.
  /// See [_loadDistanceToMecca]; it's what keeps the no-compass state useful.
  double? _qiblaBearingFromCoordinates;

  /// Compass render throttle — see [_startCompass].
  static const _minRenderIntervalMs = 24; // ~40 fps
  DateTime _lastRenderedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// How much a *smoothed* heading must move before it is worth repainting.
  ///
  /// The old value was 0.4°, which is well below a magnetometer's own noise
  /// floor (±1-3° is normal, worse near metal or a charging cable). So the
  /// deadband let raw noise through as if it were movement: the needle
  /// twitched constantly on a phone lying still on a table, and because every
  /// twitch restarted the dial's 300ms `AnimatedRotation`, the animation never
  /// reached its target — which is what "it keeps rotating" actually was.
  static const _minRenderDeltaDegrees = 0.6;

  /// Smoothing expressed as a **time constant**, not a per-sample factor.
  ///
  /// A fixed alpha makes the feel hostage to the sensor's rate: this plugin
  /// asks Android for a 30ms delay, but that is only a hint, and the real
  /// rate varies by device and by what else is using the sensor. At 33Hz the
  /// old noisy alpha of 0.07 worked out to a ~430ms time constant — about a
  /// second and a third to actually arrive — which is why the needle felt
  /// detached from the phone.
  ///
  /// Deriving alpha from the measured gap instead means the needle settles in
  /// the same wall-clock time no matter how fast the samples arrive.
  static const _tauResponsiveMs = 60.0;

  /// Used while the sensor is measurably jittering: calmer, but nothing like
  /// the previous crawl.
  static const _tauNoisyMs = 150.0;

  /// Sample gaps above this are treated as a fresh start rather than smoothed
  /// across — coming back to the tab shouldn't drag the needle in from
  /// wherever it was left.
  static const _maxSampleGapMs = 500;

  DateTime? _lastSampleAt;

  /// The exponential-decay factor for a gap of [dtMillis].
  ///
  /// `1 - e^(-dt/tau)` is the standard discrete form of a first-order
  /// low-pass filter; it degrades gracefully at any sample rate, where a
  /// constant would not.
  double _alphaFor(int dtMillis) {
    final tau = _sensorJittering ? _tauNoisyMs : _tauResponsiveMs;
    return (1 - exp(-dtMillis / tau)).clamp(0.0, 1.0);
  }

  /// Smoothed heading and Qibla offset, in degrees. Null until the first
  /// sample, which seeds them directly rather than easing up from zero.
  double? _smoothedHeading;
  double? _smoothedQibla;

  /// Reported magnetometer accuracy, in degrees of possible error.
  ///
  /// `flutter_qiblah` reads `CompassEvent` but keeps only the heading — it
  /// throws `accuracy` away — so this comes from a second, parallel
  /// subscription straight to `FlutterCompass.events`.
  ///
  /// The plugin's Android side maps `SensorManager`'s accuracy constants to
  /// degrees: **15** high, **30** medium, **45** low, and **null** when the
  /// sensor reports `SENSOR_STATUS_UNRELIABLE`. That last case is the one that
  /// matters — it means the magnetometer is uncalibrated and its heading is
  /// biased, which no amount of filtering can repair. Smoothing a biased
  /// signal just yields a steady wrong answer.
  ///
  /// The plugin logs "Compass sensor is unreliable, device calibration is
  /// needed" every time it happens, hundreds of times a session, and until now
  /// nothing surfaced it to the person who could actually fix it.
  double? _sensorAccuracy;
  StreamSubscription<CompassEvent>? _accuracySubscription;

  /// The plugin's "low" bucket. Only an explicit number counts — see below.
  static const _accuracyWarnThresholdDegrees = 45.0;

  /// Raw headings from roughly the last second and a half, used to judge the
  /// sensor by its output instead of by what it claims about itself.
  ///
  /// `accuracy` turned out to be unusable as a warning signal.
  /// `FlutterCompassPlugin` initialises `lastAccuracySensorStatus` to 0 —
  /// which *is* `SENSOR_STATUS_UNRELIABLE` — and only ever leaves that value
  /// if Android fires `onAccuracyChanged`. Android fires it when accuracy
  /// *changes*, so a sensor that is already fine when the listener registers
  /// may never fire it at all. The plugin then reports "unreliable" forever
  /// (which is what was spamming the log hundreds of times a session), and a
  /// warning keyed to it can never be cleared by anything the user does.
  ///
  /// So `null` is now read as "didn't say", not "bad", and the actual
  /// judgement is made here.
  final List<double> _recentHeadings = [];
  static const _jitterWindow = 60;

  /// Degrees of oscillation, over the window, that a calibrated sensor
  /// shouldn't produce.
  ///
  /// Measured as *wasted motion*: the total distance the needle travelled
  /// minus the distance it actually got. Turning the phone deliberately moves
  /// a long way and ends up a long way from where it started, so the two
  /// cancel. A jittering sensor travels a long way and ends up back where it
  /// began, which is exactly the difference this catches — and it means the
  /// hint clears by itself once a figure-8 fixes the sensor, rather than
  /// depending on the plugin ever admitting it.
  static const _jitterWarnDegrees = 30.0;

  /// Cleared below this, so a reading hovering on the threshold can't flicker
  /// the hint on and off.
  static const _jitterClearDegrees = 15.0;

  bool _sensorJittering = false;

  /// Total distance the heading travelled over the jitter window, in degrees.
  ///
  /// The companion to *wasted* motion. A phone being swung through a figure-8
  /// covers a lot of ground; a phone lying still with a noisy magnetometer
  /// does not. That difference is what lets the hint tell "the user is
  /// calibrating right now" apart from "the user needs to", which is the
  /// acknowledgement that was missing — the motion previously went entirely
  /// unremarked.
  double _recentPathDegrees = 0;

  /// Path over the window above which the phone is clearly being moved on
  /// purpose rather than merely reading badly.
  static const _deliberateMotionDegrees = 150.0;

  /// How long the success confirmation stays up before it gets out of the way.
  static const _calibratedNoticeDuration = Duration(seconds: 3);
  Timer? _calibratedNoticeTimer;

  CompassCalibrationState _calibrationState = CompassCalibrationState.ok;

  bool get _sensorUnreliable =>
      _sensorJittering ||
      (_sensorAccuracy != null &&
          _sensorAccuracy! >= _accuracyWarnThresholdDegrees);

  /// Advances the calibration state machine.
  ///
  /// Deliberately only ever announces success after having asked for it: the
  /// `calibrated` notice is reachable from `needed`/`inProgress` and nowhere
  /// else, so a healthy compass never flashes a confirmation for something the
  /// user was never told to do.
  void _updateCalibrationState() {
    if (_qiblahDirection == null) return;

    final next = () {
      if (_sensorUnreliable) {
        return _recentPathDegrees >= _deliberateMotionDegrees
            ? CompassCalibrationState.inProgress
            : CompassCalibrationState.needed;
      }
      final wasAsking =
          _calibrationState == CompassCalibrationState.needed ||
          _calibrationState == CompassCalibrationState.inProgress;
      if (wasAsking) return CompassCalibrationState.calibrated;
      // Hold the confirmation until its timer clears it, rather than dropping
      // it on the very next sample.
      return _calibrationState == CompassCalibrationState.calibrated
          ? CompassCalibrationState.calibrated
          : CompassCalibrationState.ok;
    }();

    if (next == _calibrationState) return;

    _calibratedNoticeTimer?.cancel();
    if (next == CompassCalibrationState.calibrated) {
      _calibratedNoticeTimer = Timer(_calibratedNoticeDuration, () {
        if (!mounted) return;
        // Only stand down if it is still healthy — if it degraded again while
        // the notice was up, the state machine has already moved on.
        if (_calibrationState == CompassCalibrationState.calibrated) {
          setState(() => _calibrationState = CompassCalibrationState.ok);
        }
      });
    }

    if (mounted) setState(() => _calibrationState = next);
  }

  /// Folds one raw reading into the jitter estimate.
  void _trackJitter(double rawHeading) {
    _recentHeadings.add(rawHeading);
    if (_recentHeadings.length > _jitterWindow) {
      _recentHeadings.removeAt(0);
    }
    // Too short a window to say anything yet.
    if (_recentHeadings.length < _jitterWindow) return;

    var path = 0.0;
    for (var i = 1; i < _recentHeadings.length; i++) {
      path += _angleDelta(_recentHeadings[i - 1], _recentHeadings[i]).abs();
    }
    final net = _angleDelta(_recentHeadings.first, _recentHeadings.last).abs();
    final wasted = path - net;

    _recentPathDegrees = path;

    final jittering =
        _sensorJittering
            ? wasted > _jitterClearDegrees
            : wasted > _jitterWarnDegrees;

    if (jittering != _sensorJittering && mounted) {
      setState(() => _sensorJittering = jittering);
    }

    _updateCalibrationState();
  }

  /// Shortest signed rotation from [from] to [to], in degrees (−180..180].
  ///
  /// Angles are circular, so plain subtraction is wrong at the 0°/360° seam:
  /// 359° → 1° is +2°, not −358°. Everything that compares or blends two
  /// headings has to go through here.
  static double _angleDelta(double from, double to) {
    var d = (to - from) % 360;
    if (d > 180) d -= 360;
    if (d < -180) d += 360;
    return d;
  }

  /// Folds a new reading into a smoothed one, the long way round the circle
  /// never taken.
  static double _smoothAngle(double? current, double sample, double alpha) {
    if (current == null) return sample;
    return current + alpha * _angleDelta(current, sample);
  }

  double _getShortestTurns(double oldTurns, double newTurns) {
    double difference = newTurns - oldTurns;
    while (difference < -0.5) {
      difference += 1.0;
    }
    while (difference > 0.5) {
      difference -= 1.0;
    }
    return oldTurns + difference;
  }

  double _degToRad(double deg) => deg * pi / 180.0;

  // Haversine distance + great-circle bearing, using the same cached
  // last_latitude/last_longitude every other screen already reads (written by
  // PrayerTimeScreen's location flow) — no new GPS/geocoding call of its own.
  //
  // The bearing matters beyond decoration: it needs no magnetometer at all, so
  // it is what the compass-unavailable state can still show a user whose
  // hardware can't do the live dial.
  Future<void> _loadDistanceToMecca() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('last_latitude');
    final lon = prefs.getDouble('last_longitude');
    if (lat == null || lon == null) return;

    const earthRadiusKm = 6371.0;
    final dLat = _degToRad(_kaabaLat - lat);
    final dLon = _degToRad(_kaabaLon - lon);
    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_degToRad(lat)) *
            cos(_degToRad(_kaabaLat)) *
            sin(dLon / 2) *
            sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));

    // Initial great-circle bearing from the user to the Kaaba, measured
    // clockwise from true north. Not the same as a rhumb line — over this
    // kind of distance the two differ noticeably, and the great circle is
    // what "facing the Kaaba" actually means.
    final phi1 = _degToRad(lat);
    final phi2 = _degToRad(_kaabaLat);
    final deltaLambda = _degToRad(_kaabaLon - lon);
    final y = sin(deltaLambda) * cos(phi2);
    final x = cos(phi1) * sin(phi2) - sin(phi1) * cos(phi2) * cos(deltaLambda);
    // atan2 returns -pi..pi; shift into a 0-360 compass bearing.
    final bearing = (atan2(y, x) * 180.0 / pi + 360.0) % 360.0;

    if (mounted) {
      setState(() {
        _distanceToMeccaKm = earthRadiusKm * c;
        _qiblaBearingFromCoordinates = bearing;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _initAudioPlayer();
    _checkPermission();
    _loadDistanceToMecca();
  }

  @override
  void didUpdateWidget(QiblaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive &&
        !oldWidget.isActive &&
        _hasPermission &&
        _isCompassSupported) {
      _startCompass();
    } else if (!widget.isActive && oldWidget.isActive) {
      _stopCompass();
    }
  }

  void _startCompass() {
    // The magnetometer emits far faster than the screen refreshes — on most
    // devices 50-100 events a second. Every one of them used to call
    // `setState` on this whole screen, so the dial, the Kaaba marker, the
    // distance card and the info bar were all rebuilt dozens of times per
    // frame, for a needle that can only move once per frame anyway. Coalescing
    // to ~60 Hz and skipping sub-degree jitter cuts the rebuild count by an
    // order of magnitude with no visible change in smoothness — and stops the
    // compass tab from being the app's biggest CPU (and therefore battery)
    // consumer while it's open.
    // Nothing below proves a reading will ever arrive, so start the clock now
    // and let the first sample cancel it.
    _armFirstReadingTimeout();

    // Parallel and read-only: this exists purely to learn whether the sensor
    // is calibrated, which the Qiblah stream cannot tell us.
    _accuracySubscription ??= FlutterCompass.events?.listen((event) {
      if (!mounted) return;
      if (event.accuracy != _sensorAccuracy) {
        setState(() => _sensorAccuracy = event.accuracy);
      }
    }, onError: (Object e) => logDebug('Compass accuracy stream error: $e'));

    _compassSubscription ??= _controller.getQiblaStream().listen(
      (data) {
        if (!mounted) return;

        // A reading did arrive: the sensor works, whatever the support probe
        // said. Clear both the deadline and any earlier verdict.
        _firstReadingTimeout?.cancel();
        _firstReadingTimeout = null;
        if (_sensorUnavailable) {
          setState(() => _sensorUnavailable = false);
        }

        final direction = data as QiblahDirection;

        // A single non-finite reading is fatal, not cosmetic: it propagates
        // through the smoothing into `_lastCompassTurns`, and `AnimatedRotation`
        // builds a transform matrix from that — which Flutter asserts on,
        // taking the whole screen down rather than merely skewing the needle.
        // The plugin computes `qiblah` as `heading + (360 - offsetFromNorth)`
        // and derives that offset from coordinates, so a bad fix upstream is
        // enough to produce one. Dropping the sample costs a single frame.
        final rawHeading = direction.direction.toDouble();
        final rawQiblah = direction.qiblah.toDouble();
        if (!rawHeading.isFinite || !rawQiblah.isFinite) {
          logDebug(
            'Discarded non-finite compass sample: '
            'heading=$rawHeading qiblah=$rawQiblah',
          );
          return;
        }

        // Filter first, decide second. The raw sample is never rendered or
        // compared against — only the smoothed value is — so sensor noise
        // cannot reach the dial, the haptics or the audio cues.
        _trackJitter(rawHeading);

        final sampleAt = DateTime.now();
        final gapMs =
            _lastSampleAt == null
                ? _maxSampleGapMs
                : sampleAt.difference(_lastSampleAt!).inMilliseconds;
        _lastSampleAt = sampleAt;

        final previousHeading = _smoothedHeading;
        // A long gap means the needle has no useful history to ease from.
        final alpha = gapMs >= _maxSampleGapMs ? 1.0 : _alphaFor(gapMs);
        _smoothedHeading = _smoothAngle(previousHeading, rawHeading, alpha);
        _smoothedQibla = _smoothAngle(_smoothedQibla, rawQiblah, alpha);

        final now = DateTime.now();
        final sinceLastFrame = now.difference(_lastRenderedAt).inMilliseconds;
        final movedEnough =
            previousHeading == null ||
            _angleDelta(previousHeading, _smoothedHeading!).abs() >=
                _minRenderDeltaDegrees;

        if (sinceLastFrame >= _minRenderIntervalMs && movedEnough) {
          _lastRenderedAt = now;

          // Accumulated here rather than in `build`. Doing it there meant the
          // dial's rotation depended on how many times Flutter happened to
          // rebuild — a parent change or a MediaQuery update was enough to
          // advance it — and mutating state during build is unsound anyway.
          _lastCompassTurns = _getShortestTurns(
            _lastCompassTurns,
            (_smoothedHeading! * -1) / 360.0,
          );
          _lastQiblaTurns = _getShortestTurns(
            _lastQiblaTurns,
            (_smoothedQibla! * -1) / 360.0,
          );

          setState(() => _qiblahDirection = direction);
        }

        _processHaptics();

        // Audio cues are driven off every sample: they trigger on crossings,
        // which a throttled stream could step straight over.
        _processCompassAudio(direction);
      },
      // Without this, a stream error became an unhandled async exception and
      // the screen simply kept spinning.
      onError: (Object e) {
        logDebug('Qibla stream error: $e');
        _markSensorUnavailable();
      },
      onDone: () {
        // The stream closing before ever producing a heading is the same
        // outcome as never emitting.
        if (_qiblahDirection == null) _markSensorUnavailable();
      },
    );
  }

  /// Haptic cues, driven by the smoothed heading.
  ///
  /// This used to live inside `build`, which meant two things: every rebuild
  /// re-evaluated it whether or not the phone had moved, and it ran on raw
  /// readings — so on a stationary device sensor noise alone crossed the 1°
  /// threshold and buzzed up to five times a second, continuously. That
  /// constant vibration is a large part of why the compass felt like it was
  /// always turning, and it is not cheap on battery either.
  void _processHaptics() {
    final heading = _smoothedHeading;
    final qibla = _smoothedQibla;
    if (heading == null || qibla == null) return;

    // A single confirming thump on arrival, with hysteresis: the alignment
    // band is entered at ±5° but only left beyond ±8°, so sitting exactly on
    // the boundary can't rattle in and out of it.
    final offset = _angleDelta(0, qibla).abs();
    if (!_wasPointingToQibla && offset <= 5) {
      HapticFeedback.heavyImpact();
      _wasPointingToQibla = true;
    } else if (_wasPointingToQibla && offset > 8) {
      _wasPointingToQibla = false;
    }

    // Movement ticks: a deliberate 5° step and a 400ms floor, rather than the
    // old 1°/200ms, which noise satisfied on its own.
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_angleDelta(_lastDirection, heading).abs() >= 5 &&
        now - _lastHapticTime > 400) {
      HapticFeedback.lightImpact();
      _lastDirection = heading;
      _lastHapticTime = now;
    }
  }

  void _armFirstReadingTimeout() {
    _firstReadingTimeout?.cancel();
    // Already have a heading from an earlier visit to this tab — nothing to
    // wait for.
    if (_qiblahDirection != null) return;
    _firstReadingTimeout = Timer(_firstReadingGrace, () {
      if (_qiblahDirection == null) _markSensorUnavailable();
    });
  }

  void _markSensorUnavailable() {
    _firstReadingTimeout?.cancel();
    _firstReadingTimeout = null;
    if (!mounted || _sensorUnavailable) return;
    setState(() {
      _sensorUnavailable = true;
      _loading = false;
    });
  }

  void _stopCompass() {
    _firstReadingTimeout?.cancel();
    _firstReadingTimeout = null;
    _compassSubscription?.cancel();
    _compassSubscription = null;
    _accuracySubscription?.cancel();
    _accuracySubscription = null;
    _calibratedNoticeTimer?.cancel();
    _calibratedNoticeTimer = null;
  }

  Future<void> _initAudioPlayer() async {
    await _audioPlayer.setSource(
      AssetSource('audio/effects/compass_ticks.mp3'),
    );
    await _bigAudioPlayer.setSource(
      AssetSource('audio/effects/big_compass_ticks.mp3'),
    );
  }

  void _processCompassAudio(QiblahDirection qiblahDirection) async {
    final double currentDir = qiblahDirection.direction.toDouble();

    // Calculate current 90-degree quadrant (0..3)
    // We divide by 90 to get quadrant 0(0-89), 1(90-179), 2(180-269), 3(270-359).
    // When moving across a multiple of 90, this integer value will change.
    final int currentCardinalZone = (currentDir.floor() % 360) ~/ 90;

    // Initialize on first valid read
    if (_lastCardinalZone == -1) {
      _lastCardinalZone = currentCardinalZone;
      _lastTickDirection = currentDir;
      return;
    }

    // Check if we crossed a cardinal boundary
    if (currentCardinalZone != _lastCardinalZone) {
      _lastCardinalZone = currentCardinalZone;
      _lastTickDirection =
          currentDir; // Reset small tick origin so it doesn't immediately fire
      if (!_isPlayingBigTick) {
        _isPlayingBigTick = true;
        await _bigAudioPlayer.resume();
        _isPlayingBigTick = false;
      }
    }
    // Otherwise, check for regular 3-degree ticks
    else if ((currentDir - _lastTickDirection).abs() >= 30) {
      _lastTickDirection = currentDir;
      if (!_isPlayingTick) {
        _isPlayingTick = true;
        await _audioPlayer.resume();
        _isPlayingTick = false;
      }
    }
  }

  @override
  void dispose() {
    // _stopCompass cancels the first-reading timer too, so a pending deadline
    // can't fire setState after the screen is gone.
    _stopCompass();
    _audioPlayer.dispose();
    _bigAudioPlayer.dispose();
    super.dispose();
  }

  Future<void> _checkPermission() async {
    // Re-entrant: the retry buttons call straight back into this, so clear
    // the previous verdict rather than leaving a stale "unavailable" behind.
    if (mounted) {
      setState(() {
        _sensorUnavailable = false;
        _loading = true;
      });
    }

    // 1. Check if compass is supported (Android specific check, returns true on iOS)
    //
    // Wrapped: this is a platform call and it can throw. It used to be
    // unguarded, so a PlatformException escaped `_checkPermission` entirely,
    // `_loading` was never set false, and the screen stayed on "جاري
    // التحميل..." forever with no way out.
    bool? isSupported;
    try {
      // Timed out, not just guarded. A `try` only covers a call that *fails*;
      // this one can also simply never come back — it is a platform channel,
      // and if the plugin's handler isn't ready or the sensor subsystem is
      // wedged, the await hangs forever and `_loading` is never cleared. That
      // is the "reset keeps loading" case: no error to catch, just silence.
      isSupported = await FlutterQiblah.androidDeviceSensorSupport().timeout(
        _platformCallTimeout,
      );
    } catch (e) {
      logDebug('Compass support probe failed or timed out: $e');
      _markSensorUnavailable();
      return;
    }

    if (isSupported == false) {
      if (mounted) {
        setState(() {
          _isCompassSupported = false;
          _loading = false;
        });
      }
      return;
    }
    // `null` is neither yes nor no — it means the probe couldn't answer. We
    // carry on and let the first-reading deadline in _startCompass decide,
    // rather than either blocking a working compass or promising one that
    // isn't there.

    // 2. Check if we already have permission.
    //
    // Also guarded and timed out. This was the one remaining bare `await` on
    // the path: a throw from it escaped `_checkPermission` entirely, so the
    // `setState` that clears `_loading` below never ran and the screen sat on
    // "جاري التحميل..." with no way out — exactly the bug the comment above
    // says was already fixed once for the support probe.
    bool granted;
    try {
      granted = await _controller.hasPermission().timeout(_platformCallTimeout);
    } catch (e) {
      logDebug('Permission check failed or timed out: $e');
      granted = false;
    }

    if (!granted) {
      try {
        // Shows the system prompt. Wrapped because requesting twice throws.
        await _controller.init().timeout(_permissionPromptTimeout);
        granted = await _controller.hasPermission().timeout(
          _platformCallTimeout,
        );
      } catch (e) {
        // "Already requesting" and friends — safe to ignore, we just keep
        // whatever verdict we have.
        logDebug('Compass permission request failed: $e');
      }
    }

    // 6. Update the UI
    if (mounted) {
      setState(() {
        _hasPermission = granted;
        // Only what the probe actually said. This used to be a flat `= true`,
        // which overwrote a genuine "no sensor" verdict from step 1 on the
        // way past — so a device with no magnetometer could still end up on
        // the compass screen instead of the explanatory one.
        _isCompassSupported = isSupported != false;
        _loading = false;
      });

      // Start compass only if we have permission, it's supported, and screen is active
      if (_hasPermission && widget.isActive) {
        _startCompass();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Every state shares the same canvas, so entering the screen doesn't
    // flash flat navy before the gradient and pattern appear. The font
    // family is lowercase 'cairo' throughout — the capitalised spelling
    // these states used doesn't match the family declared in pubspec.yaml,
    // so they were silently falling back to the system font.
    if (_loading) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        body: const AppBackground(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(color: AppColors.body),
                SizedBox(height: 24),
                Text(
                  'جاري التحميل...',
                  style: TextStyle(
                    color: AppColors.body,
                    fontFamily: 'cairo',
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // The hardware genuinely has no magnetometer. Nothing to retry, so this
    // state deliberately offers no retry button — it points at the one thing
    // that still works instead.
    if (!_isCompassSupported) {
      return _buildUnavailableState(
        message: 'جهازك لا يحتوي على مستشعر البوصلة',
        detail: 'لا يزال بإمكانك معرفة اتجاه القبلة بالدرجات أدناه',
        showRetry: false,
      );
    }

    // The sensor is reportedly there but produced nothing — a failed probe, a
    // stream error, or six seconds of silence. Retryable, because all three of
    // those can be transient.
    if (_sensorUnavailable && _qiblahDirection == null) {
      return _buildUnavailableState(
        message: 'تعذّر تشغيل البوصلة',
        detail:
            'قد لا يدعم جهازك البوصلة، أو يحتاج المستشعر إلى معايرة. '
            'حرّك هاتفك على شكل رقم ٨ ثم أعد المحاولة.',
        showRetry: true,
      );
    }

    if (!_hasPermission) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        body: AppBackground(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.location_off,
                  color: AppColors.label,
                  size: 56,
                ),
                const SizedBox(height: 16),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 32),
                  child: Text(
                    "يجب السماح بإذن الموقع لاستخدام البوصلة",
                    style: TextStyle(
                      color: AppColors.body,
                      fontSize: 16,
                      fontFamily: 'cairo',
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 24),
                // Same button treatment as the recalibrate control, so the
                // app has one button family rather than one per screen state.
                _FilledAction(
                  icon: Icons.refresh,
                  label: 'إعادة المحاولة',
                  onTap: _checkPermission,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light, // White icons on Android
        statusBarBrightness: Brightness.dark, // White icons on iOS
      ),
      child: Scaffold(
        backgroundColor: AppColors.surface,
        // Shared navy glow + pattern, replacing this screen's own
        // flat-fill + full-bleed Vector.svg stack.
        body: AppBackground(
          child: SafeArea(
            child: Builder(
              builder: (context) {
                if (_qiblahDirection == null) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.body),
                  );
                }

                // Read-only from here down. The rotation, the haptics and the
                // alignment state are all decided in the stream handler, off
                // the smoothed heading — `build` must not advance them, or the
                // dial moves whenever Flutter happens to rebuild.
                final double normalizedQiblah =
                    (_smoothedQibla ?? _qiblahDirection!.qiblah.toDouble()) %
                    360;
                final bool isPointingToQibla = _wasPointingToQibla;

                // Three groups, not seven stacked sections: the header, the
                // task cluster (instruction → marker → dial, which move as
                // one object), and the quiet footer. The instruction lives
                // inside the cluster rather than above it, so the leftover
                // space falls either side of the whole group instead of
                // pooling underneath the dial.
                return Column(
                  children: [
                    _buildHeader(),
                    // The dial is width-bound, so on a tall phone it can
                    // never grow enough to fill the column — there will
                    // always be slack. Expanded owns that slack (which also
                    // keeps the cluster's FittedBox able to scale down on
                    // short screens), and the cluster sits a little above
                    // the midpoint of it: roughly 40% of the slack above,
                    // 60% below. Dead-centre reads as floating and
                    // top-pinned strands the footer.
                    // Above the dial, not below it: it is a caveat on what the
                    // needle is about to tell you, so it has to be read first.
                    // Still outside the task cluster — see
                    // [_buildCalibrationHint].
                    CompassCalibrationHint(state: _calibrationState),
                    Expanded(
                      child: _buildTaskCluster(
                        _qiblahDirection!,
                        isPointingToQibla,
                        normalizedQiblah,
                      ),
                    ),
                    _buildFooter(qiblaBearing: _qiblahDirection!.offset),
                    const SizedBox(height: 28),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// Shared "the compass can't run" screen.
  ///
  /// One widget for both causes (no magnetometer at all, and a magnetometer
  /// that won't talk) because from the user's side they're the same problem —
  /// only [showRetry] differs, since retrying missing hardware is pointless.
  ///
  /// Deliberately not a dead end: the Qibla *bearing* is pure spherical
  /// trigonometry from the user's coordinates, so it's still computable with
  /// no sensor whatsoever. A user with a broken compass can point their phone
  /// using any other compass, or just read the degrees.
  Widget _buildUnavailableState({
    required String message,
    required String detail,
    required bool showRetry,
  }) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: AppBackground(
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.explore_off_outlined,
                    color: AppColors.label,
                    size: 56,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    message,
                    style: const TextStyle(
                      color: AppColors.body,
                      fontSize: 17,
                      fontFamily: 'cairo',
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    detail,
                    style: const TextStyle(
                      color: AppColors.secondary,
                      fontSize: 14,
                      fontFamily: 'cairo',
                      height: 1.7,
                    ),
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                  ),
                  if (_qiblaBearingFromCoordinates != null) ...[
                    const SizedBox(height: 28),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 16,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.barFill,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'اتجاه القبلة من موقعك',
                            style: TextStyle(
                              fontFamily: 'cairo',
                              fontSize: 13,
                              color: AppColors.secondary,
                            ),
                            textDirection: TextDirection.rtl,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${_qiblaBearingFromCoordinates!.round()}°',
                            style: const TextStyle(
                              fontFamily: 'cairo',
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                              color: AppColors.body,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'من الشمال، باتجاه عقارب الساعة',
                            style: TextStyle(
                              fontFamily: 'cairo',
                              fontSize: 12,
                              color: AppColors.faint,
                            ),
                            textDirection: TextDirection.rtl,
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (showRetry) ...[
                    const SizedBox(height: 28),
                    _FilledAction(
                      icon: Icons.refresh,
                      label: 'إعادة المحاولة',
                      onTap: _checkPermission,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The screen's title, ruled on both sides like every other screen's, with
  /// the help affordance at the edge.
  ///
  /// The title is centred on the *page*, not on the space left over beside
  /// the button: a spacer the width of the button's own 48px target balances
  /// the row, so the rules either side of the title come out the same length.
  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Row(
        children: [
          // A plain icon target, not another bordered surface — a utility
          // affordance shouldn't carry the same weight as a real button.
          IconButton(
            onPressed: _showHelpDialog,
            icon: const Icon(Icons.help_outline, size: 20),
            color: AppColors.label,
            splashRadius: 22,
            tooltip: 'كيف تعمل البوصلة؟',
          ),
          const Expanded(
            // Stretched with tatweel rather than letter spacing, which breaks
            // the Arabic joins; read out as the plain words.
            child: HairlineHeading.title(
              'اتجـــاه القبـــلة',
              semanticsLabel: 'اتجاه القبلة',
            ),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }

  void _showHelpDialog() {
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            backgroundColor: AppColors.sheetBottom,
            surfaceTintColor: Colors.transparent,
            shape: appDialogShape,
            title: const AppDialogTitle('كيف تعمل البوصلة؟'),
            content: const Text(
              'وجّه هاتفك للأمام، وستدور البوصلة تلقائيًا. عندما يشير السهم '
              'الأحمر إلى أيقونة الكعبة وتتحول للون الأخضر، فأنت متجه نحو '
              'القبلة. إذا بدت البوصلة غير دقيقة، حرّك هاتفك على شكل رقم ٨ '
              'بعيدًا عن أي معادن.',
              style: TextStyle(
                fontFamily: 'cairo',
                color: AppColors.secondary,
                height: 1.6,
              ),
              textAlign: TextAlign.right,
              textDirection: TextDirection.rtl,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text(
                  'حسنًا',
                  style: TextStyle(
                    fontFamily: 'cairo',
                    fontWeight: FontWeight.bold,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ],
          ),
    );
  }

  /// The one thing the user is here to read. Deliberately unadorned — no
  /// pill, no border, no glow — because the surrounding surfaces were what
  /// made it read as another badge instead of an instruction. Size and
  /// colour alone carry it, so state is legible without decoration: white
  /// while the user still has to move, the success token once they're
  /// aligned.
  /// Says the compass can't be trusted, and what to do about it.
  ///
  /// Android reports magnetometer accuracy and the plugin forwards it, but
  /// nothing was listening — so a phone whose sensor was flatly reporting
  /// `SENSOR_STATUS_UNRELIABLE` showed a confident needle pointing somewhere
  /// wrong. This is the one honest thing the screen can do about that: a
  /// biased sensor is calibrated by physically moving the device, and only the
  /// person holding it can do that.
  ///
  /// Collapses to nothing once the sensor settles, so a healthy device never
  /// sees it.
  ///
  /// Deliberately a sibling of the compass cluster rather than a child of it.
  /// Inside, it sat in the `Column` under `_buildTaskCluster`'s
  /// `FittedBox(fit: scaleDown)`, and both halves of that were wrong: a
  /// `FittedBox` gives its child unbounded constraints, so the collapsed
  /// `width: double.infinity` stayed infinite and the scale computed from it
  /// put a non-finite value in the transform matrix — which is what took the
  /// whole screen down rather than merely misplacing the hint. `AnimatedSize`
  /// resizing inside a `FittedBox` also re-entered layout during layout.
  ///
  /// It has no business being scaled with the dial in any case: the dial
  /// shrinks on small screens so its geometry stays intact, while this is
  /// just a line of text.
  Widget _buildInstruction(bool isPointingToQibla, double normalizedQiblah) {
    // Shortest turn, in the same direction the marker and the arc show it.
    final (:turnRight, :degrees) = qiblaTurn(normalizedQiblah);

    return SizedBox(
      // Fixed height: the instruction swaps text between states, and a
      // self-sizing box would shunt the compass up and down as it does.
      // Trimmed from 44 — that box reserved more room than the 24px text
      // actually needed, which read as dead air between the instruction
      // and the marker below it.
      height: 32,
      child: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: Text(
            isPointingToQibla
                ? 'أنت متجه نحو القبلة'
                : turnRight
                ? 'أدر يمينًا $degrees°'
                : 'أدر يسارًا $degrees°',
            key: ValueKey(isPointingToQibla),
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: 'cairo',
              fontWeight: FontWeight.bold,
              fontSize: 24,
              height: 1.2,
              color: isPointingToQibla ? AppColors.success : AppColors.heading,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTaskCluster(
    QiblahDirection qiblahDirection,
    bool isPointingToQibla,
    double normalizedQiblah,
  ) {
    // Same shortest-turn value already driving the marker's own rotation,
    // read directly for the highlighted arc so the two can never drift out
    // of sync with each other.
    double sweepDegrees = (_lastQiblaTurns * 360) % 360;
    if (sweepDegrees > 180) sweepDegrees -= 360;
    if (sweepDegrees < -180) sweepDegrees += 360;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: FittedBox(
        // Scales the marker down together with the dial on narrow or short
        // screens. Anything that shrinks one and not the other would break
        // the marker's orbit radius, which depends on the canvases matching.
        fit: BoxFit.scaleDown,
        // Biased above centre rather than dead-centre: the optical centre of
        // a page sits a little high, and this keeps the gap under the dial
        // from collapsing into the footer.
        alignment: const Alignment(0, -0.28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildInstruction(isPointingToQibla, normalizedQiblah),
            // Deliberate, not zero — touching (my previous pass) read as
            // clutter, and the original ~60px gap read as unrelated
            // widgets. This is the middle: close enough to group, distinct
            // enough not to overlap.
            const SizedBox(height: 18),
            SvgPicture.asset("assets/arrow.svg"),
            const SizedBox(height: 10),
            SizedBox(
              width: 360,
              // 366, not 360: ka3baInCompass.svg's canvas is 365 tall, and
              // constraining it below its intrinsic height would rescale it
              // out of alignment with the dial it orbits.
              height: 366,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Painted at the same fixed size assets/test.svg used to
                  // be, so the marker's orbit radius still matches the ring.
                  AnimatedRotation(
                    turns: _lastCompassTurns,
                    // Short, and linear. The smoothing filter in the stream
                    // handler already does the easing; a 300ms easeOut on top
                    // of it meant the needle was smoothed twice and lagged the
                    // phone by well over half a second. This now only
                    // interpolates between render ticks.
                    duration: const Duration(milliseconds: 80),
                    curve: Curves.linear,
                    // The dial's own pixels never change — only the matrix
                    // spinning them does. Without the boundary, every frame
                    // of that rotation re-runs `CompassRingPainter.paint`,
                    // which lays out twelve `TextPainter`s and strokes 36
                    // ticks plus a 72-segment dashed ring from scratch. With
                    // it, the ring is rasterized once and the rotation is a
                    // transform on the cached layer.
                    child: const RepaintBoundary(
                      child: CustomPaint(
                        size: Size(360, 360),
                        painter: CompassRingPainter(
                          fillColor: AppColors.dialFace,
                          ringColor: AppColors.archBottom,
                          tickColor: AppColors.onLightSecondary,
                          labelColor: AppColors.onLightSecondary,
                          cardinalColor: AppColors.onLight,
                        ),
                      ),
                    ),
                  ),
                  RepaintBoundary(
                    child: CustomPaint(
                      size: const Size(360, 360),
                      painter: QiblaArcPainter(
                        sweepDegrees: sweepDegrees,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _lastQiblaTurns,
                    duration: const Duration(milliseconds: 80),
                    curve: Curves.linear,
                    // Same reasoning as the dial: an SVG replayed per frame
                    // of its own rotation, versus rasterized once.
                    child: RepaintBoundary(
                      child: SvgPicture.asset("assets/ka3baInCompass.svg"),
                    ),
                  ),
                  // One number only. The dial reports where the user is
                  // facing; the instruction above says what to do about it.
                  // Stacking the Qibla bearing and a Kaaba chip in here too
                  // just gave the eye three numbers to rank.
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "${qiblahDirection.direction.toStringAsFixed(0)}°",
                        style: TextStyle(
                          fontSize: 34,
                          fontFamily: 'cairo',
                          fontWeight: FontWeight.bold,
                          // Identity's success/aligned token
                          // (DESIGN_IDENTITY.md §1) — not Colors.green, which
                          // has no home in this palette. This text sits on the
                          // light dial, so its resting colour is the on-light
                          // token, not the dark surface colour.
                          color:
                              isPointingToQibla
                                  ? AppColors.success
                                  : AppColors.onLight,
                        ),
                      ),
                      const Text(
                        'اتجاهك الحالي',
                        style: TextStyle(
                          fontSize: 13,
                          fontFamily: 'cairo',
                          color: AppColors.onLightSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The recalibrate action and the reference values, unified into one bar
  /// instead of two elements floating independently. A single fill + a
  /// divider does the grouping, rather than giving each its own surface —
  /// still just one filled component on the whole screen, now assembled as
  /// one piece instead of two. The fabricated "compass accuracy" card stays
  /// gone: nothing in flutter_qiblah's `QiblahDirection` reports sensor
  /// accuracy to back it up.
  ///
  /// [qiblaBearing] is the Qibla's bearing from true north, which is what
  /// «القبلة 105°» means. It used to be the plugin's relative `qiblah` angle —
  /// a number that changed as the phone turned, and that in Algiers read 293°
  /// against the no-compass screen's correct 105°.
  Widget _buildFooter({required double qiblaBearing}) {
    final bearing = (qiblaBearing % 360).round() % 360;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Material(
        color: AppColors.barFill,
        // 24 and outlined, matching the nav bar directly beneath it — the two
        // sit a thumb's width apart and used to have different corners.
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _recalibrate,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            // Two zones, evenly split: the button centres within its own
            // half, the info column stays end-aligned within its half. A
            // full-bar-relative centre (a version I tried in between) put
            // the button off to one side, since the info group is narrower
            // than the button's own zone — this way each element centres in
            // the space that's actually its own.
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.refresh,
                        size: 18,
                        color: AppColors.body,
                      ),
                      const SizedBox(width: 9),
                      // Flexible + scaleDown: at the 1.3x text-scale ceiling
                      // on a 320dp phone this label is wider than its half of
                      // the bar, and it overflowed the row by 44px.
                      const Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'إعادة ضبط القبلة',
                            maxLines: 1,
                            style: TextStyle(
                              fontFamily: 'cairo',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.body,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Hairline(axis: Axis.vertical, length: 30),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'القبلة $bearing°',
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(
                          fontFamily: 'cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                      // Dropped entirely rather than shown as a placeholder
                      // dash — an empty slot advertises missing data the
                      // user never asked for.
                      if (_distanceToMeccaKm != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${_formatKm(_distanceToMeccaKm!)} كم إلى مكة',
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(
                            fontFamily: 'cairo',
                            fontSize: 12,
                            color: AppColors.faint,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _formatKm(double km) {
    final digits = km.round().toString();
    // Western digits with a thousands separator, matching how every other
    // number in the app renders regardless of device locale.
    return digits.replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]},',
    );
  }

  /// Re-seeds the compass and tells the user how to actually calibrate it.
  ///
  /// This used to sleep 600ms, announce "تم إعادة ضبط القبلة بنجاح" and then
  /// kick off `_checkPermission` without awaiting it — so it claimed success
  /// *before* doing anything, and for something it had not done. No app can
  /// calibrate a magnetometer: the sensor is calibrated by moving the device
  /// through all three axes, which only the person holding it can do. A user
  /// whose compass was drifting pressed "reset", was told it worked, and saw
  /// no change.
  ///
  /// What it can honestly do is drop the accumulated filter state and restart
  /// the stream, then say the one thing that helps.
  Future<void> _recalibrate() async {
    _stopCompass();

    setState(() {
      _loading = true;
      // Cleared so the filter re-seeds from the next reading instead of
      // easing across from a heading that may be minutes stale.
      _smoothedHeading = null;
      _smoothedQibla = null;
      // Re-judge from scratch rather than carrying a stale verdict.
      _sensorAccuracy = null;
      _sensorJittering = false;
      _recentHeadings.clear();
      _recentPathDegrees = 0;
      _lastSampleAt = null;
      _calibratedNoticeTimer?.cancel();
      _calibrationState = CompassCalibrationState.ok;
      _qiblahDirection = null;
      _lastCompassTurns = 0.0;
      _lastQiblaTurns = 0.0;
      _wasPointingToQibla = false;
    });

    await _checkPermission();

    if (!mounted) return;
    AppToast.success(
      context,
      'أعِد تحريك هاتفك',
      detail: 'حرّك الهاتف على شكل الرقم ٨ عدة مرات لمعايرة البوصلة',
    );
  }
}

/// The screen's one button family. It's the only element here that carries a
/// fill, which is what lets it read as "you can press this" without a border,
/// glow or blur doing the work — and its 12px radius keeps it distinct from
/// the pill shapes the app reserves for status and selection.
class _FilledAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _FilledAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.barFill,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: AppColors.body),
              const SizedBox(width: 9),
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.body,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
