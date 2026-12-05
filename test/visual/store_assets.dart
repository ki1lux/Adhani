// Google Play listing artwork — NOT a test (no `_test.dart` suffix, so
// `flutter test` skips it). Run explicitly:
//
//   TZ=Africa/Algiers STORE_DIR=/abs/out/dir \
//     flutter test test/visual/store_assets.dart
//
// then flatten the alpha channel (Play wants 24-bit PNGs) — the command is in
// PLAY_STORE_CHECKLIST.md §6.
//
// Writes, under STORE_DIR:
//   featureGraphic.png                1024×500
//   phoneScreenshots/1..6.png         1080×1920 (9:16), captioned
//
// Every screen is the real widget tree, with the real fonts and assets. The
// prayer times are the app's own on-device calculation for Algiers at the
// moment of rendering, so nothing on screen is invented except the compass
// heading (there is no magnetometer under `flutter test`).
//
// The run exits non-zero once the images are written: the Qibla tab's tick
// sounds have no platform side here. Check the "wrote" lines instead.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myadhan/controller/LocationController.dart';
import 'package:myadhan/main.dart';
import 'package:myadhan/model/PrayerTimeModel.dart';
import 'package:myadhan/providers/prayer_times_provider.dart';
import 'package:myadhan/services/prayer_calculator.dart';
import 'package:myadhan/theme/app_colors.dart';
import 'package:myadhan/view/AppBackground.dart';
import 'package:myadhan/view/AppOrnaments.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Algiers — the default calculation method (19) is Algeria's.
const _lat = 36.7538;
const _lng = 3.0588;
const _method = 19;

/// The phone the screens are laid out for, in logical pixels.
const _phone = Size(412, 892);

/// Play's preferred phone screenshot: 1080×1920 (9:16).
const _shotCanvas = Size(432, 768);
const _shotRatio = 2.5;

/// Play's feature graphic: exactly 1024×500.
const _featureCanvas = Size(512, 250);
const _featureRatio = 2.0;

String get _outDir => Platform.environment['STORE_DIR'] ?? 'build/store';

/// Today's real schedule, the way the provider would produce it: tomorrow's
/// once Isha + 35m has passed.
PrayerTimeModel _algiers() {
  const calc = PrayerCalculator();
  final now = DateTime.now();
  final today = calc.compute(
    latitude: _lat,
    longitude: _lng,
    date: now,
    method: _method,
  );
  final day =
      now.isAfter(today.isha.add(const Duration(minutes: 35)))
          ? calc.compute(
            latitude: _lat,
            longitude: _lng,
            date: now.add(const Duration(days: 1)),
            method: _method,
          )
          : today;
  return PrayerTimeModel(
    fajer: day.fajer,
    dhuhr: day.dhuhr,
    asr: day.asr,
    maghrib: day.maghrib,
    isha: day.isha,
    dateOnHijri: calc.hijriNow(
      latitude: _lat,
      longitude: _lng,
      method: _method,
    ),
  );
}

class _Fixed extends PrayerTimesNotifier {
  _Fixed(PrayerTimeModel model)
    : super(LocationController(), const PrayerCalculator()) {
    state = AsyncValue.data(model);
  }

  @override
  Future<void> fetchPrayerTimes({double? lat, double? lng}) async {}

  @override
  void scheduleNextDayRefresh() {}
}

Future<void> _loadFonts() async {
  Future<ByteData> bytes(String path) =>
      File(path).readAsBytes().then((b) => ByteData.view(b.buffer));

  await (FontLoader('cairo')
    ..addFont(bytes('fonts/Cairo-VariableFont_slnt,wght.ttf'))).load();

  final root = Platform.environment['FLUTTER_ROOT'];
  final icons =
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  if (root != null && File(icons).existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(bytes(icons))).load();
  }
}

