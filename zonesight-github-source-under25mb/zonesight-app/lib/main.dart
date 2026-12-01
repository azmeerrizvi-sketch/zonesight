import 'dart:async';

import 'package:flutter/material.dart';

import 'screens/browser_trading_screen.dart';
import 'screens/journal_screen.dart';
import 'screens/learn_screen.dart';
import 'screens/research_screen.dart';
import 'screens/risk_screen.dart';
import 'screens/screenshot_analysis_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/terminal_screen.dart';
import 'services/local_ai_service.dart';
import 'services/market_data.dart';
import 'theme.dart';

void main() {
  runApp(const ZoneSightApp());
}

/// Navigation — labels and icons follow the approved design's
/// sidebar exactly.
enum NavItem {
  terminal('Terminal', Icons.candlestick_chart),
  screenshot('Screenshot Analysis', Icons.center_focus_strong),
  research('Research', Icons.analytics),
  browser('Browser Trading', Icons.public),
  risk('Risk Management', Icons.shield),
  learn('Learn / Ask AI', Icons.smart_toy),
  journal('Trading Journal', Icons.menu_book),
  settings('System Settings', Icons.tune);

  const NavItem(this.label, this.icon);
  final String label;
  final IconData icon;
}

class ZoneSightApp extends StatefulWidget {
  const ZoneSightApp({super.key});

  @override
  State<ZoneSightApp> createState() => _ZoneSightAppState();
}

class _ZoneSightAppState extends State<ZoneSightApp> {
  bool _showSplash = true;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ZoneSight AI by Omnix Global',
      debugShowCheckedModeBanner: false,
      theme: ZsTheme.dark,
      home: _showSplash
          ? SplashScreen(onDone: () => setState(() => _showSplash = false))
          : const MainShell(),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  NavItem _current = NavItem.terminal;
  final _market = MarketDataService();
  final _ai = LocalAiService();
  List<TickerQuote> _tickers = [];
  bool _feedOk = false;
  bool? _engineOk;
  Timer? _clock;
  DateTime _nowUtc = DateTime.now().toUtc();

