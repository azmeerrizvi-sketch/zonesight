import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../models/trade_verdict.dart';
import '../services/journal_store.dart';
import '../theme.dart';

/// Trading Journal — rebuilt to the user's approved Stitch
/// design: stat cards, cumulative result curve, performance
/// breakdown and the detailed history table.
///
/// Every number is computed from the stored journal entries —
/// win rate, net R, profit factor (in R), average planned R:R and
/// max drawdown of the cumulative-R curve. The design's "AI Edge
/// & Mistake Analysis" (a §15 feature, not yet built) is replaced
/// by a factual per-symbol breakdown; nothing is invented.
class JournalScreen extends StatefulWidget {
  const JournalScreen({super.key});

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  final _journal = JournalStore();
  bool _loaded = false;
  String _filter = 'ALL';
  String? _note;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _journal.load();
    if (mounted) setState(() => _loaded = true);
  }

  List<JournalEntry> get _marked => _journal.entries
      .where((e) => e.outcome == 'win' || e.outcome == 'loss')
      .toList();

  /// Cumulative R over marked entries, oldest first.
  List<double> get _cumR {
    final sorted = [..._marked]
      ..sort((a, b) => a.savedAt.compareTo(b.savedAt));
    final out = <double>[];
    var sum = 0.0;
    for (final e in sorted) {
      if (e.outcomeR != null) {
        sum += e.outcomeR!;
        out.add(sum);
      }
    }
    return out;
  }

  double? get _profitFactor {
    var winR = 0.0;
    var lossR = 0.0;
    for (final e in _marked) {
      final r = e.outcomeR;
      if (r == null) continue;
      if (r > 0) winR += r;
      if (r < 0) lossR += -r;
    }
    if (lossR <= 0) return null;
    return winR / lossR;
  }

  double? get _avgPlannedRr {
    final values = _journal.entries
        .map((e) => e.verdict.riskReward)
        .whereType<double>()
        .toList();
    if (values.isEmpty) return null;
    return values.reduce((a, b) => a + b) / values.length;
  }

  double? get _maxDrawdownR {
    final curve = _cumR;
    if (curve.length < 2) return null;
    var peak = curve.first;
    var maxDd = 0.0;
    for (final v in curve) {
      if (v > peak) peak = v;
      final dd = peak - v;
      if (dd > maxDd) maxDd = dd;
    }
    return maxDd;
  }

  /// Per-symbol total R (marked entries only).
  Map<String, double> get _symbolR {
    final map = <String, double>{};
    for (final e in _marked) {
      if (e.outcomeR == null) continue;
      map[e.verdict.symbol] =
          (map[e.verdict.symbol] ?? 0) + e.outcomeR!;
    }
    return map;
  }

  Future<void> _exportCsv() async {
    try {
      final buf = StringBuffer(
          'date,symbol,direction,entry,take_profit,stop_loss,rr,confidence,outcome,outcome_r\n');
      for (final e in _journal.entries) {
        final v = e.verdict;
        buf.writeln([
          e.savedAt.toIso8601String(),
          v.symbol,
          v.direction.name,
          v.entry ?? '',
          v.takeProfit ?? '',
          v.stopLoss ?? '',
          v.riskReward?.toStringAsFixed(2) ?? '',
          v.confidence.toStringAsFixed(0),
          e.outcome ?? '',
          e.outcomeR ?? '',
        ].join(','));
      }
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/zonesight_journal_export.csv');
      await file.writeAsString(buf.toString());
      if (mounted) {
        setState(() => _note = 'Exported to ${file.path}');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _note = 'Export is not available on this platform.');
      }
    }
  }

  Future<void> _manualEntry() async {
    final symbolCtrl = TextEditingController(text: 'BTCUSDT');
    final entryCtrl = TextEditingController();
    final tpCtrl = TextEditingController();
    final slCtrl = TextEditingController();
    final confCtrl = TextEditingController(text: '80');
    var direction = Direction.long;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: ZsColors.panel,
          title: const Text('Manual Journal Entry'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: symbolCtrl,
                    decoration: const InputDecoration(labelText: 'Symbol')),
                const SizedBox(height: 8),
                DropdownButtonFormField<Direction>(
                  value: direction,
                  decoration: const InputDecoration(labelText: 'Direction'),
                  items: const [
                    DropdownMenuItem(
                        value: Direction.long, child: Text('LONG')),
                    DropdownMenuItem(
                        value: Direction.short, child: Text('SHORT')),
                  ],
                  onChanged: (v) =>
                      setLocal(() => direction = v ?? Direction.long),
                ),
                const SizedBox(height: 8),
                TextField(
                    controller: entryCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Entry')),
                const SizedBox(height: 8),
                TextField(
                    controller: tpCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'Take profit')),
                const SizedBox(height: 8),
                TextField(
                    controller: slCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'Stop loss')),
                const SizedBox(height: 8),
                TextField(
                    controller: confCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'Confidence %')),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save Entry')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final verdict = TradeVerdict(
      direction: direction,
      symbol: symbolCtrl.text.trim().toUpperCase(),
      timeframe: 'manual',
      entry: double.tryParse(entryCtrl.text.trim()),
      takeProfit: double.tryParse(tpCtrl.text.trim()),
      stopLoss: double.tryParse(slCtrl.text.trim()),
      confidence: double.tryParse(confCtrl.text.trim()) ?? 0,
      reasons: const ['Manual journal entry'],
    );
    await _journal.addVerdict(verdict);
    await _init();
    if (mounted) setState(() => _note = 'Manual entry saved.');
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    final entries = _journal.entries;
    final marked = _marked;
    final wins = marked.where((e) => e.outcome == 'win').length;
    final losses = marked.where((e) => e.outcome == 'loss').length;
    final winRate = _journal.winRate;
    final totalR = _journal.totalR;
    final pf = _profitFactor;
    final avgRr = _avgPlannedRr;
    final maxDd = _maxDrawdownR;

    final filtered = entries.where((e) {
      if (_filter == 'WINS') return e.outcome == 'win';
      if (_filter == 'LOSSES') return e.outcome == 'loss';
      return true;
    }).toList();

    return Padding(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ZsScreenBand(
            eyebrow: 'Audit & Execution Intelligence',
            title: 'Quantitative Trading Journal & Performance',
            subtitle:
                'Audit log of manual and AI-executed demo trades with performance computed from your marked outcomes.',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  onPressed: _exportCsv,
                  icon: const Icon(Icons.download, size: 16),
                  label: const Text('Export CSV'),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _manualEntry,
                  icon: const Icon(Icons.add_circle_outline, size: 16),
                  label: const Text('Manual Entry'),
                ),
              ],
            ),
          ),
          if (_note != null) ...[
            Text(_note!,
                style: ZsText.bodySm.copyWith(color: ZsColors.muted)),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: _statCard('Win Rate',
                    winRate == null ? '—' : '${winRate.toStringAsFixed(1)}%',
                    '$wins Won • $losses Lost', ZsColors.green),
              ),
              const SizedBox(width: ZsSpace.md),
              Expanded(
                child: _statCard(
                    'Net Result (R)',
                    totalR == null
                        ? '—'
                        : '${totalR >= 0 ? '+' : ''}${totalR.toStringAsFixed(2)} R',
                    '${marked.length} marked trades',
                    (totalR ?? 0) >= 0 ? ZsColors.green : ZsColors.red),
              ),
              const SizedBox(width: ZsSpace.md),
              Expanded(
                child: _statCard('Profit Factor',
                    pf == null ? '—' : pf.toStringAsFixed(2),
                    'Gross win R ÷ gross loss R', ZsColors.gold),
              ),
              const SizedBox(width: ZsSpace.md),
              Expanded(
                child: _statCard(
                    'Avg Planned R:R',
                    avgRr == null ? '—' : '1 : ${avgRr.toStringAsFixed(1)}',
                    'From saved verdict levels', ZsColors.cyan),
              ),
              const SizedBox(width: ZsSpace.md),
              Expanded(
                child: _statCard(
                    'Max Drawdown (R)',
                    maxDd == null ? '—' : '-${maxDd.toStringAsFixed(2)} R',
                    'Peak-to-valley of the R curve', ZsColors.red),
              ),
            ],
          ),
          const SizedBox(height: ZsSpace.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 7, child: _curvePanel()),
              const SizedBox(width: ZsSpace.md),
              Expanded(flex: 5, child: _breakdownPanel()),
            ],
          ),
          const SizedBox(height: ZsSpace.md),
          Expanded(child: _tablePanel(filtered)),
        ],
      ),
    );
  }

  Widget _statCard(String label, String value, String sub, Color color) {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ZsCaps(label),
          const SizedBox(height: 6),
          Text(value, style: ZsText.dataLg.copyWith(color: color, fontSize: 22)),
          const SizedBox(height: 4),
          Text(sub,
              style: ZsText.bodySm.copyWith(color: ZsColors.textVariant)),
        ],
      ),
    );
  }

  Widget _curvePanel() {
    final curve = _cumR;
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Cumulative Result Curve (R)',
                    style: ZsText.titleSm),
              ),
              if (curve.isNotEmpty)
                ZsCaps('Current: ${curve.last >= 0 ? '+' : ''}'
                    '${curve.last.toStringAsFixed(2)} R'),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 150,
            child: curve.length < 2
                ? Center(
                    child: Text(
                      'Mark at least two journal outcomes with an R value and your cumulative curve appears here.',
                      style: ZsText.bodySm.copyWith(color: ZsColors.muted),
                      textAlign: TextAlign.center,
                    ),
                  )
                : CustomPaint(
                    painter: _CurvePainter(curve),
                    size: Size.infinite,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _breakdownPanel() {
    final symbolR = _symbolR;
    final sorted = symbolR.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.insights, size: 18, color: ZsColors.gold),
              SizedBox(width: 6),
              Expanded(
                child: Text('Performance Breakdown', style: ZsText.titleSm),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (sorted.isEmpty)
            Text(
              'No marked outcomes yet. Once trades are marked with R values, your best and worst instruments by total R appear here.',
              style: ZsText.bodySm.copyWith(color: ZsColors.muted),
            )
          else ...[
            _breakRow(
              'Best Instrument',
              sorted.first.key,
              '${sorted.first.value >= 0 ? '+' : ''}${sorted.first.value.toStringAsFixed(2)} R',
              ZsColors.green,
            ),
            if (sorted.length > 1)
              _breakRow(
                'Worst Instrument',
                sorted.last.key,
                '${sorted.last.value >= 0 ? '+' : ''}${sorted.last.value.toStringAsFixed(2)} R',
                ZsColors.red,
              ),
            const SizedBox(height: 6),
            ...sorted.map((e) => Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(
                    children: [
                      Expanded(
                          child: Text(e.key,
                              style: ZsText.dataSm.copyWith(fontSize: 12))),
                      Text(
                        '${e.value >= 0 ? '+' : ''}${e.value.toStringAsFixed(2)} R',
                        style: ZsText.dataSm.copyWith(
                            color: e.value >= 0
                                ? ZsColors.green
                                : ZsColors.red),
                      ),
                    ],
                  ),
                )),
            const SizedBox(height: 4),
            Text(
              'Block-by-block mistake analysis (50/100-trade blocks) is the planned Journal Analytics feature — it is not part of this build.',
              style: ZsText.bodySm.copyWith(
                  color: ZsColors.muted, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  Widget _breakRow(String label, String symbol, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ZsCaps(label),
                Text(symbol, style: ZsText.bodyMd.copyWith(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          Text(value, style: ZsText.dataMd.copyWith(color: color)),
        ],
      ),
    );
  }

  Widget _tablePanel(List<JournalEntry> filtered) {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Detailed Trade History Log', style: ZsText.titleSm),
                  ],
                ),
              ),
              _filterChip('ALL'),
              const SizedBox(width: 6),
              _filterChip('WINS'),
              const SizedBox(width: 6),
              _filterChip('LOSSES'),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: filtered.isEmpty
                ? Text(
                    _journal.entries.isEmpty
                        ? 'No journal entries yet. Save a verdict from Screenshot Analysis or place a demo trade, and it will appear here.'
                        : 'No entries match this filter.',
                    style: ZsText.bodySm.copyWith(color: ZsColors.muted),
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SingleChildScrollView(
                      child: DataTable(
                        columnSpacing: 24,
                        headingTextStyle: ZsText.caps,
                        dataTextStyle: ZsText.dataSm,
                        columns: const [
                          DataColumn(label: Text('DATE / TIME')),
                          DataColumn(label: Text('PAIR')),
                          DataColumn(label: Text('TYPE')),
                          DataColumn(label: Text('ENTRY')),
                          DataColumn(label: Text('TP')),
                          DataColumn(label: Text('SL')),
                          DataColumn(label: Text('R:R')),
                          DataColumn(label: Text('CONF')),
                          DataColumn(label: Text('P&L (R)')),
                          DataColumn(label: Text('OUTCOME')),
                          DataColumn(label: Text('')),
                        ],
                        rows: filtered.map((e) {
                          final v = e.verdict;
                          final rr = v.riskReward;
                          return DataRow(cells: [
                            DataCell(Text(
                                '${e.savedAt.year}-${e.savedAt.month.toString().padLeft(2, '0')}-${e.savedAt.day.toString().padLeft(2, '0')} '
                                '${e.savedAt.hour.toString().padLeft(2, '0')}:${e.savedAt.minute.toString().padLeft(2, '0')}')),
                            DataCell(Text(v.symbol)),
                            DataCell(_typeChip(v)),
                            DataCell(
                                Text(v.entry?.toStringAsFixed(2) ?? '—')),
                            DataCell(Text(
                                v.takeProfit?.toStringAsFixed(2) ?? '—')),
                            DataCell(
                                Text(v.stopLoss?.toStringAsFixed(2) ?? '—')),
                            DataCell(Text(rr == null
                                ? '—'
                                : '1 : ${rr.toStringAsFixed(1)}')),
                            DataCell(
                                Text('${v.confidence.toStringAsFixed(0)}%')),
                            DataCell(Text(
                              e.outcomeR == null
                                  ? '—'
                                  : '${e.outcomeR! >= 0 ? '+' : ''}${e.outcomeR!.toStringAsFixed(2)}',
                              style: TextStyle(
                                  color: e.outcomeR == null
                                      ? ZsColors.muted
                                      : e.outcomeR! >= 0
                                          ? ZsColors.green
                                          : ZsColors.red),
                            )),
                            DataCell(_outcomeCell(e)),
                            DataCell(IconButton(
                              tooltip: 'Delete',
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () async {
                                await _journal.delete(e.id);
                                await _init();
                              },
                            )),
                          ]);
                        }).toList(),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String f) {
    final selected = _filter == f;
    return InkWell(
      onTap: () => setState(() => _filter = f),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? ZsColors.gold : ZsColors.panelAlt,
          border: Border.all(color: ZsColors.border),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(f,
            style: ZsText.caps.copyWith(
                color: selected ? ZsColors.onGold : ZsColors.textVariant)),
      ),
    );
  }

  Widget _typeChip(TradeVerdict v) {
    if (v.isNoTrade) {
      return const ZsBadge('No Trade', color: ZsColors.muted);
    }
    final isLong = v.direction == Direction.long;
    return ZsBadge(isLong ? 'Long' : 'Short',
        color: isLong ? ZsColors.green : ZsColors.red);
  }

  Widget _outcomeCell(JournalEntry e) {
    if (e.outcome == null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: () async {
              await _journal.updateOutcome(e.id, 'win', e.outcomeR);
              await _init();
            },
            child: const Text('Win'),
          ),
          TextButton(
            onPressed: () async {
              await _journal.updateOutcome(e.id, 'loss', e.outcomeR);
              await _init();
            },
            child: const Text('Loss'),
          ),
        ],
      );
    }
    return Text(
      e.outcome == 'win' ? 'Win' : 'Loss',
      style: TextStyle(
          color: e.outcome == 'win' ? ZsColors.green : ZsColors.red,
          fontWeight: FontWeight.w700),
    );
  }
}

