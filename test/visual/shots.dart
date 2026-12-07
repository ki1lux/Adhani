// Screenshot harness — NOT a test (no `_test.dart` suffix, so `flutter test`
// skips it). Run explicitly:
//
//   SHOT_DIR=/abs/out/dir flutter test test/visual/shots.dart
//
// Renders each tab of MainScreen — plus a dialog, a toast, the splash and the
// loading skeleton — with the real fonts and assets, fake prayer data and a
// faked live compass, and writes PNGs to SHOT_DIR.
//
//   SHOT_LOCALE=ar|en   text direction (default en = LTR; ar = RTL)
//   SHOT_W / SHOT_H     logical size (default 412 x 892)
//   SHOT_SCALE          text scale (default 1.0; the app clamps at 1.3)
//
// The run always *exits* non-zero: the Qibla tab's audio players have no
// platform side under `flutter test`, and their MissingPluginExceptions fail
// the test after the images are already written. Read the "captured; N
// unexpected error(s)" line instead — that count excludes them, and it is
// where an overflow would show up.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myadhan/controller/LocationController.dart';
import 'package:myadhan/main.dart';
import 'package:myadhan/model/PrayerTimeModel.dart';
import 'package:myadhan/providers/prayer_times_provider.dart';
import 'package:myadhan/services/adhkar_progress.dart';
import 'package:myadhan/services/prayer_calculator.dart';
import 'package:myadhan/theme/app_colors.dart';
import 'package:myadhan/view/PrayerTimeScreen.dart';
import 'package:myadhan/view/splash_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNotifier extends PrayerTimesNotifier {
  _FakeNotifier(PrayerTimeModel model)
    : super(LocationController(), const PrayerCalculator()) {
    state = AsyncValue.data(model);
  }

  @override
  Future<void> fetchPrayerTimes({double? lat, double? lng}) async {}

  @override
  void scheduleNextDayRefresh() {}
}

PrayerTimeModel _model() {
  final now = DateTime.now();
  DateTime at(int h, int m) => DateTime(now.year, now.month, now.day, h, m);
  // Three passed, one next, one upcoming — whenever the harness is run.
  final minutesLeftToday = (23 * 60 + 58) - (now.hour * 60 + now.minute);
  final lead = minutesLeftToday.clamp(2, 92);
  final next = now.add(Duration(minutes: lead));
  final later = next.add(Duration(minutes: ((minutesLeftToday - lead) ~/ 2)));
  return PrayerTimeModel(
    fajer: at(5, 42),
    dhuhr: at(12, 35),
    asr: at(15, 14),
    maghrib: DateTime(now.year, now.month, now.day, next.hour, next.minute),
    isha: DateTime(now.year, now.month, now.day, later.hour, later.minute),
    dateOnHijri: '7 جمادى الآخرة 1448',
  );
}

Future<void> _loadFonts() async {
  final cairo = FontLoader('cairo')..addFont(
    File(
      'fonts/Cairo-VariableFont_slnt,wght.ttf',
    ).readAsBytes().then((b) => ByteData.view(b.buffer)),
  );
  await cairo.load();

  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    final icons = File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      final loader = FontLoader('MaterialIcons')
        ..addFont(icons.readAsBytes().then((b) => ByteData.view(b.buffer)));
      await loader.load();
    }
  }
}

final _boundaryKey = GlobalKey();

double _env(String key, double fallback) =>
    double.tryParse(Platform.environment[key] ?? '') ?? fallback;

final _w = _env('SHOT_W', 412);
final _h = _env('SHOT_H', 892);
final _scale = _env('SHOT_SCALE', 1.0);