  @override
  void initState() {
    super.initState();
    _loadTickers();
    _checkEngine();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _nowUtc = DateTime.now().toUtc());
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _loadTickers() async {
    try {
      final tickers = await _market.tickers(MarketDataService.liveSymbols);
      if (!mounted) return;
      setState(() {
        _tickers = tickers;
        _feedOk = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _feedOk = false);
    }
  }

  Future<void> _checkEngine() async {
    final vision = await _ai.visionReady();
    final text = await _ai.textReady();
    if (!mounted) return;
    setState(() => _engineOk = vision || text);
  }

  Widget _screenFor(NavItem item) {
    switch (item) {
      case NavItem.terminal:
        return const TerminalScreen();
      case NavItem.screenshot:
        return const ScreenshotAnalysisScreen();
      case NavItem.research:
        return const ResearchScreen();
      case NavItem.browser:
        return const BrowserTradingScreen();
      case NavItem.risk:
        return const RiskScreen();
      case NavItem.learn:
        return const LearnScreen();
      case NavItem.journal:
        return const JournalScreen();
      case NavItem.settings:
        return const SettingsScreen();
    }
  }

  String _displaySymbol(String symbol) {
    switch (symbol) {
      case 'BTCUSDT':
        return 'BTC/USD';
      case 'ETHUSDT':
        return 'ETH/USD';
      case 'PAXGUSDT':
        return 'PAXG/USD';
      default:
        return symbol;
    }
  }

  String _fmtPrice(double v) {
    final s = v.toStringAsFixed(2);
    final parts = s.split('.');
    final intPart = parts[0];
    final buf = StringBuffer();
    for (var i = 0; i < intPart.length; i++) {
      if (i > 0 && (intPart.length - i) % 3 == 0) buf.write(',');
      buf.write(intPart[i]);
    }
    return '\$${buf.toString()}.${parts[1]}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          _sidebar(),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _topBar(),
                Expanded(child: _screenFor(_current)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // Sidebar (256px, as drawn): brand block, labelled nav, feed +
  // account footer.
  // ----------------------------------------------------------------
  Widget _sidebar() {
    return Container(
      width: 256,
      decoration: const BoxDecoration(
        color: ZsColors.panel,
        border: Border(right: BorderSide(color: ZsColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Image.asset('assets/images/zonesight_logo.png',
                        width: 32, height: 32),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ZoneSight AI',
                              style: TextStyle(
                                  fontFamily: ZsText.uiFont,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  height: 1.1,
                                  color: ZsColors.text)),
                          Text('OMNIX GLOBAL',
                              style: TextStyle(
                                  fontFamily: ZsText.monoFont,
                                  fontSize: 10,
                                  letterSpacing: 0.8,
                                  fontWeight: FontWeight.w600,
                                  color: ZsColors.gold)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const ZsBadge('Local Engine', color: ZsColors.cyan, dot: true),
                    const Spacer(),
                    Text('v1.0.0', style: ZsText.dataSm.copyWith(color: ZsColors.muted)),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          const SizedBox(height: 8),
          ...NavItem.values.map((item) {
            final selected = item == _current;
            return InkWell(
              onTap: () => setState(() => _current = item),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                decoration: BoxDecoration(
                  color: selected ? ZsColors.panelHigh : Colors.transparent,
                  borderRadius: BorderRadius.circular(ZsRadii.md),
                  border: Border(
                    left: BorderSide(
                      color: selected ? ZsColors.gold : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(item.icon,
                        size: 18,
                        color: selected ? ZsColors.gold : ZsColors.textVariant),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(item.label,
                          style: TextStyle(
                              fontFamily: ZsText.uiFont,
                              fontSize: 14,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w400,
                              color: selected
                                  ? ZsColors.gold
                                  : ZsColors.textVariant)),
                    ),
                  ],
                ),
              ),
            );
          }),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: ZsColors.background,
              border: Border(top: BorderSide(color: ZsColors.border)),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _feedOk ? ZsColors.green : ZsColors.red,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const ZsCaps('Binance Feed'),
                      const Spacer(),
                      Text(_feedOk ? 'ONLINE' : 'OFFLINE',
                          style: ZsText.dataSm.copyWith(
                              color: _feedOk ? ZsColors.green : ZsColors.red,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: ZsColors.panelAlt,
                    borderRadius: BorderRadius.circular(ZsRadii.md),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          color: ZsColors.gold,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.person,
                            size: 16, color: ZsColors.onGold),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ZoneSight AI',
                                style: TextStyle(
                                    fontFamily: ZsText.uiFont,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: ZsColors.text)),
                            Text('ON-DEVICE • NO ACCOUNT',
                                style: TextStyle(
                                    fontFamily: ZsText.monoFont,
                                    fontSize: 9,
                                    letterSpacing: 0.6,
                                    color: ZsColors.muted)),
                          ],
                        ),
                      ),
                      const ZsBadge('Demo', color: ZsColors.gold),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // Top bar (56px, as drawn): live tickers, engine pill, Ask AI box,
  // UTC clock, refresh, avatar.
  // ----------------------------------------------------------------
  Widget _topBar() {
    final hh = _nowUtc.hour.toString().padLeft(2, '0');
    final mm = _nowUtc.minute.toString().padLeft(2, '0');
    final ss = _nowUtc.second.toString().padLeft(2, '0');
    return Container(
      height: 56,
      decoration: const BoxDecoration(
        color: ZsColors.panel,
        border: Border(bottom: BorderSide(color: ZsColors.border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (_tickers.isEmpty)
                    Text(
                        _feedOk
                            ? 'Loading prices…'
                            : 'Live feed not connected',
                        style: ZsText.dataSm.copyWith(color: ZsColors.muted))
                  else
                    ..._tickers.asMap().entries.expand((e) sync* {
                      final q = e.value;
                      final up = q.changePct24h >= 0;
                      yield Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_displaySymbol(q.symbol),
                              style: ZsText.dataSm
                                  .copyWith(color: ZsColors.muted)),
                          const SizedBox(width: 6),
                          Text(_fmtPrice(q.price),
                              style: ZsText.dataSm.copyWith(
                                  color: ZsColors.text,
                                  fontWeight: FontWeight.w500)),
                          const SizedBox(width: 6),
                          Text(
                              '${up ? '+' : ''}${q.changePct24h.toStringAsFixed(2)}%',
                              style: ZsText.dataSm.copyWith(
                                  color:
                                      up ? ZsColors.green : ZsColors.red)),
                        ],
                      );
                      if (e.key < _tickers.length - 1) {
                        yield const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 14),
                          child: Text('|',
                              style: TextStyle(color: ZsColors.border)),
                        );
                      }
                    }),
                  const SizedBox(width: 20),
                  if (_engineOk != null)
                    ZsBadge(
                      _engineOk!
                          ? 'AI Engine: Active'
                          : 'AI Engine: Offline',
                      color: _engineOk! ? ZsColors.gold : ZsColors.red,
                      dot: true,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Ask AI entry — the design's query box; opens Learn / Ask AI.
          InkWell(
            onTap: () => setState(() => _current = NavItem.learn),
            borderRadius: BorderRadius.circular(ZsRadii.md),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: ZsColors.background,
                border: Border.all(color: ZsColors.border),
                borderRadius: BorderRadius.circular(ZsRadii.md),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.search, size: 16, color: ZsColors.muted),
                  const SizedBox(width: 6),
                  Text('Omnix AI Query…',
                      style: ZsText.bodySm.copyWith(color: ZsColors.muted)),
                  const SizedBox(width: 24),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: ZsColors.panelHigh,
                      border: Border.all(color: ZsColors.border),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text('⌘K',
                        style: ZsText.caps.copyWith(color: ZsColors.muted)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi, size: 16, color: ZsColors.cyan),
              const SizedBox(width: 6),
              Text('UTC $hh:$mm:$ss',
                  style: ZsText.dataSm.copyWith(color: ZsColors.textVariant)),
            ],
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Refresh prices',
            onPressed: () {
              _loadTickers();
              _checkEngine();
            },
            icon: const Icon(Icons.refresh, size: 18),
            color: ZsColors.muted,
          ),
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(
              color: ZsColors.gold,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person, size: 18, color: ZsColors.onGold),
          ),
        ],
      ),
    );
  }
}
