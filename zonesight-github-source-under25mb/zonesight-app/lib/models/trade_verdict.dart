import '../services/risk_core.dart';

/// A trading verdict produced by the AI analysis layer.
///
/// The risk:reward ratio is always computed from entry / stop loss /
/// take profit — never typed in by hand — so the numbers on screen
/// always add up.
enum Direction { long, short, noTrade }

class TradeVerdict {
  const TradeVerdict({
    required this.direction,
    required this.symbol,
    required this.timeframe,
    this.entry,
    this.takeProfit,
    this.stopLoss,
    this.riskPct = 1.0,
    this.riskAmount,
    required this.confidence,
    required this.reasons,
    this.note,
  });

  final Direction direction;
  final String symbol;
  final String timeframe;
  final double? entry;
  final double? takeProfit;
  final double? stopLoss;

  /// Risk as a percentage of the account per trade.
  final double riskPct;

  /// Risk in account currency (computed by the risk core when known).
  final double? riskAmount;

  /// Confidence 0-100. A trade is only acted on when it passes the
  /// 90% gate (see RiskCore.passesGate); anything below is NO TRADE
  /// for execution purposes.
  final double confidence;
  final List<String> reasons;

  /// Optional human-readable note, e.g. why this is NO TRADE.
  final String? note;

  bool get isNoTrade => direction == Direction.noTrade;

  /// The plan computed by the risk core from this verdict's levels
  /// (v7): distances, R:R, risk amount and position size, all derived
  /// deterministically — the model's own stated numbers are never
  /// trusted for display. Null for NO TRADE or when a level is
  /// missing.
  ComputedPlan? computedPlan({required double accountBalance}) {
    if (isNoTrade || entry == null || takeProfit == null || stopLoss == null) {
      return null;
    }
    return RiskCore.computePlan(
      entry: entry!,
      stopLoss: stopLoss!,
      takeProfit: takeProfit!,
      accountBalance: accountBalance,
      riskPct: riskPct,
      isLong: direction == Direction.long,
    );
  }

  /// The verdict as the risk core allows it to be shown (v7): the
  /// risk amount is set from the computed plan, and a structurally
  /// invalid plan (stop/target on the wrong sides of the entry, or a
  /// zero stop distance) is converted to NO TRADE with the reason
  /// stated — a plan whose levels are inconsistent is not a plan.
  /// A computed R:R below the 1:2 minimum is flagged in the reasons
  /// with the computed value, never hidden.
  TradeVerdict reconciled({required double accountBalance}) {
    final plan = computedPlan(accountBalance: accountBalance);
    if (plan == null) return this;
    if (!plan.orientationValid || plan.stopDistance <= 0) {
      final why = plan.inconsistencies.isEmpty
          ? 'The levels are inconsistent.'
          : plan.inconsistencies.first;
      return TradeVerdict.noTrade(
        symbol: symbol,
        timeframe: timeframe,
        reason: 'Risk core rejected the model plan: $why '
            'No trade is shown.',
        confidence: confidence,
      );
    }
    final outReasons = [...reasons];
    if (!plan.meetsMinRiskReward) {
      outReasons.add('Risk core: the computed risk:reward is '
          '1:${plan.riskReward.toStringAsFixed(1)}, below the 1:2 '
          'minimum — the levels, not the model text, decide this.');
    }
    return copyWith(riskAmount: plan.riskAmount, reasons: outReasons);
  }

  TradeVerdict copyWith({
    double? riskAmount,
    List<String>? reasons,
    String? note,
  }) {
    return TradeVerdict(
      direction: direction,
      symbol: symbol,
      timeframe: timeframe,
      entry: entry,
      takeProfit: takeProfit,
      stopLoss: stopLoss,
      riskPct: riskPct,
      riskAmount: riskAmount ?? this.riskAmount,
      confidence: confidence,
      reasons: reasons ?? this.reasons,
      note: note ?? this.note,
    );
  }

  /// Risk:reward computed from the levels. Returns null when any
  /// level is missing or the stop distance is zero/negative.
  double? get riskReward {
    if (entry == null || takeProfit == null || stopLoss == null) {
      return null;
    }
    final risk = (entry! - stopLoss!).abs();
    final reward = (takeProfit! - entry!).abs();
    if (risk <= 0) return null;
    return reward / risk;
  }

  String get directionLabel {
    switch (direction) {
      case Direction.long:
        return 'UP (LONG)';
      case Direction.short:
        return 'DOWN (SHORT)';
      case Direction.noTrade:
        return 'NO TRADE';
    }
  }

  Map<String, dynamic> toJson() => {
        'direction': direction.name,
        'symbol': symbol,
        'timeframe': timeframe,
        'entry': entry,
        'takeProfit': takeProfit,
        'stopLoss': stopLoss,
        'riskPct': riskPct,
        'riskAmount': riskAmount,
        'confidence': confidence,
        'reasons': reasons,
        'note': note,
      };

  factory TradeVerdict.fromJson(Map<String, dynamic> json) {
    return TradeVerdict(
      direction: Direction.values.firstWhere(
        (d) => d.name == json['direction'],
        orElse: () => Direction.noTrade,
      ),
      symbol: json['symbol'] as String? ?? '',
      timeframe: json['timeframe'] as String? ?? '',
      entry: (json['entry'] as num?)?.toDouble(),
      takeProfit: (json['takeProfit'] as num?)?.toDouble(),
      stopLoss: (json['stopLoss'] as num?)?.toDouble(),
      riskPct: (json['riskPct'] as num?)?.toDouble() ?? 1.0,
      riskAmount: (json['riskAmount'] as num?)?.toDouble(),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0,
      reasons: (json['reasons'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      note: json['note'] as String?,
    );
  }

  factory TradeVerdict.noTrade({
    required String symbol,
    required String timeframe,
    required String reason,
    double confidence = 0,
  }) {
    return TradeVerdict(
      direction: Direction.noTrade,
      symbol: symbol,
      timeframe: timeframe,
      confidence: confidence,
      reasons: [reason],
      note: reason,
    );
  }
}
