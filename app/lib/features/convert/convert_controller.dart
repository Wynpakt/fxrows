import 'package:flutter/foundation.dart';

import '../../data/rates/rate_snapshot.dart';
import '../../data/rates/rates_provider.dart';
import '../../data/rates/rates_repository.dart';
import '../settings/app_settings.dart';
import 'currency_catalog.dart';
import 'expression.dart';

class ConvertController extends ChangeNotifier {
  ConvertController({RatesRepository? repository, AppSettings? settings})
    : _repository = repository ?? RatesRepository(),
      _settings = settings ?? AppSettings();

  final RatesRepository _repository;
  final AppSettings _settings;

  RateSnapshot? snapshot;
  Map<String, double> customRates = {};
  List<String> currencies = List.of(AppSettings.defaultCurrencies);
  final Map<String, double> amounts = {};
  String? editingCode;
  String? statusMessage;
  String? errorMessage;
  bool loading = false;

  /// True when showing [RateSnapshot.dummy] after a failed fetch with no cache.
  bool usingFallbackRates = false;
  RatesProviderId providerId = RatesProviderId.frankfurter;

  /// Country names under each currency row. Off until turned on in Settings.
  bool showCurrencyCountries = false;

  /// ISO country of the current mobile network, once read.
  String? _networkCountryIso;

  /// User removed the currency for [_networkCountryIso]; do not put it back.
  bool _networkCurrencySuppressed = false;

  bool isCustom(String code) => customRates.containsKey(code.toUpperCase());

  void clearError() {
    if (errorMessage == null) return;
    errorMessage = null;
    notifyListeners();
  }

  static String humanizeError(Object e) {
    if (e is RatesException) return e.message;
    final s = e.toString();
    if (s.startsWith('Exception: ')) return s.substring(11);
    if (s.startsWith('ArgumentError: ')) return s.substring(15);
    return 'Something went wrong. Try again.';
  }

  Future<void> init() async {
    currencies = await _settings.visibleCurrencies();
    providerId = await _settings.providerId();
    customRates = await _settings.customRates();
    showCurrencyCountries = await _settings.showCurrencyCountries();
    for (final c in currencies) {
      amounts.putIfAbsent(c, () => c == currencies.first ? 100 : 0);
    }

    // Offline-first: paint from disk cache. Caller starts network refresh
    // after the UI is ready so cold start is not blocked on HTTP.
    final cached = await _repository.loadCached(providerId);
    if (cached != null) {
      _applySnapshot(cached);
      notifyListeners();
    }
  }

