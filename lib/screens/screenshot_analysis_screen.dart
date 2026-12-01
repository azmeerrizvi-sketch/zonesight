import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/trade_verdict.dart';
import '../services/local_ai_service.dart';
import '../services/journal_store.dart';
import '../services/market_data.dart';
import '../services/rag_service.dart';
import '../services/settings_store.dart';
import '../theme.dart';
import '../widgets/verdict_panel.dart';

/// AI Screenshot Analysis — rebuilt to the user's approved Stitch
/// design: header band, drop zone + annotated chart on the left,
/// "Execution Synthesis" verdict panel on the right.
///
/// The image is analysed by the local vision model on this device
/// only. The design's decorative feature chips (OCR extractor,
/// scan IDs, accuracy stats) are not drawn — no such features or
/// numbers exist in the product.
class ScreenshotAnalysisScreen extends StatefulWidget {
  const ScreenshotAnalysisScreen({super.key});

  @override
  State<ScreenshotAnalysisScreen> createState() =>
      _ScreenshotAnalysisScreenState();
}

class _ScreenshotAnalysisScreenState extends State<ScreenshotAnalysisScreen> {
  final _ai = LocalAiService();
  final _rag = RagService();
  final _journal = JournalStore();
  final _settings = SettingsStore();
  final _market = MarketDataService();

