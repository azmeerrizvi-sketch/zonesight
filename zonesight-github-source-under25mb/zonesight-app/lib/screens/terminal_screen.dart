import 'package:flutter/material.dart';

import '../models/trade_verdict.dart';
import '../services/local_ai_service.dart';
import '../services/journal_store.dart';
import '../services/market_data.dart';
import '../services/rag_service.dart';
import '../services/risk_core.dart';
import '../services/settings_store.dart';
import '../theme.dart';
import '../widgets/candle_chart.dart';
import '../widgets/verdict_panel.dart';

/// Terminal — rebuilt to the user's approved Stitch design:
/// watchlist column (real Binance prices; feed-pending symbols stay
/// unpriced), centre chart with timeframe + chart-type controls and
/// a 24h stats header, right AI Signal Engine + Execution
/// Guardrails, bottom Open Positions / Execution Log tabs.
///
/// Honest-data notes: the design's fear/greed "Volatility Radar"
/// has no data source in this app, so that slot shows real journal
/// performance instead; the design's watchlist sparklines and
/// leverage/TP2 fields are not drawn (no data behind them).
class TerminalScreen extends StatefulWidget {
  const TerminalScreen({super.key});

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  final _market = MarketDataService();
  final _ai = LocalAiService();
  final _rag = RagService();
  final _journal = JournalStore();
  final _settings = SettingsStore();

  String _symbol = 'BTCUSDT';
  String _interval = '15m';
  ChartType _chartType = ChartType.candles;

  List<Candle> _candles = [];
  List<TickerQuote> _tickers = [];
  String? _feedError;
  bool _loadingChart = true;
  bool _analysing = false;

  TradeVerdict? _verdict;
  RiskCore _risk = RiskCore();
  List<JournalEntry> _positions = [];
  List<String> _auditLines = [];

  String _watchCategory = 'All';
  String _watchQuery = '';
  int _bottomTab = 0;

  static const List<String> _intervals = [
    '1m',
    '5m',
    '15m',
    '1h',
    '4h',
    '1d',
    '1w',
  ];

  static const List<String> _categories = [
    'All',
    'Crypto',
    'Commodities',
    'Forex',
  ];

