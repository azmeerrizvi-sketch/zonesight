/// Risk core — pure, unit-testable trading-risk math.
///
/// Rules (SPEC-v2 §6, SPEC-v4 §5):
/// - Minimum R:R 1:2 thinking; take profit must be larger than the loss.
/// - 1% risk per trade by default (configurable, capped).
/// - Daily loss limit; trading stops for the day when hit.
/// - Kill switch: one click stops all automation instantly.
/// - Max trades per day cap.
/// - 90% confidence gate: browser auto-trading places a trade only
///   when confidence >= 90; below that it must NOT trade.
class RiskCore {
  RiskCore({
    double riskPctPerTrade = 1.0,
    this.dailyLossLimit = 100.0,
    this.maxTradesPerDay = 5,
  }) : riskPctPerTrade = riskPctPerTrade.clamp(
          minRiskPctPerTrade,
          maxRiskPctPerTrade,
        );

  /// Risk per trade as a percentage of the account (default 1%).
  /// Hard-capped (SPEC-v4 §5: risk is "configurable, capped") — the
  /// core never accepts a risk % outside 0.1–5, whatever the caller
  /// passes.
  final double riskPctPerTrade;

  /// Hard caps on risk per trade, in percent of the account.
  static const double minRiskPctPerTrade = 0.1;
  static const double maxRiskPctPerTrade = 5.0;

  /// Daily loss limit in account currency. Trading stops when reached.
  final double dailyLossLimit;

  /// Maximum trades allowed per day.
  final int maxTradesPerDay;

  /// Confidence gate threshold (SPEC-v4 §3 step 4).
  static const double gateConfidence = 90.0;

  /// Minimum acceptable risk:reward.
  static const double minRiskReward = 2.0;

  bool _killSwitchActive = false;
  int _tradesToday = 0;
  double _realisedLossToday = 0;

  bool get killSwitchActive => _killSwitchActive;
  int get tradesToday => _tradesToday;
  double get realisedLossToday => _realisedLossToday;

  /// One click stops all automation instantly.
  void activateKillSwitch() => _killSwitchActive = true;
  void resetKillSwitch() => _killSwitchActive = false;

  void recordTrade() => _tradesToday++;
  void recordRealisedPnl(double pnl) {
    if (pnl < 0) _realisedLossToday += -pnl;
  }

  void resetDay() {
    _tradesToday = 0;
    _realisedLossToday = 0;
  }

  bool get dailyLossLimitHit => _realisedLossToday >= dailyLossLimit;
  bool get maxTradesReached => _tradesToday >= maxTradesPerDay;

  /// Whether any new trade may be placed right now.
  bool get tradingAllowed =>
      !_killSwitchActive && !dailyLossLimitHit && !maxTradesReached;

  /// 90% confidence gate — trade only when confidence >= 90.
  static bool passesGate(double confidence) => confidence >= gateConfidence;

  /// Dollar risk on a trade: balance * risk%.
  static double riskAmount(double accountBalance, double riskPct) {
    return accountBalance * riskPct / 100.0;
  }

  /// Position size in units: risk dollars divided by per-unit stop distance.
  /// Returns 0 when the stop distance is zero or negative.
  static double positionSize({
    required double accountBalance,
    required double riskPct,
    required double entry,
    required double stopLoss,
  }) {
    final stopDistance = (entry - stopLoss).abs();
    if (stopDistance <= 0) return 0;
    return riskAmount(accountBalance, riskPct) / stopDistance;
  }

  /// Risk:reward from the three levels. Null when inputs are invalid.
  static double? riskReward({
    required double entry,
    required double stopLoss,
    required double takeProfit,
  }) {
    final risk = (entry - stopLoss).abs();
    final reward = (takeProfit - entry).abs();
    if (risk <= 0) return null;
    return reward / risk;
  }

  /// True when the planned trade meets the minimum 1:2 rule.
  static bool meetsMinRiskReward({
    required double entry,
    required double stopLoss,
    required double takeProfit,
  }) {
    final rr = riskReward(
        entry: entry, stopLoss: stopLoss, takeProfit: takeProfit);
    if (rr == null) return false;
    return rr >= minRiskReward;
  }

