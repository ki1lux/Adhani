// `unawaited` — the real one. A local no-op stub used to shadow it here,
// which read as fire-and-forget but silently discarded the future without
// attaching an error handler, so the language's own unawaited-future lint
// could never see the call either.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/svg.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myadhan/model/PrayerTimeModel.dart';
import 'package:myadhan/prayer_alarm_scheduler.dart';
import 'package:myadhan/providers/prayer_times_provider.dart';
import 'package:myadhan/services/app_logger.dart';
import 'package:myadhan/services/local_timezone.dart';
import 'package:myadhan/theme/app_colors.dart';
import 'package:myadhan/model/dhikr.dart';
import 'package:myadhan/view/AdhkarScreen.dart';
import 'package:myadhan/view/AppBackground.dart';
import 'package:myadhan/view/AdhkarWidgets.dart';
import 'package:myadhan/view/LocationDisclosure.dart';
import 'package:myadhan/view/PrayerTimeScreen.dart';
import 'package:myadhan/view/QiblaScreen.dart';
import 'package:myadhan/view/SettingsScreen.dart';
import 'package:myadhan/view/adhan_screen.dart';
import 'package:myadhan/view/splash_screen.dart';
import 'package:permission_handler/permission_handler.dart';

class FadeTransitionBuilder extends PageTransitionsBuilder {
  const FadeTransitionBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeInOut),
      child: child,
    );
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Resolve the device's real timezone before anything schedules a
  // notification against `tz.local` (see LocalTimezone for why this used to be
  // hardcoded to Africa/Algiers, and what that broke).
  LocalTimezone.configure();

  // Only the locales the app formats dates in, rather than every locale the
  // `intl` package ships — the full set is a noticeable chunk of startup.
  await initializeDateFormatting('ar');
  await initializeDateFormatting('en');

  // Portrait-first, but not portrait-locked: large screens and foldables are
  // free to rotate, and every screen's content is scrollable.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Draw behind the system bars — the app's gradient runs edge to edge, and
  // from Android 15 this is the enforced default anyway.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // With 3-button navigation some phones paint an opaque black band behind
  // the buttons; let the navy background run under them instead. Every
  // screen is dark at the bottom, so the buttons are drawn light.
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarContrastEnforced: false,
    ),
  );

  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  /// A context that sits *below* the app's Navigator.
  ///
  /// `showDialog` walks **up** from the context it is given looking for a
  /// Navigator — and this State builds `MaterialApp`, so its own `context` is
  /// an ancestor of that Navigator, never a descendant. Passing it to the
  /// location disclosure below threw, and because the throw happened before
  /// the `fetchPrayerTimes()` on the next line, the provider was left on its
  /// initial `loading()` state forever: a shimmer that never resolves and has
  /// no retry. It only bit on installs that hadn't recorded the disclosure —
  /// i.e. every *fresh* install, which is exactly the path a reviewer and a
  /// first-time user take.
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  String _lastFetchDate = '';

  /// Identifies the times we last armed alarms for, so an identical re-emit
  /// (a cache read followed by a network fetch that agreed with it) doesn't
  /// tear down and rebuild five alarms for nothing.
  String? _scheduledSignature;

  static String _signatureOf(PrayerTimeModel d) =>
      '${d.fajer.toIso8601String()}|${d.dhuhr.toIso8601String()}|'
      '${d.asr.toIso8601String()}|${d.maghrib.toIso8601String()}|'
      '${d.isha.toIso8601String()}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastFetchDate = _todayString();
    // Wait for the widget tree to be built before requesting permissions or
    // touching platform channels — a MethodChannel round trip before runApp
    // is time the user spends looking at a blank window.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startUpTasks();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Detect when the app resumes from the background.
  ///
  /// Two things can have changed while we weren't looking, and they're
  /// independent:
  ///  * the **date** — midnight was crossed, so the Hijri date and times are
  ///    for a day that's over;
  ///  * the **place** — the user travelled, so the times are for a city
  ///    they're no longer in.
  ///
  /// Only the date was checked before, so travelling and reopening the app on
  /// the same day left the old city's times in place indefinitely.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;

    final today = _todayString();
    if (today != _lastFetchDate) {
      logDebug('📅 Date changed — refreshing prayer times');
      _lastFetchDate = today;
      ref.read(prayerTimesProvider.notifier).fetchPrayerTimes();
      // A full refresh re-reads the location anyway, so the check below would
      // be redundant work on top of it.
      return;
    }

    // Cheap: reads the OS's already-cached position, no GPS fix. Returns
    // without doing anything unless the user has actually moved.
    ref.read(prayerTimesProvider.notifier).checkForLocationChange();
  }

  /// Returns today's date as "yyyy-MM-dd".
  String _todayString() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  /// Everything that has to happen once, after the first frame.
  Future<void> _startUpTasks() async {
    // Off the critical path: the daily worker only matters tomorrow, so
    // blocking the first frame on a platform channel to register it (which is
    // what `main()` used to do) bought nothing.
    unawaited(_registerDailyWorker());

    await PrayerAlarmScheduler.ensureInitialised();
    await _requestPermissions();
  }

  Future<void> _registerDailyWorker() async {
    const channel = MethodChannel('com.myadhan/notification');
    try {
      await channel.invokeMethod('registerDailyPrayerWorker');
    } catch (e) {
      logWarning('Failed to register daily prayer worker', e);
    }
  }

  Future<void> _requestPermissions() async {
    // Notifications first, and on their own: this is what the prayer alerts
    // are for, and asking for it alongside location made the two prompts
    // indistinguishable from each other.
    await Permission.notification.request();

    // Location is only requested after the prominent disclosure Play requires
    // (see LocationDisclosure). A user who declines still gets prayer times —
    // from the cache, the last known coordinates, or a city they pick by hand.
    var mayAskForLocation = true;
    final alreadyGranted = await Permission.locationWhenInUse.isGranted;
    if (!alreadyGranted && mounted) {
      final seen = await LocationDisclosure.hasBeenShown();
      if (!seen) {
        if (!mounted) return;
        // The Navigator's own context, not this State's — see _navigatorKey.
        final dialogContext = _navigatorKey.currentContext;
        // `dialogContext.mounted`, not this State's: they are different
        // elements with different lifetimes, and it is the one we are about
        // to hand to showDialog that has to still be in the tree.
        if (dialogContext != null && dialogContext.mounted) {
          mayAskForLocation = await LocationDisclosure.show(dialogContext);
        } else {
          // No Navigator yet (the splash route hasn't mounted). Falling
          // through without the disclosure would mean asking for location
          // without it, which is the Play violation the dialog exists to
          // avoid — so skip the request this launch and try again next time,
          // deliberately leaving `location_disclosure_shown` unset.
          logWarning('Navigator unavailable — deferring location disclosure');
          mayAskForLocation = false;
        }
      }
      if (mayAskForLocation) {
        await Permission.locationWhenInUse.request();
      } else {
        logDebug('Location declined at disclosure — using cached data');
      }
    }

    // Exact alarms: only prompt when we don't already have the permission, so
    // returning users aren't bounced into system settings on every launch.
    if (!await PrayerAlarmScheduler.checkExactAlarmPermission()) {
      await PrayerAlarmScheduler.requestExactAlarmPermission();
    }

    // Fetch unconditionally, even when location was denied. The provider falls
    // back to the cached month, the last known coordinates and finally the
    // stored prayer_*_time prefs — and when it truly has nothing it produces
    // an error state with a retry button. Gating this call on the permission
    // left the provider in its initial loading() forever, which the UI
    // rendered as a shimmer that never resolved and could not be retried.
    if (!mounted) return;
    ref.read(prayerTimesProvider.notifier).fetchPrayerTimes();
  }

  Future<void> _scheduleNotifications(PrayerTimeModel data) async {
    await PrayerAlarmScheduler.scheduleAllPrayersWithData(data);
  }

  @override
  Widget build(BuildContext context) {
    // Reschedule alarms whenever a genuinely different day's times arrive.
    ref.listen<AsyncValue<PrayerTimeModel>>(prayerTimesProvider, (
      previous,
      next,
    ) {
      final data = next.value;
      if (data == null) return;

      final signature = _signatureOf(data);
      if (signature == _scheduledSignature) return;

      _scheduledSignature = signature;
      _scheduleNotifications(data);
    });

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      title: 'Adhani',
      // The UI is written in Arabic and lays itself out RTL, but nothing ever
      // told Flutter that — so Material's own strings (dialog semantics, the
      // text-field context menu, screen-reader announcements) came out in
      // English, and `DateFormat.jm(locale)` had no locale data to resolve
      // against.
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ar'), Locale('en')],
      theme: ThemeData(
        fontFamily: 'cairo',
        scaffoldBackgroundColor: AppColors.surface,
        canvasColor: AppColors.surface,
        // A tap target smaller than 48dp is an accessibility failure; this
        // makes Material's own controls honour that by default.
        materialTapTargetSize: MaterialTapTargetSize.padded,
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: <TargetPlatform, PageTransitionsBuilder>{
            TargetPlatform.android: FadeTransitionBuilder(),
            TargetPlatform.iOS: FadeTransitionBuilder(),
          },
        ),
      ),
      builder: (context, child) {
        // Honour the system font-size setting, but bound it. Every size in
        // this app is a hardcoded logical pixel value inside fixed-height
        // rows and cards; at the 2.0x the platform allows, the prayer rows,
        // the countdown and the nav bar all overflow. Clamping keeps large
        // text genuinely larger while staying inside the layouts.
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: media.textScaler.clamp(
              minScaleFactor: 0.85,
              maxScaleFactor: 1.3,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const SplashScreen(nextScreen: MainScreen()),
    );
  }
}

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key});

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('com.myadhan/notification');

  int _selectedIndex = 0;

  /// Adhkar sits in the middle: it is the one tab used several times a day
  /// that isn't the prayer times themselves.
  static const _tabs = <({String asset, String label})>[
    (asset: 'assets/h2.svg', label: 'الرئيسية'),
    (asset: 'assets/h3.svg', label: 'المواقيت'),
    (asset: tasbihIconAsset, label: 'الأذكار'),
    (asset: 'assets/h1.svg', label: 'القبلة'),
    (asset: 'assets/settingsIcon.svg', label: 'الإعدادات'),
  ];

  static const _qiblaTab = 3;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A reminder tapped while the app is already in front: no resume follows,
    // so the activity says so itself.
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'adhkarLaunched') await _openPendingAdhkar();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingAdhkar());
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _openPendingAdhkar();
  }

  /// A tapped adhkar reminder (`AdhkarReminder.kt`) opens the app with the
  /// category it was for; the activity holds it until asked here, so a cold
  /// start (Dart not up yet when the intent arrived) is covered as well as a
  /// warm one.
  Future<void> _openPendingAdhkar() async {
    String? id;
    try {
      id = await _channel.invokeMethod<String>('consumeLaunchAdhkar');
    } catch (e) {
      logWarning('Could not read the launch adhkar', e);
    }
    final category = AdhkarCategory.fromId(id);
    if (category == null || !mounted) return;
    setState(() => _selectedIndex = 2);
    await openAdhkarReader(context, category);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: FadeIndexedStack(
        index: _selectedIndex,
        children: [
          const AdhanScreen(),
          const PrayerTimeScreen(),
          const AdhkarScreen(),
          QiblaScreen(isActive: _selectedIndex == _qiblaTab),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: _GlassNavBar(
        tabs: _tabs,
        index: _selectedIndex,
        onSelect: (i) => setState(() => _selectedIndex = i),
      ),
    );
  }
}

