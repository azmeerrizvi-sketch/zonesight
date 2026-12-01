import 'package:flutter/material.dart';

import '../models/research_brief.dart';
import '../services/local_ai_service.dart';
import '../services/market_data.dart';
import '../services/rag_service.dart';
import '../theme.dart';

/// Research screen (SPEC-v4 §14): pick or type an instrument and
/// generate ONE Market Research Brief — price snapshot, what's
/// happening, trend read, course-grounded strategy options, risks
/// & invalidation, and a one-line verdict.
///
/// The brief is research only. It never calls a trade; verdicts
/// stay with Screenshot Analysis / Terminal analysis + risk core.
class ResearchScreen extends StatefulWidget {
  const ResearchScreen({super.key});

  @override
  State<ResearchScreen> createState() => _ResearchScreenState();
}

class _ResearchScreenState extends State<ResearchScreen> {
  final _rag = RagService();
  final _ai = LocalAiService();
  final _market = MarketDataService();
  final _instrumentCtrl = TextEditingController(text: 'BTCUSDT');

  bool _loaded = false;
  bool _engineReady = false;
  bool _generating = false;
  ResearchBrief? _brief;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _rag.load();
    _engineReady = await _ai.textReady();
    if (mounted) setState(() => _loaded = true);
    // Start the bundled local engine in the background; briefs
    // are generated on this device only (own-model order,
    // 2026-11-29).
    _ai.ensureTextStarted().then((ok) {
      if (mounted) setState(() => _engineReady = ok);
    });
  }

  @override
  void dispose() {
    _instrumentCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate([String? preset]) async {
    final instrument =
        (preset ?? _instrumentCtrl.text).trim().toUpperCase();
    if (instrument.isEmpty || _generating) return;
    if (preset != null) _instrumentCtrl.text = preset;
    setState(() {
      _generating = true;
      _brief = null;
    });

    // Assemble the local context honestly: live price + candles
    // only for symbols with a real Binance feed; everything else
    // is labelled unavailable rather than invented (SPEC-v4 §14).
    String? priceLine;
    var priceSource = '';
    var trendData =
        'No live candle data is available for this instrument in the app.';
    if (MarketDataService.liveSymbols.contains(instrument)) {
      priceSource = 'Binance live feed';
      try {
        final quote = await _market.ticker(instrument);
        final candles = await _market.klines(
            symbol: instrument, interval: '1h', limit: 60);
        final sign = quote.changePct24h >= 0 ? '+' : '';
        priceLine = '${MarketDataService.labelFor(instrument)} — '
            '${quote.price.toStringAsFixed(2)} '
            '($sign${quote.changePct24h.toStringAsFixed(2)}% 24h)';
        if (candles.isNotEmpty) {
          var hi = candles.first.high;
          var lo = candles.first.low;
          for (final c in candles) {
            if (c.high > hi) hi = c.high;
            if (c.low < lo) lo = c.low;
          }
          final summary = candles
              .skip(candles.length > 20 ? candles.length - 20 : 0)
              .map((c) =>
                  '${c.open.toStringAsFixed(2)}, ${c.high.toStringAsFixed(2)}, '
                  '${c.low.toStringAsFixed(2)}, ${c.close.toStringAsFixed(2)}, '
                  '${c.volume.toStringAsFixed(1)}')
              .join('\n');
          trendData = 'Recent swing range over the last '
              '${candles.length} hourly candles: high ${hi.toStringAsFixed(2)}, '
              'low ${lo.toStringAsFixed(2)}. Last close '
              '${candles.last.close.toStringAsFixed(2)}.\n'
              'Recent candles (open, high, low, close, volume):\n$summary';
        }
      } catch (_) {
        // Safe error handling (SPEC-v4 §13 item 5): the brief goes
        // ahead with the gap labelled, never with invented data.
        priceLine = null;
        priceSource = 'Binance live feed could not be reached';
        trendData =
            'Live candle data could not be fetched for this instrument.';
      }
    } else {
      priceSource = 'No live feed for $instrument in the app yet — '
          'the live feed covers BTCUSDT, ETHUSDT and PAXGUSDT '
          '(tokenised gold) only.';
    }

    final passages = _rag.retrieve(
        '$instrument trend strategy support resistance liquidity risk');
    final brief = await _ai.generateResearchBrief(
      instrument: instrument,
      priceLine: priceLine,
      priceSource: priceSource,
      trendData: trendData,
      ragPassages:
          passages.map((p) => '[${p.concept}] ${p.text}').toList(),
      // No news API is wired yet (SPEC-v4 §14): passing null makes
      // the brief state plainly that live news could not be
      // fetched instead of inventing headlines.
      newsContext: null,
    );
    if (!mounted) return;
    setState(() {
      _generating = false;
      _brief = brief;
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
            ZsScreenBand(
              eyebrow: 'Market Research • Local Brief',
              title: 'Research',
              subtitle: _engineReady
                  ? 'One brief per instrument: price, what is happening, trend, course-grounded strategies and risks — generated on this device.'
                  : 'The local AI engine is not running — briefs are generated on this device only; check Settings → AI Engine.',
              trailing: ZsBadge(
                _engineReady ? 'Local Model Ready' : 'Engine Offline',
                color: _engineReady ? ZsColors.green : ZsColors.red,
                dot: true,
              ),
            ),
            ZsPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ZsSectionTitle('Generate a Brief'),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _instrumentCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Instrument',
                            hintText: 'BTCUSDT, XAUUSD, AAPL…',
                          ),
                          onSubmitted: (_) => _generate(),
                        ),
                      ),
                      const SizedBox(width: 16),
                      ElevatedButton(
                        onPressed: _generating ? null : () => _generate(),
                        child: _generating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.black))
                            : const Text('Generate Brief'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final s in MarketDataService.liveSymbols)
                        OutlinedButton(
                          onPressed:
                              _generating ? null : () => _generate(s),
                          child: Text(MarketDataService.labelFor(s)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (_brief != null) ...[
              const SizedBox(height: 16),
              _briefPanel(_brief!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _briefPanel(ResearchBrief brief) {
    if (!brief.available) {
      return ZsPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ZsSectionTitle('Brief not generated'),
            const SizedBox(height: 8),
            Text(brief.unavailableReason ?? 'No brief was produced.',
                style: const TextStyle(fontSize: 13)),
          ],
        ),
      );
    }
    return ZsPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ZsSectionTitle(brief.instrument,
              trailing: brief.generatedAt == null
                  ? null
                  : Text(
                      'Generated '
                      '${brief.generatedAt!.hour.toString().padLeft(2, '0')}:'
                      '${brief.generatedAt!.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                          color: ZsColors.muted, fontSize: 11))),
          const SizedBox(height: 6),
          if (brief.priceLine != null)
            Text(brief.priceLine!,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700))
          else
            Text(brief.priceSource,
                style: const TextStyle(
                    color: ZsColors.muted, fontSize: 12)),
          if (brief.priceLine != null)
            Text(brief.priceSource,
                style: const TextStyle(
                    color: ZsColors.muted, fontSize: 11)),
          const Divider(height: 24),
          _section('What\'s happening', brief.whatsHappening,
              note: brief.newsAvailable
                  ? null
                  : 'Live news is not connected in the app yet — '
                      'nothing above is presented as current news.'),
          _section('Trend read', brief.trendRead),
          if (brief.strategies.isNotEmpty) ...[
            const Text('Strategy options',
                style: TextStyle(
                    color: ZsColors.gold,
                    fontWeight: FontWeight.w700,
                    fontSize: 13)),
            const SizedBox(height: 6),
            ...brief.strategies.map((s) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.idea, style: const TextStyle(fontSize: 13)),
                      if (s.courseBasis.isNotEmpty)
                        Text('Course basis: ${s.courseBasis}',
                            style: const TextStyle(
                                color: ZsColors.muted, fontSize: 12)),
                    ],
                  ),
                )),
            const SizedBox(height: 6),
          ],
          if (brief.risks.isNotEmpty) ...[
            const Text('Risks & invalidation',
                style: TextStyle(
                    color: ZsColors.gold,
                    fontWeight: FontWeight.w700,
                    fontSize: 13)),
            const SizedBox(height: 6),
            ...brief.risks.map((r) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• ',
                          style: TextStyle(color: ZsColors.muted)),
                      Expanded(
                          child: Text(r,
                              style: const TextStyle(fontSize: 13))),
                    ],
                  ),
                )),
            const SizedBox(height: 10),
          ],
          if (brief.verdict.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ZsColors.panelAlt,
                border: Border.all(
                    color: ZsColors.gold.withOpacity(0.4)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Verdict',
                      style: TextStyle(
                          color: ZsColors.gold,
                          fontWeight: FontWeight.w700,
                          fontSize: 13)),
                  const SizedBox(height: 4),
                  Text(brief.verdict,
                      style: const TextStyle(fontSize: 13)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'A brief never calls a trade. For a verdict, run '
              'Screenshot Analysis or a Terminal analysis — the '
              'risk core and the 90% gate decide.',
              style: TextStyle(color: ZsColors.muted, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  Widget _section(String title, String body, {String? note}) {
    if (body.isEmpty && note == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  color: ZsColors.gold,
                  fontWeight: FontWeight.w700,
                  fontSize: 13)),
          const SizedBox(height: 6),
          if (body.isNotEmpty)
            Text(body, style: const TextStyle(fontSize: 13)),
          if (note != null) ...[
            const SizedBox(height: 4),
            Text(note,
                style: const TextStyle(
                    color: ZsColors.muted, fontSize: 11)),
          ],
        ],
      ),
    );
  }
}