  /// Compute a full trade plan from the three levels — the ONLY
  /// source of plan numbers the app displays.
  ///
  /// Why this exists (v7, 2026-11-29): on a fresh held-out check the
  /// local models scored trade-plan arithmetic 0/10 — they stated
  /// stop distances, R:R ratios and position sizes that did not match
  /// their own entry/SL/TP levels (a stated "13 points" where the
  /// levels give 35; a canned "1:2.5" where the levels give 1:1.83).
  /// So the model supplies direction + levels only; every derived
  /// number (distances, R:R, risk amount, position size) is computed
  /// here, deterministically. When the caller also passes the model's
  /// stated numbers, each one is checked and every mismatch is listed
  /// in [ComputedPlan.inconsistencies] — the computed values always
  /// win; the stated ones are never displayed.
  static ComputedPlan computePlan({
    required double entry,
    required double stopLoss,
    required double takeProfit,
    required double accountBalance,
    required double riskPct,
    bool? isLong,
    double? statedStopDistance,
    double? statedTakeProfitDistance,
    double? statedRiskReward,
    double? statedPositionSize,
  }) {
    final pct = riskPct.clamp(minRiskPctPerTrade, maxRiskPctPerTrade);
    final stopDistance = (entry - stopLoss).abs();
    final takeProfitDistance = (takeProfit - entry).abs();
    final rr = stopDistance > 0 ? takeProfitDistance / stopDistance : 0.0;
    final amount = riskAmount(accountBalance, pct);
    final size = stopDistance > 0 ? amount / stopDistance : 0.0;

    // Orientation: for a long the stop must sit below entry and the
    // target above; mirrored for a short. Without a direction, the
    // levels must at least straddle the entry.
    final bool orientationValid;
    if (isLong == true) {
      orientationValid = stopLoss < entry && takeProfit > entry;
    } else if (isLong == false) {
      orientationValid = stopLoss > entry && takeProfit < entry;
    } else {
      orientationValid =
          (stopLoss - entry) * (takeProfit - entry) < 0 && stopDistance > 0;
    }

    // Same closeness tolerance the strict plan scorer uses.
    bool close(double stated, double computed) =>
        (stated - computed).abs() <=
        (0.02 * computed).abs().clamp(0.51, double.infinity);

    String n(double v) => v == v.roundToDouble()
        ? v.toStringAsFixed(0)
        : v.toStringAsFixed(2);
    final issues = <String>[];
    if (statedStopDistance != null && !close(statedStopDistance, stopDistance)) {
      issues.add('Stop distance stated as ${n(statedStopDistance)} but the '
          'levels give ${n(stopDistance)} — computed value used.');
    }
    if (statedTakeProfitDistance != null &&
        !close(statedTakeProfitDistance, takeProfitDistance)) {
      issues.add('Take profit distance stated as '
          '${n(statedTakeProfitDistance)} but the levels give '
          '${n(takeProfitDistance)} — computed value used.');
    }
    if (statedRiskReward != null && (statedRiskReward - rr).abs() > 0.1) {
      issues.add('Risk:reward stated as 1:${statedRiskReward.toStringAsFixed(1)} '
          'but the levels give 1:${rr.toStringAsFixed(1)} — computed value used.');
    }
    if (statedPositionSize != null && !close(statedPositionSize, size)) {
      issues.add('Position size stated as ${n(statedPositionSize)} but risk '
          'divided by the stop distance gives ${n(size)} — computed value used.');
    }
    if (!orientationValid) {
      issues.add('The stop loss and take profit sit on the wrong sides of '
          'the entry for this direction — the levels are inconsistent.');
    }
    if (stopDistance <= 0) {
      issues.add('Stop loss equals the entry — the stop distance is zero.');
    }

    return ComputedPlan(
      entry: entry,
      stopLoss: stopLoss,
      takeProfit: takeProfit,
      stopDistance: stopDistance,
      takeProfitDistance: takeProfitDistance,
      riskReward: rr,
      riskAmount: amount,
      positionSize: size,
      orientationValid: orientationValid,
      meetsMinRiskReward: rr >= minRiskReward,
      inconsistencies: issues,
    );
  }
}

/// A trade plan whose every derived number was computed by
/// [RiskCore.computePlan] from the entry / stop loss / take profit
/// levels. Distances, risk:reward, risk amount and position size are
/// never taken from model text.
class ComputedPlan {
  const ComputedPlan({
    required this.entry,
    required this.stopLoss,
    required this.takeProfit,
    required this.stopDistance,
    required this.takeProfitDistance,
    required this.riskReward,
    required this.riskAmount,
    required this.positionSize,
    required this.orientationValid,
    required this.meetsMinRiskReward,
    required this.inconsistencies,
  });

  final double entry;
  final double stopLoss;
  final double takeProfit;

  /// |entry − stop loss| — the risk distance, in price points.
  final double stopDistance;

  /// |take profit − entry| — the reward distance, in price points.
  final double takeProfitDistance;

  /// takeProfitDistance / stopDistance.
  final double riskReward;

  /// Account currency risked if the stop is hit.
  final double riskAmount;

  /// riskAmount / stopDistance, in units of the instrument.
  final double positionSize;

  /// Stop and target sit on the correct sides of the entry.
  final bool orientationValid;

  /// Computed R:R meets the 1:2 minimum.
  final bool meetsMinRiskReward;

  /// Human-readable list of every stated-vs-computed mismatch found
  /// (plus structural problems). Empty when the plan is consistent.
  final List<String> inconsistencies;

  /// True when the levels are structurally valid and every stated
  /// number that was checked matched the computed one.
  bool get isConsistent => orientationValid && inconsistencies.isEmpty;
}