Future<void> _shoot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOT_DIR'] ?? 'build/shots';
  await tester.runAsync(() async {
    final boundary =
        _boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2.0);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$dir/$name.png')..createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

List<String>? _errors;

/// Takes whatever error the test binding is holding, so it is reported in
/// the summary instead of failing the run. Called after every pump: the
/// binding keeps only the first error between two drains.
void _drain(WidgetTester tester) {
  final error = tester.takeException();
  if (error != null) _errors?.add(error.toString());
}

/// Lets real async work (asset decoding, SVG parsing) complete, then pumps.
Future<void> _settle(WidgetTester tester, [int rounds = 6]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pump(const Duration(milliseconds: 120));
    _drain(tester);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('ar');
    await _loadFonts();
  });

  testWidgets('capture all tabs', (tester) async {
    tester.view.physicalSize = Size(_w * 2, _h * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      'city_name': 'الجزائر العاصمة',
      'country_name': 'الجزائر',
      'cached_hijri_date': '7 جمادى الآخرة 1448',
      'calculation_method': 19,
      'last_latitude': 36.75,
      'last_longitude': 3.06,
      // Today's waking adhkar already read, for the completion shot.
      AdhkarProgress.key: jsonEncode({
        'day': AdhkarProgress.dayKey(DateTime.now()),
        'sessions': {
          'waking': [1, 1, 1, 1],
          'after_prayer_1': [3, 1, 1, 1, 33, 1, 3, 1, 10, 1],
        },
      }),
    });

    // A live compass, so the Qibla tab renders its real state rather than
    // the "no permission" fallback: permission granted, one position fix, and
    // a steady heading.
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => call.method == 'checkPermissionStatus' ? 1 : null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.myadhan/notification'),
      (call) async => null,
    );
    messenger.setMockStreamHandler(
      const EventChannel('hemanthraj/flutter_compass'),
      MockStreamHandler.inline(
        onListen: (args, events) => events.success([38.0, 38.0, 5.0]),
      ),
    );
    messenger.setMockStreamHandler(
      const EventChannel('flutter.baseflow.com/geolocator_updates'),
      MockStreamHandler.inline(
        onListen:
            (args, events) => events.success({
              'latitude': 36.75,
              'longitude': 3.06,
              'timestamp': DateTime.now().millisecondsSinceEpoch,
              'accuracy': 5.0,
              'altitude': 0.0,
              'altitude_accuracy': 0.0,
              'heading': 0.0,
              'heading_accuracy': 0.0,
              'speed': 0.0,
              'speed_accuracy': 0.0,
              'is_mocked': false,
            }),
      ),
    );

    final errors = <String>[];
    _errors = errors;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          prayerTimesProvider.overrideWith((ref) => _FakeNotifier(_model())),
        ],
        child: RepaintBoundary(
          key: _boundaryKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            // Same locale set-up as the real app. SHOT_LOCALE=ar renders the
            // RTL layout an Arabic- (or any non-English-) language device
            // resolves to; `en` renders the LTR one.
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('ar'), Locale('en')],
            locale: Locale(Platform.environment['SHOT_LOCALE'] ?? 'en'),
            theme: ThemeData(
              fontFamily: 'cairo',
              scaffoldBackgroundColor: AppColors.surface,
              canvasColor: AppColors.surface,
            ),
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(_w, _h),
                padding: const EdgeInsets.only(top: 32, bottom: 20),
                viewPadding: const EdgeInsets.only(top: 32, bottom: 20),
                textScaler: TextScaler.linear(_scale),
              ),
              child: const MainScreen(),
            ),
          ),
        ),
      ),
    );

    await _settle(tester);
    // Past the countdown's first one-second tick, so the shot shows a real
    // remaining time rather than its initial 00:00:00.
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump(const Duration(milliseconds: 1100));
    await _shoot(tester, '1_home');

    for (final tab in const [
      ('المواقيت', '2_prayers'),
      ('الأذكار', '5_adhkar'),
      ('القبلة', '3_qibla'),
      ('الإعدادات', '4_settings'),
    ]) {
      await tester.tap(find.bySemanticsLabel(tab.$1).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await _settle(tester, 12);
      await _shoot(tester, tab.$2);

      if (tab.$2 == '2_prayers') {
        // .last: the Home tab is still in the tree and has its own 'الظهر'.
        await tester.tap(find.text('الظهر').last);
        await tester.pump();
        await _settle(tester, 8);
        await _shoot(tester, '2b_sound_dialog');
        // The sheet has no Cancel: it closes on the scrim, like any sheet.
        await tester.tapAt(const Offset(10, 10));
        await tester.pump();
        await _settle(tester, 6);
      }
      if (tab.$2 == '5_adhkar') {
        Future<void> back() async {
          await tester.tap(find.byTooltip('رجوع').last);
          await tester.pump();
          await _settle(tester, 8);
        }

        // The reader, part-way: the first dhikr counted, the second begun.
        await tester.tap(find.text('أذكار المساء').last);
        await tester.pump();
        await _settle(tester, 10);
        await tester.tap(find.bySemanticsLabel(RegExp('عُدّ مرة')).last);
        await tester.pump(const Duration(milliseconds: 700));
        await _settle(tester, 8);
        await tester.tap(find.bySemanticsLabel(RegExp('عُدّ مرة')).last);
        await tester.pump();
        await _settle(tester, 6);
        await _shoot(tester, '5b_reader');
        await back();

        await tester.tap(find.text('المسبحة').last);
        await tester.pump();
        await _settle(tester, 10);
        for (var i = 0; i < 21; i++) {
          await tester.tap(find.bySemanticsLabel(RegExp('اضغط للعدّ')).last);
          await tester.pump(const Duration(milliseconds: 16));
        }
        await _settle(tester, 6);
        await _shoot(tester, '5c_tasbih');
        await back();

        // Finished today (seeded above): opens on its completion.
        await tester.tap(find.text('أذكار الاستيقاظ').last);
        await tester.pump();
        await _settle(tester, 10);
        await _shoot(tester, '5d_done');
        await back();
        await _shoot(tester, '5e_adhkar_after');
      }
      if (tab.$2 == '4_settings') {
        await tester.tap(find.text('طريقة الحساب').last);
        await tester.pump();
        await _settle(tester, 8);
        await _shoot(tester, '4b_method_dialog');
        await tester.tapAt(const Offset(10, 10));
        await tester.pump();
        await _settle(tester, 6);
        await tester.tap(find.byType(Switch).last);
        await tester.pump();
        await _settle(tester, 6);
        await _shoot(tester, '4c_toast');
        await tester.pump(const Duration(seconds: 4));
        await tester.drag(
          find.text('طريقة الحساب').last,
          const Offset(0, -460),
        );
        await _settle(tester, 8);
        await _shoot(tester, '4d_settings_adhkar');
      }
    }

    // Tear down timers (clock, countdown, pulse) before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));

    _drain(tester);
    _errors = null;
    // The Qibla tab's tick-sound players have no platform side here, so a
    // handful of MissingPluginExceptions are expected and say nothing about
    // the app. Anything else — an overflow above all — is worth reading.
    final real = errors.where((e) => !e.contains('MissingPlugin')).toList();
    // ignore: avoid_print
    print('captured; ${real.length} unexpected error(s)');
    for (final e in real) {
      // ignore: avoid_print
      print('  · $e');
    }
  });

  testWidgets('capture splash and loading skeleton', (tester) async {
    tester.view.physicalSize = Size(_w * 2, _h * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'city_name': 'الجزائر العاصمة',
      'country_name': 'الجزائر',
    });

    Widget app(Widget home, {List<Override> overrides = const []}) =>
        ProviderScope(
          overrides: overrides,
          child: RepaintBoundary(
            key: _boundaryKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                fontFamily: 'cairo',
                scaffoldBackgroundColor: AppColors.surface,
              ),
              home: home,
            ),
          ),
        );

    await tester.pumpWidget(
      app(const SplashScreen(nextScreen: Scaffold(body: SizedBox.expand()))),
    );
    await _settle(tester, 3);
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 500));
    await _shoot(tester, '0_splash');
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      app(
        const PrayerTimeScreen(),
        overrides: [
          prayerTimesProvider.overrideWith((ref) => _LoadingNotifier()),
        ],
      ),
    );
    await _settle(tester, 4);
    await _shoot(tester, '2c_skeleton');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}

class _LoadingNotifier extends PrayerTimesNotifier {
  _LoadingNotifier() : super(LocationController(), const PrayerCalculator());

  @override
  Future<void> fetchPrayerTimes({double? lat, double? lng}) async {}

  @override
  void scheduleNextDayRefresh() {}
}
