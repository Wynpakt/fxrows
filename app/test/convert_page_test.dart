import 'package:flutter_test/flutter_test.dart';
import 'package:fxrows/data/rates/rate_snapshot.dart';
import 'package:fxrows/data/rates/rates_provider.dart';
import 'package:fxrows/data/rates/rates_repository.dart';
import 'package:fxrows/features/convert/convert_controller.dart';
import 'package:fxrows/features/convert/convert_page.dart';
import 'package:fxrows/features/settings/app_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRepo extends RatesRepository {
  @override
  Future<RateSnapshot?> loadCached(RatesProviderId providerId) async => null;

  @override
  Future<RateSnapshot> fetch({
    required RatesProviderId providerId,
    String? exchangeRateApiKey,
    String? openExchangeRatesAppId,
    bool forceRefresh = false,
  }) async {
    return RateSnapshot.dummy();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<ConvertController> open() async {
    final controller = ConvertController(
      repository: _FakeRepo(),
      settings: AppSettings(secureMemory: {}),
    );
    await controller.init();
    await controller.refreshRates();
    return controller;
  }

  testWidgets('picker matches a currency name', (tester) async {
    final controller = await open();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ConvertPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    final dialog = find.byType(AlertDialog);
    final field = find.descendant(of: dialog, matching: find.byType(TextField));
    await tester.enterText(field, 'yen');
    await tester.pump();

    expect(
      find.descendant(of: dialog, matching: find.textContaining('JPY')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: dialog,
        matching: find.textContaining('Japanese yen'),
      ),
      findsOneWidget,
    );

    await tester.enterText(field, 'canada');
    await tester.pump();
    expect(
      find.descendant(of: dialog, matching: find.textContaining('JPY')),
      findsNothing,
    );
    expect(find.text('No matches'), findsOneWidget);

    await tester.enterText(field, 'germany');
    await tester.pump();
    expect(
      find.descendant(of: dialog, matching: find.textContaining('EUR')),
      findsOneWidget,
    );
    expect(find.textContaining('Already added'), findsOneWidget);
  });

  testWidgets('swipe removes a currency and there is no close button', (
    tester,
  ) async {
    final controller = await open();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ConvertPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.byType(Dismissible), findsWidgets);
    expect(controller.currencies, contains('GEL'));

    await tester.drag(find.text('GEL'), const Offset(-800, 0));
    await tester.pumpAndSettle();
    expect(controller.currencies, isNot(contains('GEL')));

    await tester.drag(find.text('CHF'), const Offset(800, 0));
    await tester.pumpAndSettle();
    expect(controller.currencies, isNot(contains('CHF')));
  });

  testWidgets('two currencies cannot be swiped away', (tester) async {
    SharedPreferences.setMockInitialValues({
      'visible_currencies': ['EUR', 'USD'],
    });
    final controller = await open();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ConvertPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(controller.currencies, ['EUR', 'USD']);
    expect(find.byType(Dismissible), findsNothing);
  });

  testWidgets('country names appear only when the setting is on', (
    tester,
  ) async {
    final controller = await open();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: ConvertPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Georgia'), findsNothing);
    expect(find.textContaining('Dummy rates'), findsNothing);
    expect(
      find.textContaining('Rates via dummy as of 2026-07-24 '),
      findsOneWidget,
    );

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('show_currency_countries', true);
    await controller.reloadShowCurrencyCountries();
    await tester.pump();

    expect(find.text('Georgia'), findsOneWidget);
    expect(find.text('Switzerland, Liechtenstein'), findsOneWidget);
  });
}
