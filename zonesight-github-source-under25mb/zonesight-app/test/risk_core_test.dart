import 'package:flutter_test/flutter_test.dart';
import 'package:zonesight_ai/models/trade_verdict.dart';
import 'package:zonesight_ai/services/risk_core.dart';

void main() {
  test('position size: 1% of \$10,000 over an \$800 stop distance', () {
    final size = RiskCore.positionSize(
      accountBalance: 10000,
      riskPct: 1.0,
      entry: 97600,
      stopLoss: 96800,
    );
    expect(size, closeTo(0.125, 1e-9));
  });

  test('risk:reward is computed from the levels', () {
    expect(
      RiskCore.riskReward(entry: 97600, stopLoss: 96800, takeProfit: 99200),
      closeTo(2.0, 1e-9),
    );
  });

  test('minimum 1:2 rule rejects a 1:1.5 setup', () {
    expect(
      RiskCore.meetsMinRiskReward(
          entry: 100, stopLoss: 98, takeProfit: 103),
      isFalse,
    );
  });

  test('90% gate blocks 89% confidence and passes 90%', () {
    expect(RiskCore.passesGate(89.0), isFalse);
    expect(RiskCore.passesGate(90.0), isTrue);
  });

  test('kill switch blocks trading', () {
    final risk = RiskCore();
    expect(risk.tradingAllowed, isTrue);
    risk.activateKillSwitch();
    expect(risk.tradingAllowed, isFalse);
  });

  test('verdict risk:reward matches the risk core', () {
    const v = TradeVerdict(
      direction: Direction.long,
      symbol: 'BTCUSDT',
      timeframe: '15m',
      entry: 97600,
      takeProfit: 99200,
      stopLoss: 96800,
      confidence: 82,
      reasons: ['Liquidity swept below, then structure shifted up'],
    );
    expect(v.riskReward, closeTo(2.0, 1e-9));
    expect(v.isNoTrade, isFalse);
  });

  group('computePlan (v7 — plan numbers are computed, never stated)', () {
    test('a consistent plan computes every number from the levels', () {
      final plan = RiskCore.computePlan(
        entry: 2745,
        stopLoss: 2733,
        takeProfit: 2775,
        accountBalance: 10000,
        riskPct: 1.0,
        isLong: true,
        statedStopDistance: 12,
        statedTakeProfitDistance: 30,
        statedRiskReward: 2.5,
        statedPositionSize: 8.33,
      );
      expect(plan.stopDistance, closeTo(12, 1e-9));
      expect(plan.takeProfitDistance, closeTo(30, 1e-9));
      expect(plan.riskReward, closeTo(2.5, 1e-9));
      expect(plan.riskAmount, closeTo(100, 1e-9));
      expect(plan.positionSize, closeTo(100 / 12, 1e-6));
      expect(plan.orientationValid, isTrue);
      expect(plan.meetsMinRiskReward, isTrue);
      expect(plan.inconsistencies, isEmpty);
      expect(plan.isConsistent, isTrue);
    });

    test('the held-out failure pattern: stated numbers that disagree '
        'with the levels are flagged, computed values win', () {
      // The exact failure scored 0/10 in the 2026-11-29 held-out
      // check: entry 2745, SL 2710 stated as "13 points" (really 35),
      // TP 2809 stated as "16 points" (really 64), stated R:R 1:2.5
      // (really 1:1.83), stated size 1.2 (really 100/35 = 2.86).
      final plan = RiskCore.computePlan(
        entry: 2745,
        stopLoss: 2710,
        takeProfit: 2809,
        accountBalance: 10000,
        riskPct: 1.0,
        isLong: true,
        statedStopDistance: 13,
        statedTakeProfitDistance: 16,
        statedRiskReward: 2.5,
        statedPositionSize: 1.2,
      );
      expect(plan.stopDistance, closeTo(35, 1e-9));
      expect(plan.takeProfitDistance, closeTo(64, 1e-9));
      expect(plan.riskReward, closeTo(64 / 35, 1e-9));
      expect(plan.positionSize, closeTo(100 / 35, 1e-6));
      expect(plan.meetsMinRiskReward, isFalse);
      expect(plan.inconsistencies, hasLength(4));
      expect(plan.isConsistent, isFalse);
    });

    test('a stop on the wrong side of entry fails orientation', () {
      final plan = RiskCore.computePlan(
        entry: 2745,
        stopLoss: 2760, // above entry — wrong side for a long
        takeProfit: 2800,
        accountBalance: 10000,
        riskPct: 1.0,
        isLong: true,
      );
      expect(plan.orientationValid, isFalse);
      expect(plan.isConsistent, isFalse);
      expect(plan.inconsistencies, isNotEmpty);
    });

    test('risk percentage is clamped to the hard caps', () {
      final plan = RiskCore.computePlan(
        entry: 100,
        stopLoss: 99,
        takeProfit: 103,
        accountBalance: 10000,
        riskPct: 50, // far above the 5% cap
      );
      expect(plan.riskAmount, closeTo(500, 1e-9)); // 5% of 10,000
    });
  });

  group('verdict reconciliation (v7)', () {
    test('a valid verdict gets its risk amount from the computed plan',
        () {
      const v = TradeVerdict(
        direction: Direction.long,
        symbol: 'XAUUSD',
        timeframe: '1h',
        entry: 2745,
        takeProfit: 2775,
        stopLoss: 2733,
        confidence: 82,
        reasons: ['Sweep into demand, then a bullish shift'],
      );
      final r = v.reconciled(accountBalance: 10000);
      expect(r.isNoTrade, isFalse);
      expect(r.riskAmount, closeTo(100, 1e-9));
    });

    test('a structurally invalid verdict becomes NO TRADE', () {
      const v = TradeVerdict(
        direction: Direction.long,
        symbol: 'XAUUSD',
        timeframe: '1h',
        entry: 2745,
        takeProfit: 2775,
        stopLoss: 2760, // stop above entry on a long — invalid
        confidence: 82,
        reasons: ['Model called a long'],
      );
      final r = v.reconciled(accountBalance: 10000);
      expect(r.isNoTrade, isTrue);
      expect(r.reasons.join(' '), contains('Risk core rejected'));
    });

    test('a below-minimum R:R is flagged with the computed value', () {
      const v = TradeVerdict(
        direction: Direction.long,
        symbol: 'XAUUSD',
        timeframe: '1h',
        entry: 2745,
        takeProfit: 2809,
        stopLoss: 2710, // 64 / 35 = 1:1.83 — below the 1:2 minimum
        confidence: 82,
        reasons: ['Sweep into demand'],
      );
      final r = v.reconciled(accountBalance: 10000);
      expect(r.isNoTrade, isFalse);
      expect(r.reasons.join(' '), contains('1:1.8'));
      expect(r.reasons.join(' '), contains('below the 1:2 minimum'));
    });

    test('NO TRADE verdicts pass through reconciliation untouched', () {
      final v = TradeVerdict.noTrade(
        symbol: 'XAUUSD',
        timeframe: '1h',
        reason: 'No clear setup.',
      );
      final r = v.reconciled(accountBalance: 10000);
      expect(r.isNoTrade, isTrue);
      expect(r.computedPlan(accountBalance: 10000), isNull);
    });
  });
}