  Uint8List? _imageBytes;
  String? _fileName;
  TradeVerdict? _verdict;
  bool _analysing = false;
  bool _engineReady = false;
  String _symbol = 'BTCUSDT';
  String _timeframe = '15m';
  String? _status;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _settings.load();
    await _rag.load();
    _engineReady = await _ai.visionReady();
    if (mounted) setState(() {});
    // Start the bundled local engine in the background; the
    // Analyse button enables when it reports healthy. Charts are
    // analysed on this device only (own-model order, 2026-11-29).
    _ai.ensureVisionStarted().then((ok) {
      if (mounted) setState(() => _engineReady = ok);
    });
  }

  Future<void> _pickImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    if (file.bytes == null) return;
    if (file.bytes!.lengthInBytes > 10 * 1024 * 1024) {
      setState(
          () => _status = 'Image is larger than 10 MB. Pick a smaller file.');
      return;
    }
    setState(() {
      _imageBytes = file.bytes;
      _fileName = file.name;
      _verdict = null;
      _status = null;
    });
  }

  Future<void> _pasteFromClipboard() async {
    // Flutter's Clipboard API does not expose image data on desktop.
    // Honest state instead of a fake paste.
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    setState(() {
      _status = data?.text != null
          ? 'Clipboard holds text, not an image. Use Upload Chart Screenshot to analyse an image.'
          : 'Clipboard image paste is not supported on this platform yet. Use Upload Chart Screenshot instead.';
    });
  }

  Future<void> _analyse() async {
    if (_imageBytes == null || _analysing) return;
    setState(() {
      _analysing = true;
      _status = null;
    });
    String? liveContext;
    try {
      final quote = await _market.ticker(_symbol);
      liveContext =
          '$_symbol last price ${quote.price.toStringAsFixed(2)} (24h ${quote.changePct24h.toStringAsFixed(2)}%)';
    } catch (_) {
      liveContext = null;
    }
    final passages = _rag.retrieve('$_symbol trend structure order block');
    final rawVerdict = await _ai.analyseChart(
      imageBytes: _imageBytes!,
      symbol: _symbol,
      timeframe: _timeframe,
      ragPassages: passages.map((p) => p.text).toList(),
      livePriceContext: liveContext,
      riskPct: _settings.riskPctPerTrade,
    );
    // Risk core decides what is shown (v7): every displayed plan
    // number is computed from the model's levels; a structurally
    // invalid plan becomes NO TRADE.
    final verdict =
        rawVerdict.reconciled(accountBalance: _settings.accountBalance);
    if (!mounted) return;
    setState(() {
      _verdict = verdict;
      _analysing = false;
    });
    await _journal.logDecision(
        'Screenshot analysis $_symbol $_timeframe: ${verdict.directionLabel} '
        'confidence ${verdict.confidence.toStringAsFixed(0)}%');
  }

  Future<void> _placeDemoTrade() async {
    if (_verdict == null || _verdict!.isNoTrade) return;
    await _journal.addVerdict(_verdict!);
    await _journal.logDecision(
        'Demo trade placed: ${_verdict!.symbol} ${_verdict!.directionLabel} '
        'entry ${_verdict!.entry} TP ${_verdict!.takeProfit} '
        'SL ${_verdict!.stopLoss}');
    if (!mounted) return;
    setState(() => _status = 'Demo trade saved to the Journal.');
  }

  Future<void> _saveToJournal() async {
    if (_verdict == null) return;
    await _journal.addVerdict(_verdict!);
    if (!mounted) return;
    setState(() => _status = 'Verdict saved to the Journal.');
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ZsScreenBand(
              eyebrow: 'Local Vision Engine • On-Device',
              title: 'AI Chart Screenshot Analysis',
              subtitle:
                  'Upload any chart screenshot from TradingView, MT4/5, or Binance. The local vision model reads the chart and the risk core checks the plan — the image never leaves this device.',
              trailing: ZsBadge(
                _engineReady ? 'Vision Engine Ready' : 'Engine Starting',
                color: _engineReady ? ZsColors.green : ZsColors.gold,
                dot: true,
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _dropZone(),
                      const SizedBox(height: ZsSpace.md),
                      _targetRow(),
                      if (_imageBytes != null) ...[
                        const SizedBox(height: ZsSpace.md),
                        _annotatedChart(),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: ZsSpace.md),
                Expanded(flex: 5, child: _verdictPanel()),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _targetRow() {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Row(
        children: [
          Expanded(child: _symbolField()),
          const SizedBox(width: ZsSpace.md),
          Expanded(child: _timeframeField()),
        ],
      ),
    );
  }

  Widget _symbolField() {
    return DropdownButtonFormField<String>(
      value: _symbol,
      decoration: const InputDecoration(labelText: 'Symbol', isDense: true),
      items: const [
        DropdownMenuItem(value: 'BTCUSDT', child: Text('BTCUSDT')),
        DropdownMenuItem(value: 'ETHUSDT', child: Text('ETHUSDT')),
        DropdownMenuItem(value: 'PAXGUSDT', child: Text('PAXGUSDT')),
        DropdownMenuItem(value: 'XAUUSD', child: Text('XAUUSD')),
        DropdownMenuItem(value: 'EURUSD', child: Text('EURUSD')),
      ],
      onChanged: (v) => setState(() => _symbol = v ?? 'BTCUSDT'),
    );
  }

  Widget _timeframeField() {
    return DropdownButtonFormField<String>(
      value: _timeframe,
      decoration: const InputDecoration(labelText: 'Timeframe', isDense: true),
      items: const [
        DropdownMenuItem(value: '1m', child: Text('1m')),
        DropdownMenuItem(value: '5m', child: Text('5m')),
        DropdownMenuItem(value: '15m', child: Text('15m')),
        DropdownMenuItem(value: '1h', child: Text('1h')),
        DropdownMenuItem(value: '4h', child: Text('4h')),
        DropdownMenuItem(value: '1d', child: Text('1d')),
      ],
      onChanged: (v) => setState(() => _timeframe = v ?? '15m'),
    );
  }

  Widget _dropZone() {
    return ZsPanel(
      color: ZsColors.panelAlt,
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: ZsColors.panelHigh,
              borderRadius: BorderRadius.circular(ZsRadii.lg),
            ),
            child: const Icon(Icons.cloud_upload_outlined,
                size: 28, color: ZsColors.gold),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              Text('Drag & Drop chart image here, or ',
                  style: ZsText.titleSm.copyWith(fontSize: 15)),
              InkWell(
                onTap: _pickImage,
                child: Text('Browse',
                    style: ZsText.titleSm.copyWith(
                        fontSize: 15,
                        color: ZsColors.gold,
                        decoration: TextDecoration.underline,
                        decorationColor: ZsColors.gold)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const ZsCaps(
              'Supports PNG, JPG, WebP • Max 10 MB • Processed locally'),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _pickImage,
                  icon: const Icon(Icons.upload_file, size: 18),
                  label: Text(
                    _fileName ?? 'Upload Chart Screenshot',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: ZsSpace.md),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pasteFromClipboard,
                  icon: const Icon(Icons.content_paste, size: 18),
                  label: const Text('Paste from Clipboard'),
                ),
              ),
            ],
          ),
          const SizedBox(height: ZsSpace.md),
          ElevatedButton(
            onPressed: (_imageBytes == null || _analysing || !_engineReady)
                ? null
                : _analyse,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
            ),
            child: _analysing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: ZsColors.onGold))
                : const Text('Analyse'),
          ),
        ],
      ),
    );
  }

  Widget _verdictPanel() {
    final v = _verdict;
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ZsCaps('AI Vision Model Verdict', color: ZsColors.gold),
                    const SizedBox(height: 4),
                    Text('Execution Synthesis', style: ZsText.headlineMd),
                  ],
                ),
              ),
              if (v != null)
                ZsBadge(
                  v.isNoTrade
                      ? 'No Trade'
                      : v.direction == Direction.long
                          ? 'Strong Long'
                          : 'Strong Short',
                  color: v.isNoTrade
                      ? ZsColors.muted
                      : v.direction == Direction.long
                          ? ZsColors.green
                          : ZsColors.red,
                  dot: true,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Target: $_symbol • $_timeframe',
              style: ZsText.bodySm.copyWith(color: ZsColors.muted)),
          const SizedBox(height: 12),
          if (!_engineReady)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: ZsColors.gold.withOpacity(0.08),
                border: Border.all(color: ZsColors.gold.withOpacity(0.4)),
                borderRadius: BorderRadius.circular(ZsRadii.md),
              ),
              child: Text(
                'The local AI engine is starting or is not running. Charts are analysed on this device only — without the engine, no verdict is produced.',
                style: ZsText.bodySm,
              ),
            )
          else if (v == null)
            Text(
              'Upload a chart screenshot and press Analyse. The AI returns direction, entry, take profit, stop loss, risk, R:R, confidence and reasons — or NO TRADE.',
              style: ZsText.bodySm.copyWith(color: ZsColors.muted),
            )
          else
            VerdictPanel(
              verdict: v,
              accountBalance: _settings.accountBalance,
              showActions: true,
              sourceLabel: 'Vision model',
              onPlaceDemoTrade: _placeDemoTrade,
              onSaveToJournal: _saveToJournal,
            ),
          if (_status != null) ...[
            const SizedBox(height: 10),
            Text(_status!,
                style: ZsText.bodySm.copyWith(color: ZsColors.muted)),
          ],
        ],
      ),
    );
  }

  Widget _annotatedChart() {
    final v = _verdict;
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                    color: ZsColors.green, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text('$_symbol • $_timeframe',
                  style: ZsText.dataSm.copyWith(fontWeight: FontWeight.w600)),
              const Spacer(),
              const ZsCaps('Local Vision • On-Device'),
            ],
          ),
          const SizedBox(height: 10),
          Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(ZsRadii.md),
                child: Image.memory(_imageBytes!, fit: BoxFit.contain),
              ),
              if (v != null && !v.isNoTrade)
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      // Marker rows are positioned proportionally; the
                      // exact price scale of an arbitrary screenshot
                      // is unknown, so markers sit at fixed chart
                      // bands labelled with the verdict levels.
                      return Stack(
                        children: [
                          Positioned(
                            left: 12,
                            top: constraints.maxHeight * 0.42,
                            child: _marker(
                                'IN — Entry Here (${v.entry})', ZsColors.green),
                          ),
                          Positioned(
                            left: 12,
                            top: constraints.maxHeight * 0.18,
                            child: _marker(
                                'OUT — Exit Here (${v.takeProfit})',
                                ZsColors.cyan),
                          ),
                          Positioned(
                            left: 12,
                            top: constraints.maxHeight * 0.78,
                            child:
                                _marker('SL (${v.stopLoss})', ZsColors.red),
                          ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _marker(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(ZsRadii.sm),
      ),
      child: Text(text,
          style: ZsText.bodySm.copyWith(
              color: Colors.black, fontWeight: FontWeight.w700)),
    );
  }
}
