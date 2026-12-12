import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'convert_controller.dart';
import 'currency_catalog.dart';
import 'currency_flag.dart';

class ConvertPage extends StatefulWidget {
  const ConvertPage({super.key, required this.controller});

  final ConvertController controller;

  @override
  State<ConvertPage> createState() => _ConvertPageState();
}

class _ConvertPageState extends State<ConvertPage> {
  final Map<String, TextEditingController> _fields = {};
  final Map<String, FocusNode> _focus = {};

  ConvertController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.addListener(_onController);
  }

  @override
  void dispose() {
    c.removeListener(_onController);
    for (final f in _fields.values) {
      f.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    for (final code in c.currencies) {
      final field = _ensureField(code);
      if (c.editingCode == code) continue;
      final formatted = c.formatAmount(c.amounts[code] ?? 0);
      if (field.text != formatted) {
        field.value = TextEditingValue(
          text: formatted,
          selection: TextSelection.collapsed(offset: formatted.length),
        );
      }
    }
    setState(() {});
  }

  TextEditingController _ensureField(String code) {
    return _fields.putIfAbsent(code, () {
      final amount = c.amounts[code] ?? 0;
      return TextEditingController(text: c.formatAmount(amount));
    });
  }

  void _dropField(String code) {
    _fields.remove(code)?.dispose();
    _focus.remove(code)?.dispose();
  }

  /// Leave-behind shown while a row is swiped toward [alignment].
  Widget _removeBackdrop(ThemeData theme, AlignmentDirectional alignment) {
    final color = theme.colorScheme.errorContainer;
    final iconColor = theme.colorScheme.onErrorContainer;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Align(
          alignment: alignment,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 20, end: 20),
            child: ExcludeSemantics(
              child: Icon(Icons.delete_outline, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }

  Widget _countryLine(ThemeData theme, String code) {
    final line = currencyCountryLine(code);
    if (line.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(44, 0, 8, 4),
      child: Text(
        line,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  FocusNode _ensureFocus(String code) {
    return _focus.putIfAbsent(code, () {
      final node = FocusNode();
      node.addListener(() {
        if (!node.hasFocus) return;
        if (c.editingCode != code) c.setEditing(code);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!node.hasFocus) return;
          final field = _fields[code];
          if (field == null || field.text.isEmpty) return;
          field.selection = TextSelection(
            baseOffset: 0,
            extentOffset: field.text.length,
          );
        });
      });
      return node;
    });
  }

  Future<void> _pickCurrency() async {
    final snap = c.snapshot;
    if (snap == null) return;
    final sourceCodes = snap.rates.keys.toList()..sort();
    final shown = c.currencies.toSet();
    final notYetAdded = [
      for (final code in sourceCodes)
        if (!shown.contains(code)) code,
    ];

    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) {
        var query = '';
        final media = MediaQuery.sizeOf(ctx);
        final dialogWidth = (media.width - 48).clamp(280.0, 400.0);
        final dialogHeight = (media.height * 0.55).clamp(280.0, 480.0);
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            final searching = query.trim().isNotEmpty;
            final pool = searching ? sourceCodes : notYetAdded;
            final filtered = pool
                .where((k) => currencyMatchesQuery(k, query))
                .toList();
            return AlertDialog(
              title: const Text('Add currency'),
              content: SizedBox(
                width: dialogWidth,
                height: dialogHeight,
                child: Column(
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        hintText: 'Code, name, or country',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (v) => setLocal(() => query = v),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Text(
                                !searching && notYetAdded.isEmpty
                                    ? 'No more currencies from this source.\nAdd a custom rate instead.'
                                    : 'No matches',
                                textAlign: TextAlign.center,
                                style: Theme.of(ctx).textTheme.bodyMedium,
                              ),
                            )
                          : ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (_, i) {
                                final code = filtered[i];
                                final custom = c.isCustom(code);
                                final alreadyAdded = shown.contains(code);
                                final detail = currencyPickerSubtitle(
                                  code,
                                  query,
                                );
                                final String? subtitle;
                                if (alreadyAdded && detail.isEmpty) {
                                  subtitle = 'Already added';
                                } else if (alreadyAdded) {
                                  subtitle = 'Already added · $detail';
                                } else if (custom && detail.isEmpty) {
                                  subtitle = 'Custom rate';
                                } else if (custom) {
                                  subtitle = 'Custom rate · $detail';
                                } else if (detail.isNotEmpty) {
                                  subtitle = detail;
                                } else {
                                  subtitle = null;
                                }
                                return ListTile(
                                  enabled: !alreadyAdded,
                                  title: Text(currencyLabel(code)),
                                  subtitle: subtitle == null
                                      ? null
                                      : Text(
                                          subtitle,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                  onTap: () => Navigator.pop(ctx, code),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _addCustomCurrency();
                  },
                  child: const Text('Custom…'),
                ),
              ],
            );
          },
        );
      },
    );
    if (chosen != null) c.addCurrency(chosen);
  }

  Future<void> _addCustomCurrency({String? existingCode}) async {
    final codeCtrl = TextEditingController(text: existingCode ?? '');
    final rateCtrl = TextEditingController(
      text: existingCode != null
          ? (c.customRates[existingCode]?.toString() ?? '')
          : '',
    );
    final base = c.snapshot?.base ?? 'EUR';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(existingCode == null ? 'Custom currency' : 'Edit rate'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: codeCtrl,
                enabled: existingCode == null,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Code',
                  hintText: 'e.g. BTC or POINTS',
                  border: OutlineInputBorder(),
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z]')),
                  LengthLimitingTextInputFormatter(8),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: rateCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Units per 1 $base',
                  helperText: 'How many units of this currency equal one $base',
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    final rate = double.tryParse(rateCtrl.text.trim().replaceAll(',', '.'));
    try {
      await c.addCustomCurrency(codeCtrl.text, rate ?? 0);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved ${codeCtrl.text.toUpperCase()}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ConvertController.humanizeError(e))),
        );
      }
    } finally {
      codeCtrl.dispose();
      rateCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('fxrows'),
        actions: [
          IconButton(
            tooltip: 'Refresh rates',
            onPressed: c.loading ? null : () => c.refreshRates(force: true),
            icon: c.loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => Navigator.of(context).pushNamed('/settings'),
            icon: const Icon(Icons.settings),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _pickCurrency,
        tooltip: 'Add currency',
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          if (c.errorMessage != null)
            MaterialBanner(
              content: Text(c.errorMessage!),
              leading: Icon(
                Icons.warning_amber,
                color: theme.colorScheme.error,
              ),
              actions: [
                TextButton(
                  onPressed: c.clearError,
                  child: const Text('Dismiss'),
                ),
                TextButton(
                  onPressed: () => c.refreshRates(force: true),
                  child: const Text('Retry'),
                ),
              ],
            ),
          Expanded(
            child: ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
              buildDefaultDragHandles: false,
              itemCount: c.currencies.length,
              proxyDecorator: (child, index, animation) {
                if (reduceMotion) return child;
                return AnimatedBuilder(
                  animation: animation,
                  builder: (context, child) {
                    final t = Curves.easeOut.transform(animation.value);
                    return Material(
                      elevation: 1 + t,
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      child: child,
                    );
                  },
                  child: child,
                );
              },
              onReorderItem: (oldIndex, newIndex) {
                HapticFeedback.selectionClick();
                c.reorderCurrencies(oldIndex, newIndex);
              },
              itemBuilder: (context, index) {
                final code = c.currencies[index];
                final field = _ensureField(code);
                final focus = _ensureFocus(code);
                final flag = currencyFlag(code);
                final active = c.editingCode == code;
                final fill = theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: active ? 0.85 : 0.45);
                final row = Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AnimatedContainer(
                    duration: Duration(milliseconds: reduceMotion ? 0 : 180),
                    curve: Curves.easeOut,
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: active
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outlineVariant.withValues(
                                alpha: 0.5,
                              ),
                        width: active ? 1.5 : 1,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              ReorderableDragStartListener(
                                index: index,
                                child: Semantics(
                                  label: 'Reorder $code',
                                  button: true,
                                  child: SizedBox(
                                    width: 44,
                                    height: 44,
                                    child: Icon(
                                      Icons.drag_handle,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 88,
                                child: Semantics(
                                  label: 'Currency $code',
                                  child: Row(
                                    children: [
                                      if (flag.isNotEmpty) ...[
                                        ExcludeSemantics(
                                          child: Text(
                                            flag,
                                            style: const TextStyle(
                                              fontSize: 22,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      Flexible(
                                        child: Text(
                                          code,
                                          style: theme.textTheme.titleMedium,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Semantics(
                                  label: '$code amount',
                                  textField: true,
                                  child: TextField(
                                    controller: field,
                                    focusNode: focus,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                          signed: true,
                                        ),
                                    inputFormatters: [
                                      FilteringTextInputFormatter.allow(
                                        RegExp(r'[0-9+\-*/().,\s]'),
                                      ),
                                    ],
                                    decoration: const InputDecoration(
                                      border: InputBorder.none,
                                      hintText: '0 or 100+50',
                                    ),
                                    style: theme.textTheme.headlineSmall,
                                    onTap: () {
                                      if (c.editingCode != code) {
                                        c.setEditing(code);
                                      }
                                      field.selection = TextSelection(
                                        baseOffset: 0,
                                        extentOffset: field.text.length,
                                      );
                                    },
                                    onChanged: (raw) => c.liveAmount(code, raw),
                                    onEditingComplete: () {
                                      c.commitAmount(code, field.text);
                                      c.setEditing(null);
                                      focus.unfocus();
                                    },
                                    onSubmitted: (raw) {
                                      c.commitAmount(code, raw);
                                      c.setEditing(null);
                                    },
                                  ),
                                ),
                              ),
                              if (c.isCustom(code))
                                IconButton(
                                  tooltip: 'Edit custom rate',
                                  onPressed: () =>
                                      _addCustomCurrency(existingCode: code),
                                  icon: const Icon(Icons.edit_outlined),
                                ),
                            ],
                          ),
                          if (c.showCurrencyCountries)
                            _countryLine(theme, code),
                        ],
                      ),
                    ),
                  ),
                );
                if (c.currencies.length <= 2) {
                  return KeyedSubtree(key: ValueKey(code), child: row);
                }
                return Dismissible(
                  key: ValueKey(code),
                  direction: DismissDirection.horizontal,
                  resizeDuration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 300),
                  movementDuration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  confirmDismiss: (_) async => c.currencies.length > 2,
                  onDismissed: (_) {
                    c.removeCurrency(code);
                    _dropField(code);
                  },
                  background: _removeBackdrop(
                    theme,
                    AlignmentDirectional.centerStart,
                  ),
                  secondaryBackground: _removeBackdrop(
                    theme,
                    AlignmentDirectional.centerEnd,
                  ),
                  child: row,
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 72, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (c.statusMessage != null)
                    Text(
                      c.statusMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: c.usingFallbackRates
                            ? theme.colorScheme.error
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: c.usingFallbackRates
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