/// A live compass: permission granted, one position fix, a steady heading.
void _mockPlatform(WidgetTester tester, {required double heading}) {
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
      onListen: (args, events) => events.success([heading, heading, 5.0]),
    ),
  );
  messenger.setMockStreamHandler(
    const EventChannel('flutter.baseflow.com/geolocator_updates'),
    MockStreamHandler.inline(
      onListen:
          (args, events) => events.success({
            'latitude': _lat,
            'longitude': _lng,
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
}

final _canvasKey = GlobalKey();

Future<void> _write(WidgetTester tester, String name, double ratio) async {
  await tester.runAsync(() async {
    final boundary =
        _canvasKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: ratio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$_outDir/$name')..createSync(recursive: true);
    file.writeAsBytesSync(data!.buffer.asUint8List());
    // ignore: avoid_print
    print('wrote $name (${image.width}×${image.height})');
  });
}

/// Lets real async work (asset decoding, SVG parsing) finish, then pumps.
Future<void> _settle(WidgetTester tester, [int rounds = 8]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pump(const Duration(milliseconds: 120));
    tester.takeException();
  }
}

/// The app as it runs on a phone, with its own navigator so dialogs and
/// toasts stay inside the frame.
Widget _app(PrayerTimeModel model) {
  return MediaQuery(
    data: const MediaQueryData(
      size: _phone,
      padding: EdgeInsets.only(top: 32, bottom: 20),
      viewPadding: EdgeInsets.only(top: 32, bottom: 20),
    ),
    child: ProviderScope(
      overrides: [prayerTimesProvider.overrideWith((ref) => _Fixed(model))],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ar'), Locale('en')],
        locale: const Locale('ar'),
        theme: ThemeData(
          fontFamily: 'cairo',
          scaffoldBackgroundColor: AppColors.surface,
          canvasColor: AppColors.surface,
        ),
        home: const MainScreen(),
      ),
    ),
  );
}

/// One store screenshot: a ruled caption over the phone screen.
class _Shot extends StatelessWidget {
  final String caption;
  final String detail;
  final Widget phone;

  const _Shot({
    required this.caption,
    required this.detail,
    required this.phone,
  });

  @override
  Widget build(BuildContext context) {
    return AppBackground(
      child: Column(
        children: [
          const SizedBox(height: 30),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: HairlineHeading.title(caption),
          ),
          const SizedBox(height: 6),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'cairo',
              fontSize: 14,
              height: 1.5,
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: FittedBox(
                child: Container(
                  width: _phone.width,
                  height: _phone.height,
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(44),
                    border: Border.all(color: AppColors.outline, width: 3),
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(44),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x99000000),
                        blurRadius: 40,
                        offset: Offset(0, 16),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(44),
                    child: phone,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _canvas(Widget child) {
  return RepaintBoundary(
    key: _canvasKey,
    child: Directionality(
      textDirection: TextDirection.rtl,
      child: MediaQuery(
        data: const MediaQueryData(),
        child: DefaultTextStyle(
          style: const TextStyle(fontFamily: 'cairo'),
          child: child,
        ),
      ),
    ),
  );
}

void _viewSize(WidgetTester tester, Size logical, double ratio) {
  tester.view.physicalSize = logical * ratio;
  tester.view.devicePixelRatio = ratio;
  addTearDown(tester.view.reset);
}

Future<void> _prefs() async {
  final model = _algiers();
  SharedPreferences.setMockInitialValues({
    'city_name': 'الجزائر العاصمة',
    'country_name': 'الجزائر',
    'cached_hijri_date': model.dateOnHijri,
    'calculation_method': _method,
    'last_latitude': _lat,
    'last_longitude': _lng,
  });
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
    await _loadFonts();
  });

  testWidgets('feature graphic', (tester) async {
    _viewSize(tester, _featureCanvas, _featureRatio);
    await tester.pumpWidget(
      _canvas(
        AppBackground(
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SilverText(
                      'أذاني',
                      style: TextStyle(
                        fontFamily: 'cairo',
                        fontSize: 56,
                        // Room under the ي's dots, which otherwise sit on
                        // the subtitle line.
                        height: 1.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Text(
                      'مواقيت الصلاة والأذان واتجاه القبلة',
                      style: TextStyle(
                        fontFamily: 'cairo',
                        fontSize: 17,
                        height: 1.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.secondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        TagChip('يعمل دون إنترنت'),
                        SizedBox(width: 8),
                        TagChip('23 طريقة حساب'),
                      ],
                    ),
                  ],
                ),
                const SizedBox(width: 36),
                Container(
                  width: 124,
                  height: 124,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.archTop.withValues(alpha: 0.18),
                        blurRadius: 36,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: Image.asset('assets/mainIcon.png'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await _settle(tester);
    await _write(tester, 'featureGraphic.png', _featureRatio);
  });

  final shots =
      <({String file, String caption, String detail, double heading})>[
        (
          file: '1.png',
          caption: 'الصلاة القادمة بنظرة واحدة',
          detail: 'عدّ تنازلي حيّ، ومواقيت يومك كاملة',
          heading: 0,
        ),
        (
          file: '2.png',
          caption: 'مواقيت دقيقة دون إنترنت',
          detail: 'تُحسب على جهازك، لأي مدينة وفي أي يوم',
          heading: 0,
        ),
        (
          file: '3.png',
          caption: 'اتجاه القبلة أينما كنت',
          detail: 'بوصلة تُخبرك إلى أين تلتفت، وبكم درجة',
          // Facing ~80° in Algiers (Qibla 105°): «أدر يمينًا 25°».
          heading: 80,
        ),
        (
          file: '4.png',
          caption: 'اختر صوت الأذان لكل صلاة',
          detail: 'خمسة أصوات، أو اهتزاز، أو صمت',
          heading: 0,
        ),
        (
          file: '5.png',
          caption: 'تنبيهات تعمل والتطبيق مغلق',
          detail: 'عدّاد في الإشعارات، وودجت للشاشة الرئيسية',
          heading: 0,
        ),
        (
          file: '6.png',
          caption: 'أذكارك اليومية في مكان واحد',
          detail: 'الصباح والمساء وبعد الصلاة، بعدّاد ومسبحة',
          heading: 0,
        ),
      ];

  for (final (index, shot) in shots.indexed) {
    testWidgets('phone screenshot ${shot.file}', (tester) async {
      _viewSize(tester, _shotCanvas, _shotRatio);
      _mockPlatform(tester, heading: shot.heading);
      await _prefs();

      await tester.pumpWidget(
        _canvas(
          _Shot(
            caption: shot.caption,
            detail: shot.detail,
            phone: _app(_algiers()),
          ),
        ),
      );
      await _settle(tester);

      Future<void> openTab(String label) async {
        await tester.tap(find.bySemanticsLabel(label).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await _settle(tester, 12);
      }

      switch (index) {
        case 1:
          await openTab('المواقيت');
        case 2:
          await openTab('القبلة');
        case 3:
          await openTab('المواقيت');
          await tester.tap(find.text('العصر').last);
          await tester.pump();
          await _settle(tester, 10);
        case 4:
          await openTab('الإعدادات');
        case 5:
          await openTab('الأذكار');
          // The row in «كل الأذكار», below the suggestion card.
          final morning = find.text('أذكار الصباح').last;
          await tester.ensureVisible(morning);
          await tester.tap(morning);
          await tester.pump();
          await _settle(tester, 12);
      }

      // Past the countdown's first one-second tick, so it shows a real
      // remaining time rather than its initial 00:00:00.
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pump(const Duration(milliseconds: 1100));
      await _settle(tester, 2);
      await _write(tester, 'phoneScreenshots/${shot.file}', _shotRatio);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      tester.takeException();
    });
  }
}
