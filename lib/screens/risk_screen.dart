import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/risk_core.dart';
import '../services/settings_store.dart';
import '../theme.dart';

/// Risk Management — rebuilt to the user's approved Stitch
/// design: stat cards, slider-based Position Sizing & Parameters
/// with a save bar, Emergency Circuit Breakers, plus the position
/// size calculator (real math from the risk core).
///
/// Every control writes to the same SettingsStore the rest of the
/// app enforces, clamped to the hard caps. The design's leverage
/// slider is NOT drawn — this product has no leverage setting;
/// "Max Open Concurrent Trades" becomes our real Max Trades / Day.
class RiskScreen extends StatefulWidget {
  const RiskScreen({super.key});

  @override
  State<RiskScreen> createState() => _RiskScreenState();
}

class _RiskScreenState extends State<RiskScreen> {
  final _settings = SettingsStore();
  final _risk = RiskCore();

  final _balanceCtrl = TextEditingController(text: '10000');
  final _entryCtrl = TextEditingController(text: '97600');
  final _slCtrl = TextEditingController(text: '96800');
  final _tpCtrl = TextEditingController(text: '99200');

  double _riskPct = 1.0;
  double _dailyLoss = 100;
  int _maxTrades = 5;
  bool _dirty = false;
  bool _loaded = false;
  String? _savedNote;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _settings.load();
    _balanceCtrl.text = _settings.accountBalance.toStringAsFixed(0);
    _riskPct = _settings.riskPctPerTrade;
    _dailyLoss = _settings.dailyLossLimit;
    _maxTrades = _settings.maxTradesPerDay;
    if (mounted) setState(() => _loaded = true);
  }

  @override
  void dispose() {
    _balanceCtrl.dispose();
    _entryCtrl.dispose();
    _slCtrl.dispose();
    _tpCtrl.dispose();
    super.dispose();
  }

  double _num(TextEditingController c) => double.tryParse(c.text.trim()) ?? 0;

  void _markDirty() => setState(() {
        _dirty = true;
        _savedNote = null;
      });

  Future<void> _saveLimits() async {
    final requestedRisk = _riskPct;
    await _settings.saveRiskSettings(
      riskPct: requestedRisk,
      dailyLoss: _dailyLoss,
      maxTrades: _maxTrades,
      balance: _num(_balanceCtrl),
    );
    // Show back the values actually applied — clamped to the hard
    // caps — so the screen never displays a limit the app does not
    // enforce.
    setState(() {
      _riskPct = _settings.riskPctPerTrade;
      _dailyLoss = _settings.dailyLossLimit;
      _maxTrades = _settings.maxTradesPerDay;
      _balanceCtrl.text = _settings.accountBalance.toStringAsFixed(0);
      _dirty = false;
      _savedNote = requestedRisk > SettingsStore.maxRiskPct
          ? 'Risk limits saved. Risk per trade is capped at 5%.'
          : 'Risk limits saved.';
    });
  }

  void _discard() {
    setState(() {
      _riskPct = _settings.riskPctPerTrade;
      _dailyLoss = _settings.dailyLossLimit;
      _maxTrades = _settings.maxTradesPerDay;
      _dirty = false;
      _savedNote = null;
    });
  }

  String _fmt(double v, {int decimals = 2}) {
    final s = v.toStringAsFixed(decimals);
    final neg = s.startsWith('-');
    final body = neg ? s.substring(1) : s;
    final parts = body.split('.');
    final buf = StringBuffer();
    for (var i = 0; i < parts[0].length; i++) {
      if (i > 0 && (parts[0].length - i) % 3 == 0) buf.write(',');
      buf.write(parts[0][i]);
    }
    return '${neg ? '-' : ''}$buf${parts.length > 1 ? '.${parts[1]}' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    final balance = _num(_balanceCtrl);
    final entry = _num(_entryCtrl);
    final sl = _num(_slCtrl);
    final tp = _num(_tpCtrl);
    final riskDollars = RiskCore.riskAmount(balance, _riskPct);
    final size = RiskCore.positionSize(
        accountBalance: balance, riskPct: _riskPct, entry: entry, stopLoss: sl);
    final rr = RiskCore.riskReward(entry: entry, stopLoss: sl, takeProfit: tp);
    final rrOk = RiskCore.meetsMinRiskReward(
        entry: entry, stopLoss: sl, takeProfit: tp);
    final lossToday = _risk.realisedLossToday;
    final ddPct = balance > 0 ? lossToday / balance * 100 : 0.0;
    final ddFraction =
        _dailyLoss > 0 ? (lossToday / _dailyLoss).clamp(0.0, 1.0) : 0.0;

    return Padding(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ZsScreenBand(
              eyebrow: 'Risk Architecture • Guardrails',
              title: 'Institutional Risk Management & Guardrails',
              subtitle:
                  'Enforce strict capital preservation across manual and AI execution pathways.',
              trailing: ZsBadge(
                _risk.killSwitchActive
                    ? 'Kill Switch Active'
                    : 'Risk Core: Armed',
                color: _risk.killSwitchActive
                    ? ZsColors.red
                    : ZsColors.green,
                dot: true,
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: _statCard(
                    label: 'Max Daily Drawdown',
                    icon: Icons.trending_down,
                    value: '-${ddPct.toStringAsFixed(2)}%',
                    sub: 'Limit \$${_fmt(_dailyLoss)}',
                    fraction: ddFraction.toDouble(),
                  ),
                ),
                const SizedBox(width: ZsSpace.md),
                Expanded(
                  child: _statCard(
                    label: 'Account Balance',
                    icon: Icons.account_balance_wallet_outlined,
                    value: '\$${_fmt(balance)}',
                    sub: 'Risk per trade \$${_fmt(riskDollars)}',
                  ),
                ),
                const SizedBox(width: ZsSpace.md),
                Expanded(
                  child: _statCard(
                    label: 'Risk Per Trade',
                    icon: Icons.percent,
                    value: '${_riskPct.toStringAsFixed(2)}%',
                    sub: 'Hard cap ${SettingsStore.maxRiskPct.toStringAsFixed(0)}%',
                    valueColor: ZsColors.gold,
                  ),
                ),
                const SizedBox(width: ZsSpace.md),
                Expanded(
                  child: _statCard(
                    label: 'Trading State',
                    icon: Icons.shield_outlined,
                    value: _risk.tradingAllowed ? 'ALLOWED' : 'STOPPED',
                    sub:
                        'Trades today ${_risk.tradesToday} • Max $_maxTrades/day',
                    valueColor:
                        _risk.tradingAllowed ? ZsColors.green : ZsColors.red,
                  ),
                ),
              ],
            ),
            const SizedBox(height: ZsSpace.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 7,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _parametersPanel(riskDollars),
                      const SizedBox(height: ZsSpace.md),
                      _calculatorPanel(size, rr, rrOk, riskDollars),
                    ],
                  ),
                ),
                const SizedBox(width: ZsSpace.md),
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _circuitPanel(),
                      const SizedBox(height: ZsSpace.md),
                      _sessionPanel(),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statCard({
    required String label,
    required IconData icon,
    required String value,
    required String sub,
    Color? valueColor,
    double? fraction,
  }) {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: ZsCaps(label)),
              Icon(icon, size: 16, color: ZsColors.cyan),
            ],
          ),
          const SizedBox(height: 8),
          Text(value,
              style: ZsText.dataLg
                  .copyWith(color: valueColor ?? ZsColors.text, fontSize: 22)),
          const SizedBox(height: 4),
          Text(sub,
              style: ZsText.bodySm.copyWith(color: ZsColors.textVariant)),
          if (fraction != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 4,
                backgroundColor: ZsColors.panelHighest,
                valueColor:
                    const AlwaysStoppedAnimation<Color>(ZsColors.green),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // Position Sizing & Parameters (sliders, as drawn)
  // ----------------------------------------------------------------
  Widget _parametersPanel(double riskDollars) {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: ZsColors.gold.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(ZsRadii.md),
                ),
                child: const Icon(Icons.tune,
                    size: 19, color: ZsColors.gold),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Position Sizing & Parameters',
                        style: ZsText.headlineMd),
                    Text('Thresholds the risk core enforces on every trade',
                        style: TextStyle(
                            color: ZsColors.muted,
                            fontSize: 12,
                            fontFamily: ZsText.uiFont)),
                  ],
                ),
              ),
              const ZsCaps('Hard Caps Enforced'),
            ],
          ),
          const SizedBox(height: 18),
          _sliderRow(
            label: 'Max Risk Per Trade (% of Capital)',
            valueText: '${_riskPct.toStringAsFixed(2)}%',
            chipText: '\$${_fmt(riskDollars)} per trade',
            slider: Slider(
              value: _riskPct.clamp(0.25, 5.0),
              min: 0.25,
              max: 5.0,
              divisions: 19,
              onChanged: (v) {
                setState(() => _riskPct = v);
                _markDirty();
              },
            ),
            minLabel: '0.25% (Ultra-Safe)',
            maxLabel: '5.0% (Extreme Risk)',
          ),
          _sliderRow(
            label: 'Max Daily Loss Hard Cap',
            valueText: '\$${_fmt(_dailyLoss)}',
            chipText: null,
            slider: Slider(
              value: _dailyLoss.clamp(0, 10000),
              min: 0,
              max: 10000,
              divisions: 40,
              onChanged: (v) {
                setState(() => _dailyLoss = v);
                _markDirty();
              },
            ),
            minLabel: '\$0.00',
            maxLabel: '\$10,000.00',
          ),
          _sliderRow(
            label: 'Max Trades Per Day',
            valueText: '$_maxTrades Trades',
            chipText: null,
            slider: Slider(
              value: _maxTrades.toDouble().clamp(1, 20),
              min: 1,
              max: 20,
              divisions: 19,
              onChanged: (v) {
                setState(() => _maxTrades = v.round());
                _markDirty();
              },
            ),
            minLabel: '1 Trade',
            maxLabel: '20 Trades',
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: ZsColors.panelAlt,
              border: Border.all(color: ZsColors.border),
              borderRadius: BorderRadius.circular(ZsRadii.md),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline,
                    size: 16,
                    color: _dirty ? ZsColors.gold : ZsColors.green),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _savedNote ??
                        (_dirty
                            ? 'Guardrail state: uncommitted modifications'
                            : 'Guardrail state: all parameters saved'),
                    style: ZsText.bodySm.copyWith(
                        color: _dirty ? ZsColors.gold : ZsColors.text),
                  ),
                ),
                if (_dirty) ...[
                  OutlinedButton(
                    onPressed: _discard,
                    child: const Text('Discard'),
                  ),
                  const SizedBox(width: 8),
                ],
                ElevatedButton.icon(
                  onPressed: _saveLimits,
                  icon: const Icon(Icons.bolt, size: 16),
                  label: const Text('Save Risk Guardrails'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sliderRow({
    required String label,
    required String valueText,
    required String? chipText,
    required Widget slider,
    required String minLabel,
    required String maxLabel,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label,
                    style: ZsText.bodyMd.copyWith(fontWeight: FontWeight.w600)),
              ),
              if (chipText != null) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: ZsColors.panelHighest,
                    borderRadius: BorderRadius.circular(ZsRadii.sm),
                  ),
                  child: Text(chipText,
                      style: ZsText.dataSm.copyWith(fontSize: 11)),
                ),
                const SizedBox(width: 8),
              ],
              Text(valueText,
                  style: ZsText.dataMd.copyWith(color: ZsColors.gold)),
            ],
          ),
          slider,
          Row(
            children: [
              Text(minLabel,
                  style: ZsText.bodySm.copyWith(color: ZsColors.muted)),
              const Spacer(),
              Text(maxLabel,
                  style: ZsText.bodySm.copyWith(
                      color: maxLabel.contains('Extreme')
                          ? ZsColors.red
                          : ZsColors.muted)),
            ],
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // Position Size Calculator (real risk-core math)
  // ----------------------------------------------------------------
  Widget _calculatorPanel(
      double size, double? rr, bool rrOk, double riskDollars) {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ZsSectionTitle('Position Size Calculator'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _field('Account balance (\$)', _balanceCtrl)),
              const SizedBox(width: ZsSpace.md),
              Expanded(child: _field('Entry price', _entryCtrl)),
            ],
          ),
          Row(
            children: [
              Expanded(child: _field('Stop loss price', _slCtrl)),
              const SizedBox(width: ZsSpace.md),
              Expanded(child: _field('Take profit price', _tpCtrl)),
            ],
          ),
          const SizedBox(height: 4),
          _resultRow('Risk amount', '\$${_fmt(riskDollars)}'),
          _resultRow(
              'Position size', size > 0 ? size.toStringAsFixed(4) : '—'),
          _resultRow('Risk : Reward',
              rr == null ? '—' : '1 : ${rr.toStringAsFixed(2)}'),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                rrOk ? Icons.check_circle : Icons.warning,
                color: rrOk ? ZsColors.green : ZsColors.gold,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  rrOk
                      ? 'Meets the minimum 1:2 rule — take profit is at least twice the loss.'
                      : 'Does NOT meet the minimum 1:2 rule. Widen the take profit or tighten the stop.',
                  style: ZsText.bodySm,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // Emergency Circuit Breakers + session state
  // ----------------------------------------------------------------
  Widget _circuitPanel() {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: ZsColors.redDeep,
                  borderRadius: BorderRadius.circular(ZsRadii.md),
                ),
                child: const Icon(Icons.emergency,
                    size: 19, color: ZsColors.red),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Emergency Circuit Breakers',
                        style: ZsText.headlineMd),
                    Text('Critical protocol failsafes',
                        style: TextStyle(
                            color: ZsColors.muted,
                            fontSize: 12,
                            fontFamily: ZsText.uiFont)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ZsCaps('Kill Switch Configuration', color: ZsColors.red),
          const SizedBox(height: 6),
          Text(
            _risk.killSwitchActive
                ? 'Kill switch is ACTIVE. All automation is stopped — no new trades until you reset it.'
                : 'Engaging the kill switch stops all automation instantly. No new trade is placed while it is active.',
            style: ZsText.bodySm.copyWith(color: ZsColors.textVariant),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const ZsCaps('Daily Loss Auto-Stop'),
              const Spacer(),
              Text('\$${_fmt(_dailyLoss)}',
                  style: ZsText.dataSm.copyWith(color: ZsColors.red)),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () {
              setState(() {
                if (_risk.killSwitchActive) {
                  _risk.resetKillSwitch();
                } else {
                  _risk.activateKillSwitch();
                }
              });
            },
            icon: const Icon(Icons.power_settings_new, size: 18),
            label: Text(_risk.killSwitchActive
                ? 'Kill Switch Active — Reset'
                : 'Trigger Kill Switch'),
            style: ElevatedButton.styleFrom(
              backgroundColor: ZsColors.killBg,
              foregroundColor: ZsColors.killText,
              minimumSize: const Size.fromHeight(44),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sessionPanel() {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ZsSectionTitle('Session State'),
          const SizedBox(height: 12),
          _resultRow('Loss today',
              '\$${_risk.realisedLossToday.toStringAsFixed(2)}'),
          _resultRow('Trades today', '${_risk.tradesToday}'),
          _resultRow(
              'Trading allowed', _risk.tradingAllowed ? 'Yes' : 'No'),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => setState(() => _risk.resetDay()),
            icon: const Icon(Icons.restart_alt, size: 16),
            label: const Text('Reset Daily Counters'),
          ),
        ],
      ),
    );
  }

  Widget _field(String label, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
        ],
        decoration: InputDecoration(labelText: label, isDense: true),
        style: ZsText.dataMd,
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _resultRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(label, style: ZsText.bodySm.copyWith(color: ZsColors.muted)),
          const Spacer(),
          Text(value,
              style: ZsText.dataSm.copyWith(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
