import 'package:flutter_test/flutter_test.dart';
import 'package:fxrows/features/convert/currency_catalog.dart';

void main() {
  group('currencyMatchesQuery', () {
    test('empty query matches every code', () {
      expect(currencyMatchesQuery('USD', ''), isTrue);
      expect(currencyMatchesQuery('EUR', '   '), isTrue);
      expect(currencyMatchesQuery('POINTS', ''), isTrue);
    });

    test('matches code, english name, and country', () {
      expect(currencyMatchesQuery('JPY', 'jpy'), isTrue);
      expect(currencyMatchesQuery('JPY', 'yen'), isTrue);
      expect(currencyMatchesQuery('JPY', 'japan'), isTrue);
      expect(currencyMatchesQuery('EUR', 'germany'), isTrue);
      expect(currencyMatchesQuery('EUR', 'euro'), isTrue);
      expect(currencyMatchesQuery('GEL', 'georgia'), isTrue);
      expect(currencyMatchesQuery('USD', 'usa'), isTrue);
      expect(currencyMatchesQuery('GBP', 'england'), isTrue);
    });

    test('short queries do not match inside unrelated words', () {
      expect(currencyMatchesQuery('AUD', 'us'), isFalse);
      expect(currencyMatchesQuery('USD', 'us'), isTrue);
      expect(currencyMatchesQuery('EUR', 'de'), isTrue);
      expect(currencyMatchesQuery('DKK', 'de'), isTrue);
    });

    test('unknown codes match only their own code', () {
      expect(currencyMatchesQuery('POINTS', 'points'), isTrue);
      expect(currencyMatchesQuery('POINTS', 'germany'), isFalse);
    });
  });

  group('currencyPickerSubtitle', () {
    test('shows the currency name', () {
      expect(currencyPickerSubtitle('JPY', ''), 'Japanese yen · Japan');
    });

    test('surfaces the country that matched', () {
      expect(currencyPickerSubtitle('EUR', 'germany'), contains('Germany'));
      expect(currencyPickerSubtitle('EUR', 'germany'), contains('Euro'));
    });
  });

  group('currencyForCountry', () {
    test('maps the mobile-network country to its currency', () {
      expect(currencyForCountry('DE'), 'EUR');
      expect(currencyForCountry('bg'), 'EUR');
      expect(currencyForCountry('JP'), 'JPY');
      expect(currencyForCountry('US'), 'USD');
      expect(currencyForCountry('GB'), 'GBP');
      expect(currencyForCountry('UK'), 'GBP');
      expect(currencyForCountry('CH'), 'CHF');
      expect(currencyForCountry('GE'), 'GEL');
      expect(currencyForCountry('SV'), 'USD');
    });

    test('rejects missing or blank codes', () {
      expect(currencyForCountry(null), isNull);
      expect(currencyForCountry(''), isNull);
      expect(currencyForCountry('--'), isNull);
      expect(currencyForCountry('ZZ'), isNull);
    });

    test('every mapped currency has a catalog entry', () {
      for (final code in countryCurrencyCodes.values) {
        expect(currencyCatalog.containsKey(code), isTrue, reason: code);
      }
    });
  });

  group('normalizeCountryIso', () {
    test('accepts a two-letter code', () {
      expect(normalizeCountryIso(' jp '), 'JP');
    });

    test('rejects placeholders', () {
      expect(normalizeCountryIso('--'), isNull);
      expect(normalizeCountryIso('j'), isNull);
      expect(normalizeCountryIso(null), isNull);
    });
  });
}
