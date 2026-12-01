import 'package:flutter/material.dart';

import '../models/trade_verdict.dart';
import '../services/risk_core.dart';
import '../theme.dart';

/// AI verdict panel — the "Omnix AI Signal Engine" panel of the
/// approved design, shared by Terminal and Screenshot Analysis.
/// Shows real verdict data only; every derived number (R:R, stop
/// distance, position size, risk amount) is computed by the risk
/// core from the verdict's levels — never model text. Missing
/// values show "—".
class VerdictPanel extends StatelessWidget {
  const VerdictPanel({
    super.key,
    required this.verdict,
    this.onPlaceDemoTrade,
    this.onSaveToJournal,
    this.showActions = false,
    this.accountBalance = 10000.0,
    this.sourceLabel = 'Local AI model',
  });

  final TradeVerdict verdict;

  /// Account balance used by the risk core to compute the plan
  /// numbers shown below.
  final double accountBalance;
  final VoidCallback? onPlaceDemoTrade;
  final VoidCallback? onSaveToJournal;
  final bool showActions;

  /// Which local engine produced the verdict (shown as SIGNAL TYPE).
  final String sourceLabel;

  String _fmt(double? v, {int decimals = 2}) =>
      v == null ? '—' : v.toStringAsFixed(decimals);

  String _pctFromEntry(double? level) {
    if (level == null || verdict.entry == null || verdict.entry == 0) {
      return '';
    }
    final pct = (level - verdict.entry!) / verdict.entry! * 100;
    return '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%';
  }

  @override
  Widget build(BuildContext context) {
    final isLong = verdict.direction == Direction.long;
    final color = verdict.isNoTrade
        ? ZsColors.muted
        : isLong
            ? ZsColors.green
            : ZsColors.red;
    final rr = verdict.riskReward;
    final plan = verdict.computedPlan(accountBalance: accountBalance);
    final passesGate = RiskCore.passesGate(verdict.confidence);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Directive box (as drawn: tinted, bordered, arrow + label,
        // confidence on the right).
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          decoration: BoxDecoration(
            color: color.withOpacity(0.10),
            border: Border.all(color: color.withOpacity(0.55)),
            borderRadius: BorderRadius.circular(ZsRadii.md),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ZsCaps('Algorithmic Directive', color: color),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          verdict.isNoTrade
                              ? Icons.block
                              : isLong
                                  ? Icons.north_east
                                  : Icons.south_east,
                          color: color,
                          size: 22,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            verdict.isNoTrade
                                ? 'NO TRADE'
                                : isLong
                                    ? 'LONG / BUY'
                                    : 'SHORT / SELL',
                            style: ZsText.headlineMd.copyWith(color: color),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${verdict.confidence.toStringAsFixed(1)}%',
                      style: ZsText.dataLg.copyWith(color: color)),
                  ZsCaps('Confidence', color: ZsColors.muted),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Confidence bar (gradient gold→cyan as drawn).
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: Container(
            height: 5,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [ZsColors.panelHighest, ZsColors.panelHighest],
              ),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: (verdict.confidence / 100).clamp(0.0, 1.0),
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [ZsColors.gold, ZsColors.cyan],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            ZsCaps(
              verdict.isNoTrade
                  ? 'No execution — no trade called'
                  : passesGate
                      ? 'Passes the 90% execution gate'
                      : 'Below the 90% gate — no execution',
              color: !verdict.isNoTrade && passesGate
                  ? ZsColors.green
                  : ZsColors.muted,
            ),
          ],
        ),
        const SizedBox(height: 14),
        _gridRow(
          ZsValueCell(label: 'Signal Type', value: sourceLabel),
          ZsValueCell(
              label: 'Recommended Entry', value: _fmt(verdict.entry)),
        ),
        const SizedBox(height: 12),
        _gridRow(
          ZsValueCell(
            label: 'Stop Loss',
            value: _fmt(verdict.stopLoss),
            valueColor: ZsColors.red,
            sub: _pctFromEntry(verdict.stopLoss),
            subColor: ZsColors.red,
          ),
          ZsValueCell(
            label: 'Take Profit',
            value: _fmt(verdict.takeProfit),
            valueColor: ZsColors.green,
            sub: _pctFromEntry(verdict.takeProfit),
            subColor: ZsColors.green,
          ),
        ),
        const SizedBox(height: 12),
        _gridRow(
          ZsValueCell(
            label: 'Risk : Reward',
            value: rr == null ? '—' : '1 : ${rr.toStringAsFixed(1)}',
            valueColor: ZsColors.cyan,
          ),
          ZsValueCell(
            label: 'Stop Distance',
            value: plan == null ? '—' : '${_fmt(plan.stopDistance)} pts',
          ),
        ),
        const SizedBox(height: 12),
        _gridRow(
          ZsValueCell(
            label: 'Position Size',
            value: plan == null
                ? '—'
                : '${_fmt(plan.positionSize, decimals: 4)} units',
          ),
          ZsValueCell(
            label: 'Risk',
            value: '${verdict.riskPct.toStringAsFixed(1)}%'
                '${verdict.riskAmount != null ? '  (\$${verdict.riskAmount!.toStringAsFixed(2)})' : ''}',
          ),
        ),
        if (verdict.reasons.isNotEmpty) ...[
          const SizedBox(height: 16),
          const ZsCaps('Model Reasons'),
          const SizedBox(height: 8),
          ...verdict.reasons.map((r) => Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: ZsColors.gold,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(r,
                          style: ZsText.bodySm.copyWith(
                              color: ZsColors.text, fontSize: 13, height: 1.35)),
                    ),
                  ],
                ),
              )),
        ],
        if (verdict.note != null && verdict.isNoTrade) ...[
          const SizedBox(height: 6),
          Text(verdict.note!,
              style: ZsText.bodySm.copyWith(color: ZsColors.muted)),
        ],
        if (showActions) ...[
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: verdict.isNoTrade ? null : onPlaceDemoTrade,
            icon: const Icon(Icons.bolt, size: 18),
            label: const Text('Execute Demo Trade'),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onSaveToJournal,
            icon: const Icon(Icons.bookmark_add_outlined, size: 18),
            label: const Text('Save to Journal'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(40),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.shield_outlined,
                  size: 15, color: ZsColors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'No clear setup? The AI will say NO TRADE instead of guessing.',
                  style: ZsText.bodySm.copyWith(color: ZsColors.muted),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _gridRow(Widget a, Widget b) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 12),
        Expanded(child: b),
      ],
    );
  }
}