  /// Watchlist rows: symbol, tag, category.
  static const List<(String, String, String)> _watchRows = [
    ('BTCUSDT', 'PERP', 'Crypto'),
    ('ETHUSDT', 'PERP', 'Crypto'),
    ('PAXGUSDT', 'GOLD', 'Commodities'),
    ('XAUUSD', 'CFD', 'Forex'),
    ('EURUSD', 'FX', 'Forex'),
    ('GBPUSD', 'FX', 'Forex'),
  ];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _settings.load();
    await _rag.load();
    await _journal.load();
    _risk = RiskCore(
      riskPctPerTrade: _settings.riskPctPerTrade,
      dailyLossLimit: _settings.dailyLossLimit,
      maxTradesPerDay: _settings.maxTradesPerDay,
    );
    _positions = _journal.entries
        .where((e) =>
            e.outcome == null &&
            !e.verdict.isNoTrade &&
            e.verdict.direction != Direction.noTrade)
        .toList();
    _auditLines = await _journal.auditLog();
    if (mounted) setState(() {});
    await _refreshAll();
  }

  Future<void> _refreshAll() async {
    setState(() {
      _loadingChart = true;
      _feedError = null;
    });
    try {
      final tickers = await _market.tickers(MarketDataService.liveSymbols);
      final candles = await _market.klines(
          symbol: _symbol, interval: _interval, limit: 60);
      if (!mounted) return;
      setState(() {
        _tickers = tickers;
        _candles = candles;
        _loadingChart = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        // Safe error handling (SPEC-v4 §13 item 5): plain message,
        // never exception text or request details.
        _feedError =
            'Live feed unavailable. Check your connection and try again.';
        _loadingChart = false;
      });
    }
  }

  Future<void> _analyse() async {
    if (_candles.isEmpty || _analysing) return;
    setState(() => _analysing = true);
    final summary = _candles
        .take(20)
        .map((c) =>
            '${c.open.toStringAsFixed(2)}, ${c.high.toStringAsFixed(2)}, '
            '${c.low.toStringAsFixed(2)}, ${c.close.toStringAsFixed(2)}, '
            '${c.volume.toStringAsFixed(1)}')
        .join('\n');
    final passages =
        _rag.retrieve('$_symbol trend structure order block liquidity');
    final live = _tickers
        .where((t) => t.symbol == _symbol)
        .map((t) => 'Last price ${t.price.toStringAsFixed(2)} '
            '(24h ${t.changePct24h.toStringAsFixed(2)}%)')
        .join();
    final rawVerdict = await _ai.analyseFromPriceData(
      symbol: _symbol,
      timeframe: _interval,
      priceSummary: '$summary\n$live',
      ragPassages: passages.map((p) => p.text).toList(),
      riskPct: _settings.riskPctPerTrade,
    );
    // Risk core decides what is shown (v7): displayed plan numbers
    // are computed from the model's levels, never the model's text.
    final verdict =
        rawVerdict.reconciled(accountBalance: _settings.accountBalance);
    if (!mounted) return;
    setState(() {
      _verdict = verdict;
      _analysing = false;
    });
    await _journal.logDecision(
        'Terminal analysis $_symbol $_interval: ${verdict.directionLabel} '
        'confidence ${verdict.confidence.toStringAsFixed(0)}%');
    _auditLines = await _journal.auditLog();
    if (mounted) setState(() {});
  }

  TickerQuote? _tickerFor(String symbol) {
    for (final t in _tickers) {
      if (t.symbol == symbol) return t;
    }
    return null;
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
    return Padding(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 264,
                  child: Column(
                    children: [
                      Expanded(child: _watchlist()),
                      const SizedBox(height: ZsSpace.md),
                      _performancePanel(),
                    ],
                  ),
                ),
                const SizedBox(width: ZsSpace.md),
                Expanded(child: _chartPanel()),
                const SizedBox(width: ZsSpace.md),
                SizedBox(width: 300, child: _rightColumn()),
              ],
            ),
          ),
          const SizedBox(height: ZsSpace.md),
          _bottomPanel(),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // Watchlist
  // ----------------------------------------------------------------
  Widget _watchlist() {
    final rows = _watchRows.where((r) {
      final inCategory =
          _watchCategory == 'All' || r.$3 == _watchCategory;
      final inQuery =
          _watchQuery.isEmpty || r.$1.contains(_watchQuery.toUpperCase());
      return inCategory && inQuery;
    }).toList();
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.view_timeline,
                  size: 18, color: ZsColors.cyan),
              const SizedBox(width: 6),
              const Expanded(
                child: Text('Markets Watchlist', style: ZsText.titleSm),
              ),
              ZsBadge(_feedError == null ? 'Feed Online' : 'Feed Offline',
                  color: _feedError == null ? ZsColors.green : ZsColors.red,
                  dot: true),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search pair or asset…',
              prefixIcon: Icon(Icons.search, size: 16),
              isDense: true,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            style: ZsText.bodySm,
            onChanged: (v) => setState(() => _watchQuery = v),
          ),
          const SizedBox(height: 10),
          Row(
            children: _categories.map((c) {
              final selected = c == _watchCategory;
              return Expanded(
                child: InkWell(
                  onTap: () => setState(() => _watchCategory = c),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: BoxDecoration(
                      color:
                          selected ? ZsColors.panelHigh : Colors.transparent,
                      borderRadius: BorderRadius.circular(ZsRadii.sm),
                      border: Border(
                        bottom: BorderSide(
                          color:
                              selected ? ZsColors.gold : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(c,
                        maxLines: 1,
                        textAlign: TextAlign.center,
                        style: ZsText.bodySm.copyWith(
                            color: selected
                                ? ZsColors.gold
                                : ZsColors.textVariant,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400)),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              children: [
                if (_feedError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_feedError!,
                        style: ZsText.bodySm.copyWith(color: ZsColors.red)),
                  ),
                ...rows.map(_watchRow),
                const SizedBox(height: 6),
                Text(
                  'Forex and gold spot feeds are pending — those rows stay unpriced rather than showing invented numbers.',
                  style: ZsText.bodySm.copyWith(
                      color: ZsColors.muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _watchRow((String, String, String) row) {
    final symbol = row.$1;
    final live = MarketDataService.liveSymbols.contains(symbol);
    final q = live ? _tickerFor(symbol) : null;
    final selected = symbol == _symbol;
    final up = (q?.changePct24h ?? 0) >= 0;
    return InkWell(
      onTap: live
          ? () {
              setState(() => _symbol = symbol);
              _refreshAll();
            }
          : null,
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? ZsColors.panelAlt : Colors.transparent,
          border: Border.all(
              color: selected ? ZsColors.cyanDeep : ZsColors.border),
          borderRadius: BorderRadius.circular(ZsRadii.md),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(symbol,
                          style: ZsText.dataMd.copyWith(fontSize: 13)),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: ZsColors.panelHighest,
                          borderRadius:
                              BorderRadius.circular(ZsRadii.sm),
                        ),
                        child: Text(row.$2,
                            style: ZsText.caps.copyWith(
                                color: ZsColors.cyan, fontSize: 9)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    live
                        ? MarketDataService.labelFor(symbol)
                        : 'Feed pending',
                    style: ZsText.bodySm.copyWith(
                        color: ZsColors.muted, fontSize: 11),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(q == null ? '—' : _fmt(q.price),
                    style: ZsText.dataMd.copyWith(fontSize: 13)),
                Text(
                  q == null
                      ? ''
                      : '${up ? '+' : ''}${q.changePct24h.toStringAsFixed(2)}%',
                  style: ZsText.dataSm.copyWith(
                      color: up ? ZsColors.green : ZsColors.red,
                      fontSize: 11),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The design's lower-left slot (a fear/greed gauge with no data
  /// source in this app) shows real journal performance instead.
  Widget _performancePanel() {
    final winRate = _journal.winRate;
    final totalR = _journal.totalR;
    final marked = _journal.entries
        .where((e) => e.outcome == 'win' || e.outcome == 'loss')
        .length;
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.radar, size: 18, color: ZsColors.gold),
              const SizedBox(width: 6),
              const Expanded(
                child: Text('Journal Performance', style: ZsText.titleSm),
              ),
              ZsCaps('Local', color: ZsColors.muted),
            ],
          ),
          const SizedBox(height: 10),
          if (marked == 0)
            Text(
              'No marked trades yet. Mark wins and losses in the Trading Journal and your real win rate and total R appear here.',
              style: ZsText.bodySm.copyWith(color: ZsColors.muted),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  winRate == null ? '—' : winRate.toStringAsFixed(0),
                  style: ZsText.dataXl.copyWith(color: ZsColors.cyan),
                ),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ZsCaps('Win Rate %'),
                      Text(
                        '$marked marked trades • '
                        'Total R ${totalR == null ? '—' : totalR.toStringAsFixed(2)}',
                        style: ZsText.bodySm
                            .copyWith(color: ZsColors.textVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // Chart
  // ----------------------------------------------------------------
  Widget _chartPanel() {
    final q = _tickerFor(_symbol);
    final last = _candles.isEmpty ? null : _candles.last;
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.currency_bitcoin,
                  size: 20, color: ZsColors.gold),
              const SizedBox(width: 8),
              Text(_symbol, style: ZsText.titleSm.copyWith(fontSize: 17)),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: ZsColors.panelHighest,
                  borderRadius: BorderRadius.circular(ZsRadii.sm),
                ),
                child: Text('PERP',
                    style: ZsText.caps.copyWith(color: ZsColors.cyan)),
              ),
              const Spacer(),
              _statCell('24H HIGH',
                  q?.highPrice == null ? '—' : _fmt(q!.highPrice!)),
              const SizedBox(width: 12),
              _statCell('24H LOW',
                  q?.lowPrice == null ? '—' : _fmt(q!.lowPrice!)),
              const SizedBox(width: 12),
              _statCell('24H VOL',
                  q?.volume == null ? '—' : _fmt(q!.volume!, decimals: 1)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              ..._intervals.map((i) {
                final selected = i == _interval;
                return InkWell(
                  onTap: () {
                    setState(() => _interval = i);
                    _refreshAll();
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color:
                          selected ? ZsColors.panelHigh : Colors.transparent,
                      borderRadius: BorderRadius.circular(ZsRadii.sm),
                    ),
                    child: Text(i,
                        style: ZsText.dataSm.copyWith(
                            color: selected
                                ? ZsColors.text
                                : ZsColors.muted,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400)),
                  ),
                );
              }),
              const Spacer(),
              _chartTypeButton(ChartType.candles, Icons.candlestick_chart),
              _chartTypeButton(ChartType.line, Icons.show_chart),
              _chartTypeButton(ChartType.area, Icons.area_chart),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _refreshAll,
                icon: const Icon(Icons.refresh, size: 18),
                color: ZsColors.muted,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _chip('ZoneSight LoRA • Local Engine', ZsColors.gold),
              _chip('Binance Public Feed', ZsColors.cyan),
              if (_verdict != null)
                _chip(
                    'Signal: ${_verdict!.directionLabel}',
                    _verdict!.isNoTrade
                        ? ZsColors.muted
                        : _verdict!.direction == Direction.long
                            ? ZsColors.green
                            : ZsColors.red),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: ZsColors.chartBg,
                borderRadius: BorderRadius.circular(ZsRadii.md),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(ZsRadii.md),
                child: _loadingChart
                    ? const Center(child: CircularProgressIndicator())
                    : _feedError != null && _candles.isEmpty
                        ? Center(
                            child: Text(_feedError!,
                                style: ZsText.bodySm
                                    .copyWith(color: ZsColors.red)))
                        : CandleChart(
                            candles: _candles,
                            type: _chartType,
                            symbol: _symbol,
                            entry: _verdict?.entry,
                            takeProfit: _verdict?.takeProfit,
                            stopLoss: _verdict?.stopLoss,
                          ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (last != null)
            Wrap(
              spacing: 2,
              runSpacing: 4,
              children: [
                _ohlc('O:', last.open),
                _ohlc('H:', last.high),
                _ohlc('L:', last.low),
                _ohlc('C:', last.close),
              ],
            ),
        ],
      ),
    );
  }

  Widget _statCell(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        ZsCaps(label),
        Text(value, style: ZsText.dataSm.copyWith(fontSize: 13)),
      ],
    );
  }

  Widget _ohlc(String label, double v) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: ZsText.dataSm.copyWith(color: ZsColors.muted)),
          const SizedBox(width: 4),
          Text(_fmt(v), style: ZsText.dataSm),
        ],
      ),
    );
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        border: Border.all(color: color.withOpacity(0.4)),
        borderRadius: BorderRadius.circular(ZsRadii.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
              width: 5,
              height: 5,
              decoration:
                  BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(text, style: ZsText.caps.copyWith(color: color)),
        ],
      ),
    );
  }

  Widget _chartTypeButton(ChartType type, IconData icon) {
    final selected = _chartType == type;
    return IconButton(
      tooltip: type.name,
      onPressed: () => setState(() => _chartType = type),
      icon: Icon(icon, size: 18),
      color: selected ? ZsColors.gold : ZsColors.muted,
      visualDensity: VisualDensity.compact,
    );
  }

  // ----------------------------------------------------------------
  // Right column: Signal Engine + Execution Guardrails
  // ----------------------------------------------------------------
  Widget _rightColumn() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ZsPanel(
            padding: const EdgeInsets.all(ZsSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.psychology,
                        size: 19, color: ZsColors.gold),
                    const SizedBox(width: 6),
                    const Expanded(
                      child:
                          Text('Omnix AI Signal Engine', style: ZsText.titleSm),
                    ),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                          color: ZsColors.green, shape: BoxShape.circle),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ZsCaps('Local models • On-device only',
                    color: ZsColors.muted),
                const SizedBox(height: 12),
                if (_verdict == null)
                  Text(
                    'No analysis yet. Press Analyse to run the local AI on the live chart data.',
                    style: ZsText.bodySm.copyWith(color: ZsColors.muted),
                  )
                else
                  VerdictPanel(
                    verdict: _verdict!,
                    accountBalance: _settings.accountBalance,
                    sourceLabel: 'Price-data model',
                  ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _analysing ? null : _analyse,
                  icon: _analysing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: ZsColors.onGold))
                      : const Icon(Icons.bolt, size: 18),
                  label: Text(_verdict == null ? 'Analyse' : 'Analyse Again'),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(42),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: ZsSpace.md),
          _guardrailsPanel(),
        ],
      ),
    );
  }

  Widget _guardrailsPanel() {
    final lossUsed = _risk.realisedLossToday;
    final limit = _settings.dailyLossLimit;
    final fraction = limit > 0 ? (lossUsed / limit).clamp(0.0, 1.0) : 0.0;
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.tune, size: 18, color: ZsColors.cyan),
              const SizedBox(width: 6),
              const Expanded(
                child: Text('Execution Guardrails', style: ZsText.titleSm),
              ),
              const ZsBadge('Demo Mode', color: ZsColors.gold),
            ],
          ),
          const SizedBox(height: 12),
          _guardRow('Paper Balance',
              '\$${_fmt(_settings.accountBalance)} USDT'),
          _guardRow('Daily Loss Limit', '\$${_fmt(limit)}'),
          _guardRow('Loss Used Today', '\$${_fmt(lossUsed)}'),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: fraction.toDouble(),
              minHeight: 5,
              backgroundColor: ZsColors.panelHighest,
              valueColor: AlwaysStoppedAnimation<Color>(
                  fraction > 0.8 ? ZsColors.red : ZsColors.green),
            ),
          ),
          const SizedBox(height: 10),
          _guardRow('Open Positions', '${_positions.length} in journal'),
          _guardRow('Max Trades / Day', '${_settings.maxTradesPerDay}'),
          _guardRow('Confidence Gate',
              '${RiskCore.gateConfidence.toStringAsFixed(0)}%'),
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
            icon: const Icon(Icons.warning_amber, size: 18),
            label: Text(_risk.killSwitchActive
                ? 'Kill Switch Active — Tap to Reset'
                : 'Emergency Kill Switch'),
            style: ElevatedButton.styleFrom(
              backgroundColor: ZsColors.killBg,
              foregroundColor: ZsColors.killText,
              minimumSize: const Size.fromHeight(42),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _settings.liveTradingApproved
                ? 'Live trading approved in Settings. Demo is still the default execution mode.'
                : 'Demo mode. Live trading is locked in Settings.',
            style: ZsText.bodySm.copyWith(color: ZsColors.muted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _guardRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          Text(label, style: ZsText.bodySm.copyWith(color: ZsColors.muted)),
          const Spacer(),
          Text(value, style: ZsText.dataSm.copyWith(fontSize: 13)),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // Bottom panel: Open Positions / Execution Log tabs
  // ----------------------------------------------------------------
  Widget _bottomPanel() {
    return ZsPanel(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _bottomTabButton(
                  0, Icons.folder_open, 'Open Positions (${_positions.length})'),
              const SizedBox(width: 20),
              _bottomTabButton(1, Icons.receipt_long, 'Execution Log'),
              const Spacer(),
              TextButton.icon(
                onPressed: _init,
                icon: const Icon(Icons.refresh, size: 15),
                label: const Text('Refresh'),
              ),
            ],
          ),
          const Divider(height: 14),
          SizedBox(
            height: 86,
            child: _bottomTab == 0
                ? _positionsView()
                : _auditView(),
          ),
        ],
      ),
    );
  }

  Widget _bottomTabButton(int idx, IconData icon, String label) {
    final selected = _bottomTab == idx;
    return InkWell(
      onTap: () => setState(() => _bottomTab = idx),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? ZsColors.gold : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 16,
                color: selected ? ZsColors.gold : ZsColors.muted),
            const SizedBox(width: 6),
            Text(label,
                style: ZsText.bodySm.copyWith(
                    color: selected ? ZsColors.gold : ZsColors.muted,
                    fontWeight: FontWeight.w600,
                    fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _positionsView() {
    if (_positions.isEmpty) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text(
          'No open positions. Demo trades placed from Screenshot Analysis appear here.',
          style: ZsText.bodySm.copyWith(color: ZsColors.muted),
        ),
      );
    }
    return ListView(
      children: _positions.map((e) {
        final v = e.verdict;
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              SizedBox(
                  width: 96,
                  child: Text(v.symbol, style: ZsText.dataMd.copyWith(fontSize: 13))),
              SizedBox(
                width: 110,
                child: Text(v.directionLabel,
                    style: ZsText.bodySm.copyWith(
                        color: v.direction == Direction.long
                            ? ZsColors.green
                            : ZsColors.red,
                        fontWeight: FontWeight.w700)),
              ),
              Expanded(
                child: Text(
                    'Entry ${v.entry?.toStringAsFixed(2) ?? '—'}  •  '
                    'TP ${v.takeProfit?.toStringAsFixed(2) ?? '—'}  •  '
                    'SL ${v.stopLoss?.toStringAsFixed(2) ?? '—'}',
                    style: ZsText.dataSm),
              ),
              TextButton(
                onPressed: () async {
                  await _journal.updateOutcome(e.id, 'win', null);
                  await _init();
                },
                child: const Text('Mark Win'),
              ),
              TextButton(
                onPressed: () async {
                  await _journal.updateOutcome(e.id, 'loss', null);
                  await _init();
                },
                child: const Text('Mark Loss'),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _auditView() {
    if (_auditLines.isEmpty) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text('No decisions logged yet.',
            style: ZsText.bodySm.copyWith(color: ZsColors.muted)),
      );
    }
    return ListView(
      children: _auditLines
          .take(8)
          .map((l) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(l,
                    style: ZsText.dataSm.copyWith(
                        color: ZsColors.textVariant, fontSize: 11)),
              ))
          .toList(),
    );
  }
}
