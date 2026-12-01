import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myadhan/controller/LocationController.dart';
import 'package:myadhan/model/PrayerTimeModel.dart';
import 'package:myadhan/providers/prayer_times_provider.dart';
import 'package:myadhan/services/prayer_calculator.dart';
import 'package:myadhan/view/PrayerTimeScreen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The city search must not query OpenStreetMap while the user types.
///
/// Nominatim's usage policy lists client-side autocomplete among the uses that
/// are "strictly forbidden and will get you banned". The dialog used to send a
/// request at every 400ms pause in typing; a ban would take city names away
/// from every install at once.
void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  testWidgets('typing sends nothing; searching sends one encoded request', (
    tester,
  ) async {
    final requests = <Uri>[];
    final previous = HttpOverrides.current;
    HttpOverrides.global = _Recording(requests);
    addTearDown(() => HttpOverrides.global = previous);

    SharedPreferences.setMockInitialValues({
      'city_name': 'الجزائر العاصمة',
      'country_name': 'الجزائر',
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [prayerTimesProvider.overrideWith((ref) => _Fixed())],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: PrayerTimeScreen(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('الجزائر العاصمة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Type a city, the way a person does: one character at a time, with
    // pauses well past the 400ms the old debounce waited for.
    const city = 'Tlemcen & Co';
    for (var i = 1; i <= city.length; i++) {
      await tester.enterText(find.byType(TextField), city.substring(0, i));
      await tester.pump(const Duration(milliseconds: 600));
    }
    expect(requests, isEmpty, reason: 'a request was sent while typing');

    await tester.tap(find.byTooltip('ابحث عن المدينة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(requests, hasLength(1));
    expect(requests.single.host, 'nominatim.openstreetmap.org');
    // Encoded as a query parameter — interpolated into the URL string, the
    // "&" used to cut the query short.
    expect(requests.single.queryParameters['q'], city);

    // Clean up the dialog, the toast and the countdown's timer.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
  });
}

class _Fixed extends PrayerTimesNotifier {
  _Fixed() : super(LocationController(), const PrayerCalculator()) {
    final now = DateTime.now();
    DateTime at(int h, int m) => DateTime(now.year, now.month, now.day, h, m);
    state = AsyncValue.data(
      PrayerTimeModel(
        fajer: at(5, 42),
        dhuhr: at(12, 35),
        asr: at(15, 14),
        maghrib: at(17, 38),
        isha: at(18, 59),
        dateOnHijri: '21 جمادى الآخرة 1448',
      ),
    );
  }

  @override
  Future<void> fetchPrayerTimes({double? lat, double? lng}) async {}

  @override
  void scheduleNextDayRefresh() {}
}

/// Records every URL the app tries to open, and fails it like a dead network.
class _Recording extends HttpOverrides {
  final List<Uri> requests;
  _Recording(this.requests);

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _RecordingClient(requests);
}

class _RecordingClient implements HttpClient {
  final List<Uri> requests;
  _RecordingClient(this.requests);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    requests.add(url);
    throw const SocketException('offline (test)');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