  /// [force] true = manual refresh (bypass smart/throttle policy).
  Future<void> refreshRates({bool force = false}) async {
    loading = true;
    errorMessage = null;
    notifyListeners();
    try {
      providerId = await _settings.providerId();
      customRates = await _settings.customRates();
      final eraKey = await _settings.exchangeRateApiKey();
      final oerId = await _settings.openExchangeRatesAppId();
      final next = await _repository.fetch(
        providerId: providerId,
        exchangeRateApiKey: eraKey,
        openExchangeRatesAppId: oerId,
        forceRefresh: force,
      );
      _applySnapshot(next);
    } catch (e) {
      errorMessage = humanizeError(e);
      // Keep UI usable with last snapshot or dummy + customs.
      customRates = await _settings.customRates();
      snapshot ??= RateSnapshot.dummy().mergedWith(customRates);
      usingFallbackRates = snapshot!.source == 'dummy';
      statusMessage = ratesStatusLine(
        source: snapshot!.source,
        asOf: snapshot!.asOf,
        fetchedAt: snapshot!.fetchedAt,
        offlineFallback: usingFallbackRates,
      );
      if (amounts.values.every((v) => v == 0) && currencies.isNotEmpty) {
        _recomputeFrom(currencies.first, 100);
      }
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void _applySnapshot(RateSnapshot next) {
    final merged = next.mergedWith(customRates);
    snapshot = merged;
    currencies = [
      for (final c in currencies)
        if (merged.rates.containsKey(c)) c,
    ];
    if (currencies.isEmpty) {
      currencies = [
        for (final c in AppSettings.defaultCurrencies)
          if (merged.rates.containsKey(c)) c,
      ];
      if (currencies.isEmpty) {
        currencies = merged.rates.keys.take(5).toList();
      }
    }
    final pivot = currencies.first;
    final pivotAmount = amounts[pivot] ?? 100;
    _recomputeFrom(pivot, pivotAmount);
    usingFallbackRates = false;
    statusMessage = ratesStatusLine(
      source: next.source,
      asOf: next.asOf,
      fetchedAt: next.fetchedAt,
    );
    _ensureNetworkCurrency();
  }

  Future<void> reloadShowCurrencyCountries() async {
    showCurrencyCountries = await _settings.showCurrencyCountries();
    notifyListeners();
  }

  /// Show the currency for the registered mobile-network country.
  ///
  /// [iso] is an ISO 3166-1 alpha-2 code from the cellular radio (MCC), not
  /// GPS. A currency the user already removed stays hidden until the network
  /// country changes. No-op when the code is unknown or the rate source does
  /// not list that currency.
  Future<void> applyNetworkCountry(String? iso) async {
    final country = normalizeCountryIso(iso);
    _networkCountryIso = country;
    if (country == null) return;
    final previous = await _settings.networkCountryIso();
    if (previous != country) {
      _networkCurrencySuppressed = false;
      await _settings.setNetworkCountryIso(country);
      await _settings.setNetworkCurrencySuppressed(false);
    } else {
      _networkCurrencySuppressed = await _settings.networkCurrencySuppressed();
    }
    _ensureNetworkCurrency();
  }

  void _ensureNetworkCurrency() {
    if (_networkCurrencySuppressed) return;
    final country = _networkCountryIso;
    if (country == null) return;
    final currency = currencyForCountry(country);
    if (currency == null || currencies.contains(currency)) return;
    _insertCurrency(currency, index: currencies.isEmpty ? 0 : 1);
  }

  void addCurrency(String code) {
    _insertCurrency(code, index: currencies.length);
  }

  void _insertCurrency(String code, {required int index}) {
    final c = code.toUpperCase();
    final snap = snapshot;
    if (snap == null || !snap.rates.containsKey(c)) return;
    if (currencies.contains(c)) return;
    final pivot = currencies.isEmpty ? c : currencies.first;
    final pivotAmount = amounts[pivot] ?? (pivot == c ? 100 : 0);
    final next = List<String>.of(currencies);
    next.insert(index.clamp(0, next.length), c);
    currencies = next;
    amounts[c] = pivot == c
        ? pivotAmount
        : snap.convert(amount: pivotAmount, from: pivot, to: c);
    _settings.setVisibleCurrencies(currencies);
    notifyListeners();
  }

  /// Persist a manual rate (units of [code] per 1 snapshot base) and show it.
  Future<void> addCustomCurrency(String code, double ratePerBase) async {
    final c = code.toUpperCase().trim();
    if (!RegExp(r'^[A-Z]{3,8}$').hasMatch(c)) {
      throw ArgumentError('Currency code must be 3-8 letters');
    }
    if (ratePerBase <= 0) {
      throw ArgumentError('Rate must be positive');
    }
    await _settings.upsertCustomRate(c, ratePerBase);
    customRates = await _settings.customRates();
    final base = snapshot;
    if (base != null) {
      snapshot = RateSnapshot(
        base: base.base,
        asOf: base.asOf,
        fetchedAt: base.fetchedAt,
        source: base.source,
        attribution: base.attribution,
        disclaimer: base.disclaimer,
        rates: {...base.rates, ...customRates},
      );
    } else {
      snapshot = RateSnapshot.dummy().mergedWith(customRates);
    }
    if (!currencies.contains(c)) {
      currencies = [...currencies, c];
      final snap = snapshot!;
      final pivot = currencies.first;
      amounts[c] = snap.convert(
        amount: amounts[pivot] ?? 0,
        from: pivot,
        to: c,
      );
      await _settings.setVisibleCurrencies(currencies);
    } else {
      final pivot = currencies.first;
      _recomputeFrom(pivot, amounts[pivot] ?? 0);
    }
    notifyListeners();
  }

  Future<void> updateCustomRate(String code, double ratePerBase) async {
    await addCustomCurrency(code, ratePerBase);
  }

  Future<void> deleteCustomCurrency(String code) async {
    final c = code.toUpperCase();
    await _settings.removeCustomRate(c);
    customRates = await _settings.customRates();
    if (currencies.contains(c) && currencies.length > 2) {
      currencies = [
        for (final x in currencies)
          if (x != c) x,
      ];
      amounts.remove(c);
      await _settings.setVisibleCurrencies(currencies);
    }
    await refreshRates(force: false);
  }

  /// Drops a row. The list update is synchronous; persistence finishes with
  /// the returned future. Removing the mobile-network currency suppresses it
  /// until that network country changes.
  Future<void> removeCurrency(String code) async {
    if (currencies.length <= 2) return;
    final removed = code.toUpperCase();
    currencies = [
      for (final c in currencies)
        if (c.toUpperCase() != removed) c,
    ];
    amounts.remove(code);
    amounts.remove(removed);
    final suppress =
        _networkCountryIso != null &&
        currencyForCountry(_networkCountryIso!) == removed;
    if (suppress) _networkCurrencySuppressed = true;
    notifyListeners();
    await _settings.setVisibleCurrencies(currencies);
    if (suppress) await _settings.setNetworkCurrencySuppressed(true);
  }

  /// Reorder visible currency rows. Does not recompute amounts.
  ///
  /// [newIndex] is the destination after removal (as passed by
  /// [ReorderableListView.onReorderItem]).
  void reorderCurrencies(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= currencies.length ||
        newIndex < 0 ||
        newIndex >= currencies.length ||
        oldIndex == newIndex) {
      return;
    }
    final next = List<String>.of(currencies);
    final code = next.removeAt(oldIndex);
    next.insert(newIndex, code);
    currencies = next;
    _settings.setVisibleCurrencies(currencies);
    notifyListeners();
  }

  void setEditing(String? code) {
    editingCode = code;
    notifyListeners();
  }

  /// Apply raw field text for [code]: evaluate expression if needed, then sync.
  void commitAmount(String code, String raw) {
    final value = tryEvaluateExpression(raw);
    if (value == null) {
      notifyListeners();
      return;
    }
    _recomputeFrom(code, value);
    notifyListeners();
  }

  /// Live sync while typing a plain number (no expression yet).
  void liveAmount(String code, String raw) {
    if (RegExp(r'[+\-*/()]').hasMatch(raw.replaceFirst(RegExp(r'^[+-]'), ''))) {
      return; // wait for commit when expression
    }
    final value = tryEvaluateExpression(raw);
    if (value == null) return;
    _recomputeFrom(code, value);
    notifyListeners();
  }

  void _recomputeFrom(String source, double amount) {
    final snap = snapshot;
    if (snap == null) return;
    amounts[source] = amount;
    for (final c in currencies) {
      if (c == source) continue;
      if (!snap.rates.containsKey(c)) continue;
      amounts[c] = snap.convert(amount: amount, from: source, to: c);
    }
  }

  String formatAmount(double v) {
    if (v == v.roundToDouble() && v.abs() < 1e12) {
      return v.toStringAsFixed(v.abs() >= 1000 ? 0 : 2);
    }
    if (v.abs() >= 1000) return v.toStringAsFixed(2);
    if (v.abs() >= 1) return v.toStringAsFixed(2);
    return v.toStringAsFixed(4);
  }
}

const _rateSourceHosts = <String, String>{
  'Frankfurter': 'frankfurter.dev',
  'ECB': 'ecb.europa.eu',
  'ExchangeRate-API': 'exchangerate-api.com',
  'Open Exchange Rates': 'openexchangerates.org',
};

/// One-line convert footer.
///
/// The date is the provider rate date when [asOf] starts with `YYYY-MM-DD`.
/// The clock is [fetchedAt] in local time: when this device stored the snapshot.
/// Central-bank feeds publish a date, not a time of day.
String ratesStatusLine({
  required String source,
  required String asOf,
  required DateTime fetchedAt,
  bool offlineFallback = false,
}) {
  if (offlineFallback) return 'Offline fallback rates (not live).';
  final host = _rateSourceHosts[source] ?? source;
  return 'Rates via $host as of ${_formatRateStamp(asOf, fetchedAt)}';
}

String _formatRateStamp(String asOf, DateTime fetchedAt) {
  final local = fetchedAt.toLocal();
  final clock =
      '${_two(local.hour)}:${_two(local.minute)}:${_two(local.second)}';
  final date = RegExp(r'^\d{4}-\d{2}-\d{2}').firstMatch(asOf.trim());
  if (date != null) return '${date.group(0)} $clock';
  return '${local.year.toString().padLeft(4, '0')}-'
      '${_two(local.month)}-${_two(local.day)} $clock';
}

String _two(int n) => n.toString().padLeft(2, '0');
