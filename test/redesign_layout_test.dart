import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myadhan/controller/LocationController.dart';
import 'package:myadhan/main.dart';
import 'package:myadhan/model/PrayerTimeModel.dart';
import 'package:myadhan/model/dhikr.dart';
import 'package:myadhan/services/adhkar_progress.dart';
import 'package:myadhan/services/adhkar_repository.dart';
import 'package:myadhan/view/AdhkarReaderScreen.dart';
import 'package:myadhan/view/TasbihScreen.dart';
import 'package:myadhan/providers/prayer_times_provider.dart';
import 'package:myadhan/services/prayer_calculator.dart';
import 'package:myadhan/view/AppOrnaments.dart';
import 'package:myadhan/view/PrayerTimeScreen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Layout regression tests for the ruled-heading vocabulary and the screens
/// built from it.
///
/// Everything here is a failure `flutter analyze` cannot see: an overflow is
/// reported through the error reporter rather than thrown, and a rule that
/// lays out zero pixels wide is not an error at all — it is just missing.
void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  /// Overflow doesn't throw; it has to be captured deliberately, or the test
  /// passes while a striped banner fills the screen.
  Future<List<String>> overflowsWhile(Future<void> Function() body) async {
    final overflows = <String>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      final text = details.exceptionAsString();
      if (text.contains('overflowed')) overflows.add(text);
    };
    try {
      await body();
    } finally {
      FlutterError.onError = previous;
    }
    return overflows;
  }

  Widget rtl(Widget child, {double width = 320, double scale = 1.0}) {
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(child: SizedBox(width: width, child: child)),
          ),
        ),
      ),
    );
  }

  group('HairlineHeading', () {
    // 240 is narrower than any real phone; wrapping bugs show there first.
    for (final width in <double>[240, 320, 412]) {
      testWidgets('fits ${width}px at the 1.3x text-scale ceiling', (
        tester,
      ) async {
        final overflows = await overflowsWhile(() async {
          await tester.pumpWidget(
            rtl(
              const HairlineHeading.title(
                'مواقيـــت الصـــلاة',
                semanticsLabel: 'مواقيت الصلاة',
              ),
              width: width,
              scale: 1.3,
            ),
          );
        });
        expect(overflows, isEmpty);
      });
    }

    testWidgets('is read out as the plain word, not the stretched one', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        rtl(
          const HairlineHeading.title(
            'الإعـــدادات',
            semanticsLabel: 'الإعدادات',
          ),
        ),
      );

      // Tatweel is typographic elongation. Spoken, it is either dropped or
      // read as a pause in the middle of the word, depending on the engine.
      expect(find.bySemanticsLabel('الإعدادات'), findsOneWidget);
      expect(find.bySemanticsLabel('الإعـــدادات'), findsNothing);
      handle.dispose();
    });
  });

  group('AppPanel', () {
    testWidgets('draws a full-width rule between every pair of rows', (
      tester,
    ) async {
      await tester.pumpWidget(
        rtl(
          const AppPanel(
            children: [
              SizedBox(height: 40),
              SizedBox(height: 40),
              SizedBox(height: 40),
            ],
          ),
        ),
      );

      final rules = find.byType(Hairline);
      expect(rules, findsNWidgets(2));
      for (final element in rules.evaluate()) {
        // A Hairline has no intrinsic width. Under a Column's default
        // centre alignment it collapsed to zero and every rule in Settings
        // vanished without a single error.
        expect(
          element.size!.width,
          greaterThan(200),
          reason: 'the rule between rows laid out with no width',
        );
      }
    });
  });

  group('TagChip', () {
    testWidgets('ellipsizes a long place name instead of overflowing', (
      tester,
    ) async {
      final overflows = await overflowsWhile(() async {
        await tester.pumpWidget(
          rtl(
            const Align(
              child: TagChip(
                'مدينة ذات اسم طويل جدًا لا يتسع له السطر، ولاية بعيدة',
                icon: SizedBox(width: 13, height: 13),
              ),
            ),
            width: 200,
            scale: 1.3,
          ),
        );
      });
      expect(overflows, isEmpty);
    });
  });

  // Both directions are real. `MaterialApp` declares [ar, en]: an
  // English-language device resolves to `en` and lays the chrome out LTR,
  // while every other device falls back to `ar` and gets RTL.
  for (final locale in const [Locale('ar'), Locale('en')]) {
    group('screens on a 320dp phone at 1.3x text (${locale.languageCode})', () {
      Future<void> pumpApp(
        WidgetTester tester, {
        Widget home = const MainScreen(),
        PrayerTimesNotifier Function()? notifier,
        Map<String, Object> prefs = const {},
      }) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        SharedPreferences.setMockInitialValues({
          // Long on purpose — the header and the Home tag both have to cope.
          'city_name': 'قسنطينة الجديدة علي منجلي',
          'country_name': 'الجزائر',
          'cached_hijri_date': '27 جمادى الآخرة 1448',
          ...prefs,
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              prayerTimesProvider.overrideWith(
                (ref) => notifier?.call() ?? _FixedTimes(),
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: const [Locale('ar'), Locale('en')],
              locale: locale,
              theme: ThemeData(fontFamily: 'cairo'),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 640),
                  padding: EdgeInsets.only(top: 24, bottom: 16),
                  textScaler: TextScaler.linear(1.3),
                ),
                child: home,
              ),
            ),
          ),
        );
        // pump, never pumpAndSettle: the clock, the countdown and the
        // next-prayer glow never settle.
        await tester.pump(const Duration(milliseconds: 400));
      }

      Future<void> tearDownApp(WidgetTester tester) async {
        // Disposes the once-a-second timers before the test ends.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      }

      testWidgets('Home lays out without overflow', (tester) async {
        final overflows = await overflowsWhile(() async {
          await pumpApp(tester);
          await tester.pump(const Duration(seconds: 1));
        });
        expect(overflows, isEmpty);
        await tearDownApp(tester);
      });

      testWidgets('the prayer list lays out without overflow', (tester) async {
        final overflows = await overflowsWhile(() async {
          await pumpApp(tester);
          await tester.tap(find.bySemanticsLabel('المواقيت'));
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pump(const Duration(seconds: 1));
        });
        expect(overflows, isEmpty);
        // The date tag keeps Western digits under the Arabic locale too.
        // `DateFormat('d', 'ar')` switches to Arabic-Indic ones there, which
        // no other number in the app uses.
        final today = DateTime.now().day;
        expect(find.textContaining(' $today '), findsOneWidget);
        // All five rows are there, numbered in order.
        for (final number in ['1', '2', '3', '4', '5']) {
          expect(find.text(number), findsOneWidget);
        }
        await tearDownApp(tester);
      });

      testWidgets('the prayer list skeleton fits a 640dp-tall screen', (
        tester,
      ) async {
        // The real list scrolls; the skeleton was a bare Column, and once the
        // date tags and the ruled heading were added above the rows it ran
        // 22px past the bottom of a short phone.
        final overflows = await overflowsWhile(() async {
          await pumpApp(
            tester,
            home: const PrayerTimeScreen(),
            notifier: _StillLoading.new,
          );
        });
        expect(overflows, isEmpty);
        await tearDownApp(tester);
      });

      testWidgets('Settings lays out without overflow', (tester) async {
        final overflows = await overflowsWhile(() async {
          await pumpApp(tester);
          await tester.tap(find.bySemanticsLabel('الإعدادات').first);
          await tester.pump(const Duration(milliseconds: 500));
        });
        expect(overflows, isEmpty);
        expect(find.byType(PillHeading), findsNWidgets(4));
        await tearDownApp(tester);
      });

      testWidgets('the Adhkar tab lays out without overflow', (tester) async {
        final overflows = await overflowsWhile(() async {
          await pumpApp(tester);
          await tester.tap(find.bySemanticsLabel('الأذكار').first);
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pump(const Duration(milliseconds: 500));
        });
        expect(overflows, isEmpty);
        expect(find.text('أذكار الصباح'), findsWidgets);
        expect(find.text('المسبحة'), findsOneWidget);
        await tearDownApp(tester);
      });

      testWidgets('the reader counts, then moves on by itself', (tester) async {
        final overflows = await overflowsWhile(() async {
          await pumpApp(
            tester,
            home: const AdhkarReaderScreen(category: AdhkarCategory.morning),
          );
          await tester.pump(const Duration(milliseconds: 500));
        });
        expect(overflows, isEmpty);
        expect(find.textContaining('الذكر 1 من'), findsOneWidget);

        // Ayat al-Kursi is said once: one tap completes it…
        await tester.tap(find.bySemanticsLabel(RegExp('عُدّ مرة')));
        await tester.pump();
        // …and after a beat the reader is on the second dhikr.
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.textContaining('الذكر 2 من'), findsOneWidget);
        await tearDownApp(tester);
      });

      testWidgets('a category finished today opens on its completion', (
        tester,
      ) async {
        final sections = AdhkarRepository.parse(
          File(AdhkarRepository.assetPath).readAsStringSync(),
        );
        final waking = sections[AdhkarCategory.waking]!;
        final day = AdhkarProgress.dayKey(DateTime.now());
        final overflows = await overflowsWhile(() async {
          await pumpApp(
            tester,
            home: const AdhkarReaderScreen(category: AdhkarCategory.waking),
            prefs: {
              AdhkarProgress.key: jsonEncode({
                'day': day,
                'sessions': {
                  'waking': [for (final d in waking.items) d.count],
                },
              }),
            },
          );
          await tester.pump(const Duration(milliseconds: 500));
        });
        expect(overflows, isEmpty);
        expect(find.text('تقبّل الله منك'), findsOneWidget);
        await tearDownApp(tester);
      });

      testWidgets('the tasbih lays out and counts', (tester) async {
        final overflows = await overflowsWhile(() async {
          await pumpApp(tester, home: const TasbihScreen());
          await tester.pump(const Duration(milliseconds: 300));
        });
        expect(overflows, isEmpty);
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.bySemanticsLabel(RegExp('اضغط للعدّ')));
          await tester.pump();
        }
        expect(find.text('3'), findsWidgets);
        await tearDownApp(tester);
      });
    });
  }
}

/// Never resolves, so the screen stays on its loading skeleton.
class _StillLoading extends PrayerTimesNotifier {
  _StillLoading() : super(LocationController(), const PrayerCalculator());

  @override
  Future<void> fetchPrayerTimes({double? lat, double? lng}) async {}

  @override
  void scheduleNextDayRefresh() {}
}

/// Fixed, already-resolved prayer times — no location lookup, no timers.
class _FixedTimes extends PrayerTimesNotifier {
  _FixedTimes() : super(LocationController(), const PrayerCalculator()) {
    final now = DateTime.now();
    DateTime at(int h, int m) => DateTime(now.year, now.month, now.day, h, m);
    state = AsyncValue.data(
      PrayerTimeModel(
        fajer: at(5, 42),
        dhuhr: at(12, 35),
        asr: at(15, 14),
        maghrib: at(17, 38),
        isha: at(18, 59),
        dateOnHijri: '27 جمادى الآخرة 1448',
      ),
    );
  }

  @override
  Future<void> fetchPrayerTimes({double? lat, double? lng}) async {}

  @override
  void scheduleNextDayRefresh() {}
}