/// Cumulative-R equity curve (cyan line + soft fill, as drawn).
class _CurvePainter extends CustomPainter {
  _CurvePainter(this.values);
  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    var minV = values.reduce((a, b) => a < b ? a : b);
    var maxV = values.reduce((a, b) => a > b ? a : b);
    if (minV > 0) minV = 0;
    if (maxV < 0) maxV = 0;
    final range = (maxV - minV) == 0 ? 1.0 : (maxV - minV);
    double xFor(int i) => i / (values.length - 1) * size.width;
    double yFor(double v) =>
        size.height - (v - minV) / range * (size.height - 12) - 6;

    // Zero line.
    final zeroY = yFor(0);
    canvas.drawLine(
      Offset(0, zeroY),
      Offset(size.width, zeroY),
      Paint()
        ..color = ZsColors.border
        ..strokeWidth = 1,
    );

    final path = Path()..moveTo(xFor(0), yFor(values[0]));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(xFor(i), yFor(values[i]));
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()..color = ZsColors.cyan.withOpacity(0.10),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = ZsColors.cyan
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    for (var i = 0; i < values.length; i++) {
      canvas.drawCircle(
        Offset(xFor(i), yFor(values[i])),
        3,
        Paint()..color = ZsColors.cyan,
      );
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) => old.values != values;
}
