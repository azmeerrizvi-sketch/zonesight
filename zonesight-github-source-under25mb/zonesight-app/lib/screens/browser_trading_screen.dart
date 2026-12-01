import 'dart:io';

import 'package:flutter/material.dart';

import '../services/journal_store.dart';
import '../services/risk_core.dart';
import '../services/settings_store.dart';
import '../theme.dart';

/// Browser Trading module (SPEC-v4), DEMO mode — rebuilt to the
/// user's approved Stitch design: browser chrome bar with platform
/// selector, viewport panel, AI Copilot panel with the 90% gate,
/// and the audit log.
///
/// Honesty: the embedded browser (WebView2) ships in the Windows
/// build; this build shows that state plainly instead of a fake
/// browser. The design's order-book/depth/1-click panels are NOT
/// drawn — there is no broker connection or order book behind
/// them in this product. The audit log lists real decisions
/// recorded in the journal store.
class BrowserTradingScreen extends StatefulWidget {
  const BrowserTradingScreen({super.key});

  @override
  State<BrowserTradingScreen> createState() => _BrowserTradingScreenState();
}

class _BrowserTradingScreenState extends State<BrowserTradingScreen> {
  final _journal = JournalStore();
  final _settings = SettingsStore();

  List<String> _auditLog = [];
  bool _loading = true;
  String _platform = 'Binance Futures';

  /// Platforms the embedded browser can open, with the real public
  /// address the browser navigates to. The user signs in there
  /// themselves — the app never sees the password.
  static const Map<String, String> _platformUrls = {
    'Binance Futures': 'https://www.binance.com/en/futures/BTCUSDT',
    'MT5 WebTrader': 'https://web.metatrader.app/terminal',
    'Quotex': 'https://quotex.io/en/trading',
    'Other web broker': 'https://',
  };

