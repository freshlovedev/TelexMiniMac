import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telexmini_ui/src/controller.dart';
import 'package:telexmini_ui/src/linux_setup_card.dart';

void main() {
  testWidgets('Linux onboarding requires consent and never changes input source',
      (tester) async {
    if (!Platform.isLinux) return;
    final controller = AppController()..englishUI = true;
    final calls = <String>[];
    const channel = MethodChannel('com.telexmini/control');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'linuxSetupStatus') {
        return <String, dynamic>{
          'canInstall': true,
          'installed': false,
          'backend': 'IBus',
          'ibusInstalled': false,
          'fcitxInstalled': false,
          'systemPackage': false,
        };
      }
      if (call.method == 'linuxInstallInput') {
        return <String, dynamic>{
          'canInstall': true,
          'installed': true,
          'backend': 'IBus',
          'ibusInstalled': true,
          'fcitxInstalled': true,
          'systemPackage': false,
        };
      }
      if (call.method == 'linuxOpenInputSettings') return null;
      if (call.method == 'linuxRestartFcitx5') return null;
      throw MissingPluginException();
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      controller.dispose();
    });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(
        child: LinuxSetupCard(controller: controller),
      )),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Linux input source setup'), findsOneWidget);
    expect(find.text('Install input engine'), findsOneWidget);
    expect(calls, ['linuxSetupStatus']);

    await tester.tap(find.text('Install input engine'));
    await tester.pumpAndSettle();
    expect(find.text('Set up TelexMini input source'), findsOneWidget);
    // Merely opening the confirmation dialog never executes the installer.
    expect(calls, ['linuxSetupStatus']);
    await tester.tap(find.text('Install for this user'));
    await tester.pumpAndSettle();
    expect(calls, ['linuxSetupStatus', 'linuxInstallInput']);
    expect(find.text('Engine installed'), findsOneWidget);
    expect(find.text('Open Input Sources'), findsOneWidget);
  });

  testWidgets('Fcitx5 session opens Fcitx5 Configuration, never GNOME Keyboard',
      (tester) async {
    if (!Platform.isLinux) return;
    final controller = AppController()..englishUI = true;
    const channel = MethodChannel('com.telexmini/control');
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'linuxSetupStatus') {
        return <String, dynamic>{
          'canInstall': true,
          'installed': true,
          'backend': 'Fcitx5',
          'ibusInstalled': true,
          'fcitxInstalled': true,
          'systemPackage': true,
          'systemPackageInstalled': true,
          'engineMatches': true,
        };
      }
      if (call.method == 'linuxOpenInputSettings') return null;
      if (call.method == 'linuxRestartFcitx5') return null;
      throw MissingPluginException();
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      controller.dispose();
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: LinuxSetupCard(controller: controller),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Input framework: Fcitx5'), findsOneWidget);
    expect(find.text('Running application: Ubuntu DEB'), findsOneWidget);
    expect(find.text('Open Fcitx5 Configuration'), findsOneWidget);
    expect(find.text('Open Input Sources'), findsNothing);
    await tester.tap(find.text('Open Fcitx5 Configuration'));
    await tester.pumpAndSettle();
    expect(calls, ['linuxSetupStatus', 'linuxOpenInputSettings']);
    await tester.tap(find.text('Restart Fcitx5'));
    await tester.pumpAndSettle();
    // Opening the confirmation dialog must not restart the framework.
    expect(calls, ['linuxSetupStatus', 'linuxOpenInputSettings']);
    await tester.tap(find.widgetWithText(FilledButton, 'Restart'));
    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(calls, contains('linuxRestartFcitx5'));
  });
}
