import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/theme/app_theme.dart';
import 'package:money_manager/theme/design_system.dart';
import 'package:money_manager/widgets/design_system/money_components.dart';
import 'package:money_manager/widgets/design_system/money_patterns.dart';

void main() {
  setUpAll(() async {
    if (Platform.environment['MONEY_COMPONENT_CAPTURE_DIR'] == null) return;
    for (final entry in {
      'DM Sans': 'assets/fonts/DM-Sans-Variable.ttf',
      'Manrope': 'assets/fonts/Manrope-Variable.ttf',
      'MaterialIcons':
          '/workspace/work/sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    }.entries) {
      final bytes = await File(entry.value).readAsBytes();
      await (FontLoader(entry.key)
            ..addFont(Future.value(ByteData.sublistView(bytes))))
          .load();
    }
  });

  Future<void> showComponents(
    WidgetTester tester, {
    required bool dark,
    double scale = 1,
    bool reducedMotion = false,
    GlobalKey? boundary,
  }) async {
    tester.view.physicalSize = const Size(390, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 850),
          textScaler: TextScaler.linear(scale),
          disableAnimations: reducedMotion,
        ),
        child: RepaintBoundary(
          key: boundary,
          child: Scaffold(
            body: SafeArea(
              child:
                  ListView(padding: const EdgeInsets.all(16), children: const [
                MoneySectionHeader('Money Manager 2.0'),
                SizedBox(height: 16),
                MoneyMetric(
                  label: 'Active net worth',
                  value: '₹8,42,650.75',
                  detail: 'Active non-credit-card accounts',
                  icon: Icons.account_balance_wallet_outlined,
                ),
                SizedBox(height: 16),
                MoneyChartFrame(
                  title: 'Financial trajectory',
                  description: 'Existing data appears here',
                  child: SizedBox(
                      height: 75, child: Center(child: Text('Chart region'))),
                ),
                SizedBox(height: 16),
                MoneySectionHeader('HSBC credit card'),
                SizedBox(height: 12),
                MoneyAmount('₹90,344.01'),
                SizedBox(height: 12),
                MoneyUtilizationBar(
                  billedFraction: .5437,
                  unbilledFraction: .342,
                  availableFraction: .1143,
                  label:
                      'Billed 54.37%, unbilled 34.20%, available credit 11.43%',
                ),
                SizedBox(height: 16),
                MoneyChatBubble(message: 'How much did I spend?', isUser: true),
                SizedBox(height: 8),
                MoneyChatBubble(
                    message: 'Your existing response appears here.',
                    isUser: false),
                SizedBox(height: 16),
                MoneyStatePanel(
                  icon: Icons.info_outline,
                  title: 'No reports yet',
                  message: 'Generate a report for the selected month.',
                ),
              ]),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('light and dark semantic tokens and amount labels',
      (tester) async {
    for (final dark in [false, true]) {
      await showComponents(tester, dark: dark);
      final context = tester.element(find.byType(MoneyAmount).first);
      final tokens = MoneyDesignTokens.of(context);
      expect(tokens.primaryText,
          dark ? const Color(0xFFF5F5F7) : const Color(0xFF17191F));
      expect(find.text('₹8,42,650.75'), findsOneWidget);
      expect(
          find.bySemanticsLabel(
              'Billed 54.37%, unbilled 34.20%, available credit 11.43%'),
          findsOneWidget);
    }
  });

  testWidgets('long amounts wrap at 320 width with 200 percent text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: const MediaQuery(
        data: MediaQueryData(
            size: Size(320, 700), textScaler: TextScaler.linear(2)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: MoneyAmount('₹12,34,56,78,901.23'),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('₹12,34,56,78,901.23'), findsOneWidget);
  });

  testWidgets('reduced motion resolves duration to zero', (tester) async {
    await showComponents(tester, dark: true, reducedMotion: true);
    final context = tester.element(find.byType(MoneyAmount).first);
    expect(MoneyMotion.effective(context, MoneyMotion.card), Duration.zero);
  });

  testWidgets('new state transitions honor reduced motion', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child:
            MoneyStateTransition(child: Text('Ready', key: ValueKey('ready'))),
      ),
    ));
    expect(
        tester.widget<AnimatedSwitcher>(find.byType(AnimatedSwitcher)).duration,
        Duration.zero);
  });

  testWidgets('calendar uses an accessible list at narrow width',
      (tester) async {
    var selected = 0;
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: MoneyCalendarPicker(
            days: 28,
            leadingWeekdays: 0,
            selectedDay: 1,
            onSelect: (day) => selected = day,
          ),
        ),
      ),
    ));
    expect(find.byType(GridView), findsNothing);
    await tester.tap(find.text('Day 2'));
    expect(selected, 2);
  });

  testWidgets('zero utilization remains visible and accessible',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: const Scaffold(
        body: MoneyUtilizationBar(
          billedFraction: 0,
          unbilledFraction: 0,
          availableFraction: 0,
          label: 'No credit utilization',
        ),
      ),
    ));
    expect(find.bySemanticsLabel('No credit utilization'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('billing summary keeps all figures and payment callback',
      (tester) async {
    var payments = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
          body: SingleChildScrollView(
              child: MoneyBillingSummary(
        name: 'HSBC',
        outstanding: '₹90,344.01',
        billed: '₹55,461.00',
        unbilled: '₹34,883.01',
        available: '₹11,655.99',
        creditLimit: '₹1,02,000.00',
        statementCycle: 'Statement day 21',
        dueLabel: 'Due December 5',
        utilization: const MoneyUtilizationBar(
          billedFraction: .5437,
          unbilledFraction: .342,
          availableFraction: .1143,
          label: 'Billed 54.37%, unbilled 34.20%, available 11.43%',
        ),
        onPay: () => payments++,
      ))),
    ));
    for (final figure in [
      '₹90,344.01',
      '₹55,461.00',
      '₹34,883.01',
      '₹11,655.99',
      '₹1,02,000.00'
    ]) {
      expect(find.text(figure), findsOneWidget);
    }
    await tester.ensureVisible(find.text('Pay card'));
    await tester.tap(find.text('Pay card'));
    expect(payments, 1);
  });

  testWidgets('component sheet capture', (tester) async {
    final folder = Platform.environment['MONEY_COMPONENT_CAPTURE_DIR'];
    if (folder == null) return;
    for (final dark in [false, true]) {
      final boundary = GlobalKey();
      await showComponents(tester, dark: dark, boundary: boundary);
      await tester.runAsync(() async {
        final render = boundary.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: 2);
        try {
          final bytes =
              (await image.toByteData(format: ui.ImageByteFormat.png))!;
          await File('$folder/components-${dark ? 'dark' : 'light'}.png')
              .writeAsBytes(bytes.buffer
                  .asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
        } finally {
          image.dispose();
        }
      });
    }
  });
}
