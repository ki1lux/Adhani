import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myadhan/controller/LocationController.dart';

/// Prayer-time refreshes must never put the system location prompt on screen.
///
/// Play requires the in-app disclosure (LocationDisclosure) before the runtime
/// prompt, and only the flows that show it may ask. `determinePosition` runs on
/// every refresh — including the one fired when the app resumes, which is what
/// happens as the notification-permission dialog closes on first launch. It
/// used to request the permission itself, so on a fresh install the system
/// prompt could appear before the disclosure, and a user who had answered "not
/// now" was re-prompted on every resume.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('flutter.baseflow.com/geolocator');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// Answers like a device where the permission has not been granted, and
  /// records every call.
  List<String> mockDenied() {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'isLocationServiceEnabled' => true,
        'checkPermission' => 0, // LocationPermission.denied
        'requestPermission' => 2, // whileInUse — must never be reached
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    return calls;
  }

  test('a refresh checks the permission but never requests it', () async {
    final calls = mockDenied();

    await expectLater(
      LocationController().determinePosition(),
      throwsA(anything),
      reason: 'without the permission there is no position to return',
    );

    expect(calls, contains('checkPermission'));
    expect(
      calls,
      isNot(contains('requestPermission')),
      reason: 'the system prompt would appear without the disclosure',
    );
  });
}
