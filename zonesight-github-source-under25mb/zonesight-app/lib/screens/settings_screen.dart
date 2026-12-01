import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/local_ai_service.dart';
import '../services/risk_core.dart';
import '../services/settings_store.dart';
import '../theme.dart';
import 'privacy_policy_screen.dart';

/// System Settings — rebuilt in the approved design's visual
/// language (header band, section tab bar, cards).
///
/// DIVERGENCE (logged for the delivery note): the design's
/// Settings shows exchange API-key cards and a key-entry form.
/// This product has no exchange API integration and must never
/// collect broker credentials — the user signs in to their own
/// broker inside the browser. The sections here are the real
/// ones: AI Engine (local models, no key exists), Risk Limits,
/// Demo / Live lock, About & Privacy. The design's "AI Model
/// Orchestration" panel maps to the local-engine panel, and its
/// execution-threshold matrix shows the real 90% gate.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _settings = SettingsStore();
  final _ai = LocalAiService();

  final _confirmCtrl = TextEditingController();
  final _riskPctCtrl = TextEditingController(text: '1.0');
  final _dailyLossCtrl = TextEditingController(text: '100');
  final _maxTradesCtrl = TextEditingController(text: '5');
  final _balanceCtrl = TextEditingController(text: '10000');

  bool _loaded = false;
  bool _visionReady = false;
  bool _textReady = false;
  bool _checkingEngine = false;
  String? _liveNote;
  int _tab = 0;

  static const List<String> _tabs = [
    'AI Engine — Local Model',
    'Risk Limits',
    'Demo / Live Mode',
    'About & Privacy',
  ];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _settings.load();
    _visionReady = await _ai.visionReady();
    _textReady = await _ai.textReady();
    _riskPctCtrl.text = _settings.riskPctPerTrade.toStringAsFixed(1);
    _dailyLossCtrl.text = _settings.dailyLossLimit.toStringAsFixed(0);
    _maxTradesCtrl.text = _settings.maxTradesPerDay.toString();
    _balanceCtrl.text = _settings.accountBalance.toStringAsFixed(0);
    if (mounted) setState(() => _loaded = true);
  }

  @override
  void dispose() {
    _confirmCtrl.dispose();
    _riskPctCtrl.dispose();
    _dailyLossCtrl.dispose();
    _maxTradesCtrl.dispose();
    _balanceCtrl.dispose();
    super.dispose();
  }

  /// (Re)check both local engines, starting the bundled servers
  /// when they are present. The vision engine can take a while to
  /// load on a cold start; the button stays in its checking state
  /// until both report.
  Future<void> _refreshEngine() async {
    setState(() => _checkingEngine = true);
    final vision = await _ai.ensureVisionStarted();
    final text = await _ai.ensureTextStarted();
    if (!mounted) return;
    setState(() {
      _visionReady = vision;
      _textReady = text;
      _checkingEngine = false;
    });
  }

  Future<void> _saveRisk() async {
    final requestedRisk = double.tryParse(_riskPctCtrl.text.trim()) ?? 1.0;
    await _settings.saveRiskSettings(
      riskPct: requestedRisk,
      dailyLoss: double.tryParse(_dailyLossCtrl.text.trim()) ?? 100.0,
      maxTrades: int.tryParse(_maxTradesCtrl.text.trim()) ?? 5,
      balance: double.tryParse(_balanceCtrl.text.trim()) ?? 10000.0,
    );
    // Show back the values actually applied — clamped to the hard
    // caps — so the user sees what the app will enforce.
    setState(() {
      _riskPctCtrl.text = _settings.riskPctPerTrade.toStringAsFixed(1);
      _dailyLossCtrl.text = _settings.dailyLossLimit.toStringAsFixed(0);
      _maxTradesCtrl.text = _settings.maxTradesPerDay.toString();
      _balanceCtrl.text = _settings.accountBalance.toStringAsFixed(0);
      _liveNote = requestedRisk > SettingsStore.maxRiskPct
          ? 'Risk settings saved. Risk per trade is capped at 5%.'
          : 'Risk settings saved.';
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    return Padding(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ZsScreenBand(
              eyebrow: 'Runtime • Local Architecture',
              title: 'System & Local Engine Configuration',
              subtitle:
                  'Manage the on-device AI engines, risk limits and the demo/live lock. No API keys exist in this app.',
            ),
            _tabBar(),
            const SizedBox(height: ZsSpace.md),
            if (_tab == 0) _engineTab(),
            if (_tab == 1) _riskTab(),
            if (_tab == 2) _modeTab(),
            if (_tab == 3) _aboutTab(),
          ],
        ),
      ),
    );
  }

  Widget _tabBar() {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: ZsColors.panel,
        border: Border.all(color: ZsColors.border),
        borderRadius: BorderRadius.circular(ZsRadii.lg),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _tabs.length; i++)
            Expanded(
              child: InkWell(
                onTap: () => setState(() => _tab = i),
                borderRadius: BorderRadius.circular(ZsRadii.md),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: _tab == i ? ZsColors.gold : Colors.transparent,
                    borderRadius: BorderRadius.circular(ZsRadii.md),
                  ),
                  child: Text(
                    _tabs[i],
                    textAlign: TextAlign.center,
                    style: ZsText.bodySm.copyWith(
                      color: _tab == i ? ZsColors.onGold : ZsColors.textVariant,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // AI Engine — Local Model
  // ----------------------------------------------------------------
  Widget _engineTab() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 6,
          child: ZsPanel(
            padding: const EdgeInsets.all(ZsSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.memory, size: 19, color: ZsColors.gold),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('AI Engine — Local Model',
                          style: ZsText.titleSm),
                    ),
                    ZsBadge(
                      _visionReady && _textReady
                          ? 'All Engines Ready'
                          : 'Check Engines',
                      color: _visionReady && _textReady
                          ? ZsColors.green
                          : ZsColors.gold,
                      dot: true,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'ZoneSight runs its AI on this device. Chart images and questions never leave this computer, and there is no API key to manage. The engines start automatically with the app.',
                  style: ZsText.bodySm.copyWith(color: ZsColors.textVariant),
                ),
                const SizedBox(height: 14),
                _engineCard(
                  'Chart Analysis — Vision Model',
                  'Qwen2.5-VL-3B (open source) running locally via llama.cpp. ZoneSight did not train this vision model; it is grounded by the course material and checked by the risk core.',
                  _visionReady,
                ),
                const SizedBox(height: ZsSpace.md),
                _engineCard(
                  'Ask AI & Briefs — ZoneSight Model',
                  'ZoneSight\'s own model, trained on the course corpus (LoRA), running locally. Answers are grounded in the retrieved course passages.',
                  _textReady,
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: _checkingEngine ? null : _refreshEngine,
                  child: Text(
                      _checkingEngine ? 'Checking…' : 'Start / Check Engines'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: ZsSpace.md),
        Expanded(
          flex: 5,
          child: ZsPanel(
            padding: const EdgeInsets.all(ZsSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('Execution Threshold Matrix',
                          style: ZsText.titleSm),
                    ),
                    Text(
                      '${RiskCore.gateConfidence.toStringAsFixed(0)}%',
                      style: ZsText.dataLg.copyWith(color: ZsColors.gold),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Confidence requirement for automated order routing',
                  style: ZsText.bodySm.copyWith(color: ZsColors.muted),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: Container(
                    height: 6,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [
                        ZsColors.red,
                        ZsColors.gold,
                        ZsColors.cyan,
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    ZsCaps('50% (High Frequency)'),
                    const Spacer(),
                    ZsCaps('90% (Gate)', color: ZsColors.gold),
                    const Spacer(),
                    ZsCaps('98% (Sniper)'),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'The AI engine will not execute a trade below the ${RiskCore.gateConfidence.toStringAsFixed(0)}% confidence gate. The gate is an engineering target, not a promised win rate.',
                  style: ZsText.bodySm.copyWith(color: ZsColors.textVariant),
                ),
                const SizedBox(height: 12),
                _thresholdRow('Minimum risk : reward',
                    '1 : ${RiskCore.minRiskReward.toStringAsFixed(0)}'),
                _thresholdRow('Risk per trade',
                    '${_settings.riskPctPerTrade.toStringAsFixed(1)}%'),
                _thresholdRow(
                    'Max trades per day', '${_settings.maxTradesPerDay}'),
                _thresholdRow('Daily loss limit',
                    '\$${_settings.dailyLossLimit.toStringAsFixed(0)}'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _engineCard(String title, String body, bool ready) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ZsColors.panelAlt,
        border: Border.all(color: ZsColors.border),
        borderRadius: BorderRadius.circular(ZsRadii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title,
                    style: ZsText.bodyMd.copyWith(fontWeight: FontWeight.w700)),
              ),
              ZsBadge(ready ? 'Ready' : 'Not Running',
                  color: ready ? ZsColors.green : ZsColors.red, dot: true),
            ],
          ),
          const SizedBox(height: 6),
          Text(body,
              style: ZsText.bodySm.copyWith(color: ZsColors.textVariant)),
        ],
      ),
    );
  }

  Widget _thresholdRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          Text(label, style: ZsText.bodySm.copyWith(color: ZsColors.muted)),
          const Spacer(),
          Text(value,
              style: ZsText.dataSm.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // Risk Limits
  // ----------------------------------------------------------------
  Widget _riskTab() {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ZsSectionTitle('Risk Limits'),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _numField('Risk per trade (%)', _riskPctCtrl)),
              const SizedBox(width: ZsSpace.md),
              Expanded(child: _numField('Daily loss limit (\$)', _dailyLossCtrl)),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _numField('Max trades per day', _maxTradesCtrl)),
              const SizedBox(width: ZsSpace.md),
              Expanded(child: _numField('Account balance (\$)', _balanceCtrl)),
            ],
          ),
          Text(
            'Risk per trade is capped at 5% of the account. Max trades per day is capped at 20. The same values are editable as sliders on the Risk Management screen.',
            style: ZsText.bodySm.copyWith(color: ZsColors.muted),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _saveRisk,
            child: const Text('Save Risk Settings'),
          ),
          if (_liveNote != null) ...[
            const SizedBox(height: 8),
            Text(_liveNote!, style: ZsText.bodySm),
          ],
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // Demo / Live Mode
  // ----------------------------------------------------------------
  Widget _modeTab() {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ZsSectionTitle('Demo / Live Mode'),
          const SizedBox(height: 8),
          Text(
            _settings.liveTradingApproved
                ? 'Live trading is APPROVED. Demo remains the default execution mode; live is only used where you explicitly enable it per terminal.'
                : 'Demo mode is active. Live trading is locked.',
            style: ZsText.bodyMd,
          ),
          const SizedBox(height: 12),
          if (!_settings.liveTradingApproved) ...[
            Text(
              'To unlock live trading, type the confirmation phrase exactly:',
              style: ZsText.bodySm.copyWith(color: ZsColors.muted),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _confirmCtrl,
              decoration: const InputDecoration(
                labelText: 'Type: I UNDERSTAND',
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () async {
                final ok =
                    await _settings.approveLiveTrading(_confirmCtrl.text);
                setState(() {
                  _liveNote = ok
                      ? 'Live trading unlocked. Demo is still the default execution mode.'
                      : 'Phrase did not match. Live trading stays locked.';
                });
              },
              child: const Text('Unlock Live Trading'),
            ),
          ] else
            OutlinedButton(
              onPressed: () async {
                await _settings.revokeLiveTrading();
                setState(() =>
                    _liveNote = 'Live trading locked again. Demo mode active.');
              },
              child: const Text('Lock Live Trading Again'),
            ),
          if (_liveNote != null) ...[
            const SizedBox(height: 8),
            Text(_liveNote!, style: ZsText.bodySm),
          ],
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // About & Privacy
  // ----------------------------------------------------------------
  Widget _aboutTab() {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ZsSectionTitle('About'),
          const SizedBox(height: 12),
          Row(
            children: [
              Image.asset('assets/images/zonesight_logo.png',
                  width: 56, height: 56),
              const SizedBox(width: 12),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ZoneSight AI',
                      style: TextStyle(
                          fontFamily: ZsText.uiFont,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: ZsColors.text)),
                  Text('by Omnix Global',
                      style: TextStyle(
                          fontFamily: ZsText.uiFont,
                          color: ZsColors.muted,
                          fontSize: 13)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Version 1.0.0', style: ZsText.bodyMd),
          const SizedBox(height: 8),
          Text(
            'Privacy: ZoneSight\'s AI models run locally on this device — your chart images and questions are never sent to a cloud AI service. The app never asks for, sees or stores any broker password — you sign in to your own broker inside the browser yourself.',
            style: ZsText.bodySm.copyWith(color: ZsColors.textVariant),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const PrivacyPolicyScreen(),
                ),
              );
            },
            child: const Text('View Privacy Policy'),
          ),
        ],
      ),
    );
  }

  Widget _numField(String label, TextEditingController controller) {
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
      ),
    );
  }
}