/// The bottom navigation bar, with a "liquid glass" tab switch: the lit
/// pill swells into a clear lens a little taller than the bar, glides to the
/// tapped tab on a spring (stretching with its speed, landing with a slight
/// overshoot) magnifying the bar under it, then settles back down into the
/// pill. The bar itself stays still.
///
/// All of it is one [AnimationController] and the pure [_NavFrame] maths,
/// so nothing is drawn or rebuilt between switches.
class _GlassNavBar extends StatefulWidget {
  const _GlassNavBar({
    required this.tabs,
    required this.index,
    required this.onSelect,
  });

  final List<({String asset, String label})> tabs;
  final int index;
  final ValueChanged<int> onSelect;

  /// The bar's corner radius. 24, one step up the {12, 24, 36} scale, so the
  /// bar reads as the same outlined capsule as the pill headings.
  static final radius = BorderRadius.circular(24);

  /// [sideGap] in from each side, [height] tall. 64 rather than 58: with the
  /// 6dp each item needs to sit inside the pill, 58 left a 42dp tap target,
  /// under the 48dp minimum.
  static const double sideGap = 12;
  static const double height = 64;

  @override
  State<_GlassNavBar> createState() => _GlassNavBarState();
}

class _GlassNavBarState extends State<_GlassNavBar>
    with SingleTickerProviderStateMixin {
  /// What the bar looks like under the lens: its fill over the bottom of
  /// the app's backdrop, inside the bar's outline.
  static final _lensFill = DecoratedBox(
    decoration: BoxDecoration(
      color: Color.alphaBlend(AppColors.barFill, AppColors.bottomFade),
      borderRadius: _GlassNavBar.radius,
    ),
  );

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _NavFrame.totalMs),
    value: 1,
  );

  /// Where the current switch started, in tab slots (fractional when a tap
  /// lands mid-glide), and how swollen the lens already was then.
  late double _fromSlot = widget.index.toDouble();
  double _startPresence = 0;
  _NavFrame? _last;

  @override
  void didUpdateWidget(_GlassNavBar old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    final last = _last;
    // Carry on from wherever the lens is now, already swollen if it was.
    _fromSlot = last?.slot ?? old.index.toDouble();
    _startPresence = last?.presence ?? 0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    // Clear of the system navigation bar: with gesture navigation that's a
    // thin handle, but 3-button navigation is ~48dp, and a fixed 16 put the
    // bar's lower half under the buttons.
    final systemBar = MediaQuery.viewPaddingOf(context).bottom;
    final bottomGap = systemBar > 8 ? systemBar + 8 : 16.0;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    const barH = _GlassNavBar.height;

    // The capsule used to be frosted glass: a BackdropFilter blur of
    // whatever was behind it. With nothing behind it but the app's backdrop,
    // a blur of that backdrop *is* the backdrop, so the bar paints the
    // backdrop itself, lined up with the screen's (every tab's background
    // fills the whole screen; no tab has an app bar). Under Impeller a
    // backdrop blur made the GPU copy and blur the screen on every frame
    // something moved: Settings scrolled at 18 fps on the emulator.
    final background = ClipRRect(
      borderRadius: _GlassNavBar.radius,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: -_GlassNavBar.sideGap,
            top: -(screen.height - bottomGap - barH),
            width: screen.width,
            height: screen.height,
            child: const IgnorePointer(child: AppBackgroundLayers()),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.barFill,
              borderRadius: _GlassNavBar.radius,
              border: Border.all(color: AppColors.hairline),
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.only(
        bottom: bottomGap,
        right: _GlassNavBar.sideGap,
        left: _GlassNavBar.sideGap,
      ),
      child: SizedBox(
        height: barH,
        child: LayoutBuilder(
          builder: (context, box) {
            final geometry = _NavGeometry(
              width: box.maxWidth,
              height: barH,
              count: widget.tabs.length,
              rtl: rtl,
            );
            return AnimatedBuilder(
              animation: _controller,
              child: RepaintBoundary(child: background),
              builder: (context, background) {
                final f = _NavFrame(
                  ms: _controller.value * _NavFrame.totalMs,
                  fromSlot: _fromSlot,
                  toSlot: widget.index,
                  startPresence: _startPresence,
                  geometry: geometry,
                );
                _last = f;
                final items = Row(
                  children: [
                    for (var i = 0; i < widget.tabs.length; i++)
                      Expanded(
                        child: _NavItem(
                          asset: widget.tabs[i].asset,
                          label: widget.tabs[i].label,
                          selected: i == widget.index,
                          lit: f.litFor(i),
                          onTap: () {
                            if (i != widget.index) {
                              HapticFeedback.selectionClick();
                              widget.onSelect(i);
                            }
                          },
                        ),
                      ),
                  ],
                );
                return Stack(
                  clipBehavior: Clip.none,
                  fit: StackFit.expand,
                  children: [
                    background!,
                    if (f.pillOpacity > 0)
                      Positioned.fromRect(
                        rect: f.pillRect,
                        child: Opacity(
                          opacity: f.pillOpacity,
                          child: const _NavPill(),
                        ),
                      ),
                    items,
                    if (f.lensOpacity > 0)
                      Positioned.fromRect(
                        rect: f.lensRect,
                        child: Opacity(
                          opacity: f.lensOpacity,
                          child: _NavLens(
                            frame: f,
                            // The bar again, under glass: drawn by the lens
                            // magnified about its own centre. A flat fill,
                            // not the patterned backdrop: the pattern is 5%
                            // white, invisible at this size, and redrawing
                            // it magnified every frame cost frames.
                            bar: IgnorePointer(
                              child: ExcludeSemantics(
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [_lensFill, items],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Where the tabs are: [count] equal slots across [width], slot 0 at the
/// start (the right, in Arabic).
class _NavGeometry {
  const _NavGeometry({
    required this.width,
    required this.height,
    required this.count,
    required this.rtl,
  });

  final double width;
  final double height;
  final int count;
  final bool rtl;

  double get slotWidth => width / count;

  /// The centre x of (fractional) [slot], in the bar's own coordinates.
  double centreOf(double slot) {
    final fromStart = (slot + 0.5) * slotWidth;
    return rtl ? width - fromStart : fromStart;
  }
}

/// One frame of a tab switch, [ms] into it: pure maths, no widgets.
///
/// Timeline: the lens swells over [growMs]; it glides from [glideDelayMs]
/// on an underdamped spring; it starts settling back into the pill 70% of
/// the way through the glide, over [settleMs], and is back to rest by
/// [totalMs].
class _NavFrame {
  _NavFrame({
    required this.ms,
    required this.fromSlot,
    required int toSlot,
    required this.startPresence,
    required this.geometry,
  }) : toSlot = toSlot.toDouble() {
    final grow =
        startPresence +
        (1 - startPresence) * Curves.easeOutCubic.transform(_unit(ms / growMs));
    final travelS = ((ms - glideDelayMs) / 1000).clamp(0.0, glideMs / 1000);
    glide = ms - glideDelayMs >= glideMs ? 1.0 : _springAt(travelS);
    settle = Curves.easeInOutCubic.transform(
      _unit((ms - settleAtMs) / settleMs),
    );
    presence = this.toSlot == fromSlot ? 0 : grow * (1 - settle);
    final moving = ms > glideDelayMs && ms - glideDelayMs < glideMs;
    final reach = (this.toSlot - fromSlot).abs().clamp(0.0, 1.0);
    speed = moving ? (_springSpeedAt(travelS) / _peakSpeed) * reach : 0;
  }

  static const growMs = 150.0;
  static const glideDelayMs = 20.0;
  static const glideMs = 430.0;
  static const settleAtMs = glideDelayMs + glideMs * 0.7;
  static const settleMs = 240.0;
  static const totalMs = 620;

  /// Spring: ζ 0.86 (under a 1% overshoot), ω √300 rad/s: soft enough to
  /// read as a glide rather than a snap.
  static final _omega = math.sqrt(300);
  static const _zeta = 0.86;
  static final _omegaD = _omega * math.sqrt(1 - _zeta * _zeta);
  static final _peakSpeed = () {
    var peak = 1e-6;
    for (var t = 0.0; t < glideMs / 1000; t += 0.002) {
      peak = math.max(peak, _springSpeedAt(t));
    }
    return peak;
  }();

  /// How far (0→1, overshooting a little) the spring has moved after [t] s.
  static double _springAt(double t) {
    final decay = math.exp(-_zeta * _omega * t);
    return 1 -
        decay *
            (math.cos(_omegaD * t) +
                _zeta * _omega / _omegaD * math.sin(_omegaD * t));
  }

  static double _springSpeedAt(double t) =>
      (_omega * _omega / _omegaD) *
      math.exp(-_zeta * _omega * t) *
      math.sin(_omegaD * t).abs();

  static double _unit(double v) => v.clamp(0.0, 1.0);

  final double ms;
  final double fromSlot;
  final double toSlot;
  final double startPresence;
  final _NavGeometry geometry;

  late final double glide;
  late final double settle;

  /// How much of the clear lens is showing, 0 at rest.
  late final double presence;

  /// The glide's speed now, 0..1 of its peak, less for a one-tab hop.
  late final double speed;

  /// The pill or lens position, in slots.
  double get slot => fromSlot + (toSlot - fromSlot) * glide;

  double get centreX => geometry.centreOf(slot);

  /// The lit pill: one tab, 6dp in on each side, concentric with the bar.
  Rect get pillRect => Rect.fromCenter(
    center: Offset(centreX, geometry.height / 2),
    width: geometry.slotWidth - 12,
    height: geometry.height - 12,
  );

  double get pillOpacity => 1 - presence;

  /// The lens: the pill swollen to a full tab wide and 4dp taller than the
  /// bar (2dp proud of each edge), stretched wider and flatter with its
  /// speed.
  Rect get lensRect {
    final rest = pillRect;
    final w = _lerp(rest.width, geometry.slotWidth, presence);
    final h = _lerp(rest.height, geometry.height + 4, presence);
    return Rect.fromCenter(
      center: rest.center,
      width: w * (1 + 0.16 * speed),
      height: h * (1 - 0.05 * speed),
    );
  }

  double get lensOpacity => (presence * 1.6).clamp(0.0, 1.0);

  /// How much the lens enlarges what's under it.
  double get magnify => _lerp(1, 1.15, presence);

  /// The tab drawn as current (dark on the pill): the one the pill sits on,
  /// faded out as the lens swells and in as it settles.
  double litFor(int i) {
    final under = settle > 0 || toSlot == fromSlot ? toSlot : fromSlot;
    if ((i - under).abs() > 0.01) return 0;
    return 1 - presence;
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}

/// The clear glass lens: a capsule showing the bar under it magnified about
/// its centre, with a bright rim and a faint sheen, no blur.
class _NavLens extends StatelessWidget {
  const _NavLens({required this.frame, required this.bar});

  final _NavFrame frame;
  final Widget bar;

  @override
  Widget build(BuildContext context) {
    final lens = frame.lensRect;
    final radius = BorderRadius.circular(lens.shortestSide / 2);
    final m = frame.magnify;
    // From the bar's coordinates to the lens's, magnified about the lens
    // centre.
    final c = lens.center;
    final transform =
        Matrix4.identity()
          ..translateByDouble(c.dx - lens.left, c.dy - lens.top, 0, 1)
          ..scaleByDouble(m, m, 1, 1)
          ..translateByDouble(-c.dx, -c.dy, 0, 1);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: 0,
              top: 0,
              width: frame.geometry.width,
              height: frame.geometry.height,
              child: Transform(transform: transform, child: bar),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: 0.16),
                      Colors.white.withValues(alpha: 0.02),
                      AppColors.accent.withValues(alpha: 0.08),
                    ],
                    stops: const [0, 0.55, 1],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.55),
                    width: 1.2,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One tab: icon over label, [lit] 0..1 from the bar's colour to dark on
/// the pill, with a small lift for the lit glyph.
class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.asset,
    required this.label,
    required this.selected,
    required this.lit,
    required this.onTap,
  });

  final String asset;
  final String label;
  final bool selected;
  final double lit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color.lerp(AppColors.label, AppColors.surface, lit)!;
    // The bar was four unlabelled SVGs: TalkBack read "button, button,
    // button, button" with no way to tell which tab was current.
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // The label is visible as well as spoken. Glyphs with no words asked
        // a first-time user to guess that the compass rose meant "Qibla".
        child: ExcludeSemantics(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Transform.scale(
                scale: 1 + 0.12 * lit,
                child: SvgPicture.asset(
                  asset,
                  width: 20,
                  height: 20,
                  colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                ),
              ),
              const SizedBox(height: 3),
              // scaleDown: at the 1.3x text-scale ceiling on a 320dp phone
              // the longest label no longer fits its fifth of the bar, and
              // shrinking beats an ellipsis on a tab name.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: 'cairo',
                      fontSize: 12,
                      height: 1.3,
                      fontWeight: lit > 0.5 ? FontWeight.w700 : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The current tab's pill: the pale "arch" gradient with a soft accent glow
/// (DESIGN_IDENTITY §1c, "nav-bar selected glow").
class _NavPill extends StatelessWidget {
  const _NavPill();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        // 18 = the bar's 24 minus the 6 around the pill: concentric corners.
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [AppColors.archTop, AppColors.archMid, AppColors.archBottom],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.28),
            blurRadius: 14,
            spreadRadius: 0.5,
          ),
        ],
      ),
    );
  }
}

/// A cross-fading stack that preserves the state of its children, achieving
/// an efficient transition similar to IndexedStack with fading children.
///
/// Children are built lazily and then kept. The previous version built all
/// four screens during the first frame, so opening the app paid for the Qibla
/// screen's compass subscription and audio players, and the prayer screen's
/// reverse-geocode, before the user had chosen to visit either of them.
class FadeIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;
  final Duration duration;

  const FadeIndexedStack({
    super.key,
    required this.index,
    required this.children,
    this.duration = const Duration(milliseconds: 350),
  });

  @override
  State<FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<FadeIndexedStack> {
  late final Set<int> _visited = {widget.index};

  @override
  void didUpdateWidget(FadeIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visited.add(widget.index);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: List.generate(widget.children.length, (i) {
        if (!_visited.contains(i)) return const SizedBox.shrink();
        final isActive = i == widget.index;
        return IgnorePointer(
          ignoring: !isActive,
          // Off-screen tabs shouldn't be describing themselves to a screen
          // reader — without this, TalkBack walks all four at once.
          child: ExcludeSemantics(
            excluding: !isActive,
            // The fade must sit *outside* the TickerMode, not inside it.
            //
            // AnimatedOpacity drives this cross-fade with its own ticker, and
            // that ticker is vsynced against the nearest enclosing TickerMode.
            // Nested the other way round, leaving a tab muted its fade in the
            // very same frame that asked the fade to run — so the animation
            // never advanced and the tab stayed pinned at opacity 1.0. Because
            // a later child paints over an earlier one, every tab the user had
            // ever opened stayed stacked opaquely on top of the one they'd
            // actually selected: you could move to a tab you hadn't visited
            // yet, but never back to one you had.
            child: AnimatedOpacity(
              duration: widget.duration,
              curve: Curves.easeInOut,
              opacity: isActive ? 1.0 : 0.0,
              // Animations in a fully faded-out child are invisible work.
              // The outgoing tab's own animations stop the moment it's
              // deselected rather than when the fade lands — 350ms of a
              // frozen second hand under a dissolving layer, which is not
              // something the eye can pick up.
              child: TickerMode(enabled: isActive, child: widget.children[i]),
            ),
          ),
        );
      }),
    );
  }
}