  static const List<(String, String)> _terminals = [
    ('Binance web terminal', 'Crypto spot & futures'),
    ('MT5 WebTrader', 'Forex web terminal'),
    ('Quotex', 'Binary up / down'),
    ('Other web terminals', 'Any broker with a web terminal'),
  ];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _settings.load();
    _auditLog = await _journal.auditLog();
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _chromeBar(),
            const SizedBox(height: ZsSpace.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _viewportPanel(),
                      const SizedBox(height: ZsSpace.md),
                      _terminalsPanel(),
                    ],
                  ),
                ),
                const SizedBox(width: ZsSpace.md),
                SizedBox(width: 320, child: _copilotPanel()),
              ],
            ),
            const SizedBox(height: ZsSpace.md),
            _auditPanel(),
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------------------
  // Browser chrome bar (as drawn): nav buttons, URL pill, platform
  // selector, demo badge.
  // ----------------------------------------------------------------
  Widget _chromeBar() {
    return ZsPanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back — available with the embedded browser',
            onPressed: null,
            icon: const Icon(Icons.arrow_back, size: 18),
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            tooltip: 'Forward — available with the embedded browser',
            onPressed: null,
            icon: const Icon(Icons.arrow_forward, size: 18),
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            tooltip: 'Reload — available with the embedded browser',
            onPressed: null,
            icon: const Icon(Icons.refresh, size: 18),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: ZsColors.background,
                border: Border.all(color: ZsColors.border),
                borderRadius: BorderRadius.circular(ZsRadii.md),
              ),
              child: Row(
                children: [
                  const Icon(Icons.lock_outline,
                      size: 14, color: ZsColors.green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _platformUrls[_platform] ?? '',
                      style: ZsText.dataSm,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const ZsBadge('You sign in yourself',
                      color: ZsColors.cyan),
                ],
              ),
            ),
          ),
          const SizedBox(width: ZsSpace.md),
          DropdownButton<String>(
            value: _platform,
            underline: const SizedBox.shrink(),
            style: ZsText.bodySm.copyWith(fontWeight: FontWeight.w600),
            items: _platformUrls.keys
                .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                .toList(),
            onChanged: (v) => setState(() => _platform = v ?? _platform),
          ),
          const SizedBox(width: ZsSpace.md),
          const ZsBadge('Demo Mode', color: ZsColors.gold, dot: true),
        ],
      ),
    );
  }

  Widget _viewportPanel() {
    final isWindows = Platform.isWindows;
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.lg),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: ZsColors.panelHigh,
              borderRadius: BorderRadius.circular(ZsRadii.lg),
            ),
            child: const Icon(Icons.public, size: 30, color: ZsColors.cyan),
          ),
          const SizedBox(height: 12),
          Text(
            isWindows
                ? 'Embedded browser (WebView2)'
                : 'Embedded browser — Windows build',
            style: ZsText.headlineMd,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            isWindows
                ? 'Sign in to your own broker inside the browser — the app never sees or stores your password. The AI co-trader reads the terminal and acts only in demo mode, through the 90% confidence gate and the risk limits.'
                : 'The embedded browser (WebView2) is available in the Windows build. This build does not include it, so no browser is shown here rather than a fake one.',
            style: ZsText.bodySm.copyWith(color: ZsColors.textVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          Text(
            _settings.liveTradingApproved
                ? 'Live approved in Settings — demo remains the default execution mode.'
                : 'Live trading is locked in Settings.',
            style: ZsText.bodySm.copyWith(color: ZsColors.muted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _terminalsPanel() {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ZsSectionTitle('Supported Terminals'),
          const SizedBox(height: 10),
          ..._terminals.map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    const Icon(Icons.public,
                        size: 18, color: ZsColors.cyan),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.$1,
                              style: ZsText.bodyMd
                                  .copyWith(fontWeight: FontWeight.w600)),
                          Text(t.$2,
                              style: ZsText.bodySm
                                  .copyWith(color: ZsColors.muted)),
                        ],
                      ),
                    ),
                    const ZsBadge('Demo', color: ZsColors.gold),
                  ],
                ),
              )),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // AI Copilot: the 90% gate + the risk limits it enforces.
  // ----------------------------------------------------------------
  Widget _copilotPanel() {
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
                  border: Border.all(color: ZsColors.gold.withOpacity(0.4)),
                  borderRadius: BorderRadius.circular(ZsRadii.md),
                ),
                child: const Icon(Icons.smart_toy,
                    size: 19, color: ZsColors.gold),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('AI Copilot', style: ZsText.titleSm),
                    ZsCaps('Gate + Risk Core Enforced'),
                  ],
                ),
              ),
              const ZsBadge('Local', color: ZsColors.cyan, dot: true),
            ],
          ),
          const SizedBox(height: 14),
          Container(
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
                    const ZsCaps('Confidence Gate'),
                    const Spacer(),
                    Text(
                      '${RiskCore.gateConfidence.toStringAsFixed(0)}%',
                      style: ZsText.dataLg.copyWith(color: ZsColors.gold),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'The browser trader places a trade only when the model is ~90% sure of the setup. Below that: NO TRADE. The gate is an engineering target, not a promised win rate.',
                  style: ZsText.bodySm.copyWith(color: ZsColors.textVariant),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _limitRow('Risk per trade',
              '${_settings.riskPctPerTrade.toStringAsFixed(1)}%'),
          _limitRow('Daily loss limit',
              '\$${_settings.dailyLossLimit.toStringAsFixed(0)}'),
          _limitRow('Max trades / day', '${_settings.maxTradesPerDay}'),
          _limitRow('Account balance',
              '\$${_settings.accountBalance.toStringAsFixed(0)}'),
          _limitRow('Kill switch', 'On Terminal + Risk screens'),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.shield_outlined,
                  size: 15, color: ZsColors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Circuit breaker: the kill switch stops all automation instantly.',
                  style: ZsText.bodySm.copyWith(color: ZsColors.muted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _limitRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          Text(label, style: ZsText.bodySm.copyWith(color: ZsColors.muted)),
          const Spacer(),
          Text(value, style: ZsText.dataSm.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _auditPanel() {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: ZsSectionTitle('Copilot Audit Log')),
              TextButton.icon(
                onPressed: _init,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Refresh'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Every decision is logged with time, instrument, direction, entry, TP, SL, confidence and reasons — including NO TRADE decisions.',
            style: ZsText.bodySm.copyWith(color: ZsColors.muted),
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_auditLog.isEmpty)
            Text('No decisions logged yet.',
                style: ZsText.bodySm.copyWith(color: ZsColors.muted))
          else
            ..._auditLog.take(50).map((line) => Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text(line,
                      style: ZsText.dataSm.copyWith(
                          color: ZsColors.textVariant, fontSize: 11.5)),
                )),
        ],
      ),
    );
  }
}
