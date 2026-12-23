import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sample_apps/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const channel = MethodChannel('FLUTTER_SPARSA_PLATFORM_CHANNEL');

  Future<void> submit(WidgetTester tester, String button) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.byTooltip('FIDO'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'https://fido.test');
    await tester.enterText(find.byType(TextField).last, 'alice');
    await tester.tap(find.text(button));
    await tester.pumpAndSettle();
  }

  void mockChannel(
    WidgetTester tester,
    Future<Object?> Function(MethodCall call) handler,
  ) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      handler,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
  }

  testWidgets('register sends the arguments Android expects', (tester) async {
    MethodCall? received;
    mockChannel(tester, (call) async {
      received = call;
      return '{"ok":true,"accessJwt":"t","deviceID":"d",'
          '"userVerified":true,"alreadyRegistered":false}';
    });

    await submit(tester, 'Register');

    expect(received!.method, 'PLATFORM_CHANNEL_FIDO_REG');
    expect(received!.arguments, {
      'FIDO_IN_PARAM_SERVER_URL': 'https://fido.test',
      'DIX_USER_DIGITAL_ADDRESS': 'alice',
    });
    expect(find.text('Registered alice.'), findsOneWidget);
  });

  testWidgets('shows the error code when the ceremony fails', (tester) async {
    mockChannel(
      tester,
      (call) async =>
          throw PlatformException(code: 'BIOMETRIC_LOCKOUT', message: 'locked'),
    );

    await submit(tester, 'Authenticate');

    expect(find.text('Failed (BIOMETRIC_LOCKOUT): locked'), findsOneWidget);
  });
}
