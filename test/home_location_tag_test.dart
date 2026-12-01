import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myadhan/controller/LocationController.dart';
import 'package:myadhan/model/PrayerTimeModel.dart';
import 'package:myadhan/providers/prayer_times_provider.dart';
import 'package:myadhan/services/prayer_calculator.dart';
import 'package:myadhan/view/adhan_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Home's city tag must follow a change of city.
///
/// It used to be read once, in initState. Picking a new city on the
/// prayer-times tab updated the times on Home but left the old name beside
/// them — Algiers' prayer times captioned "Mountain View" — until the app was
/// restarted.
void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  testWidgets('the city tag updates when a new schedule arrives', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      'city_name': 'مونتن فيو',
      'country_name': 'الولايات المتحدة',
    });
    final notifier = _Settable();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [prayerTimesProvider.overrideWith((ref) => notifier)],
        child: const MaterialApp(home: AdhanScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('مونتن فيو'), findsOneWidget);

    // What the prayer-times tab does when a city is picked: store its name,
    // then compute that city's times.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('city_name', 'الجزائر العاصمة');
    await prefs.setString('country_name', 'الجزائر');
    notifier.emit();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('الجزائر العاصمة'), findsOneWidget);
    expect(find.textContaining('مونتن فيو'), findsNothing);

    // Dispose the clock's and the countdown's once-a-second timers.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}

class _Settable extends PrayerTimesNotifier {
  _Settable() : super(LocationController(), const PrayerCalculator()) {
    emit();
  }

  /// Publishes a fresh schedule, as a completed fetch would.
  void emit() {
    final now = DateTime.now();
    DateTime at(int h, int m) => DateTime(now.year, now.month, now.day, h, m);
    state = AsyncValue.data(
      PrayerTimeModel(
        fajer: at(6, 11),
        dhuhr: at(12, 38),
        asr: at(15, 15),
        maghrib: at(17, 36),
        isha: at(19, 1),
        dateOnHijri: '21 جمادى الآخرة 1448',
      ),
    );
  }

  @override
  Future<void> fetchPrayerTimes({double? lat, double? lng}) async {}

  @override
  void scheduleNextDayRefresh() {}
}
