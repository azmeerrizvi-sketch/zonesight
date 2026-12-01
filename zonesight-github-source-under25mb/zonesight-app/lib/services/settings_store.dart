import 'package:shared_preferences/shared_preferences.dart';

/// App settings persisted locally (shared_preferences).
///
/// Live trading is locked by default. It can only be enabled in
/// Settings by typing the confirmation phrase; the flag defaults to
/// false and the app always starts in demo mode otherwise.
class SettingsStore {
  static const String _riskPctKey = 'risk_pct_per_trade';
  static const String _dailyLossKey = 'daily_loss_limit';
  static const String _maxTradesKey = 'max_trades_per_day';
  static const String _accountBalanceKey = 'account_balance';
  static const String _liveApprovedKey = 'live_trading_approved';
  static const String _liveConfirmKey = 'live_trading_confirmed';

  static const String liveConfirmationPhrase = 'I UNDERSTAND';

  /// Hard caps (SPEC-v4 §5: risk is "configurable, capped"). No AI
  /// credentials are stored anywhere: the local AI engines need no
  /// API key (own-model order, 2026-11-29).
  static const double minRiskPct = 0.1;
  static const double maxRiskPct = 5.0;
  static const double minDailyLoss = 0.0;
  static const double maxDailyLoss = 1000000.0;
  static const int minMaxTrades = 1;
  static const int maxMaxTrades = 20;
  static const double minBalance = 1.0;
  static const double maxBalance = 1000000000.0;

  double riskPctPerTrade = 1.0;
  double dailyLossLimit = 100.0;
  int maxTradesPerDay = 5;
  double accountBalance = 10000.0;
  bool liveTradingApproved = false;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    riskPctPerTrade = (prefs.getDouble(_riskPctKey) ?? 1.0)
        .clamp(minRiskPct, maxRiskPct);
    dailyLossLimit = (prefs.getDouble(_dailyLossKey) ?? 100.0)
        .clamp(minDailyLoss, maxDailyLoss);
    maxTradesPerDay = (prefs.getInt(_maxTradesKey) ?? 5)
        .clamp(minMaxTrades, maxMaxTrades);
    accountBalance = (prefs.getDouble(_accountBalanceKey) ?? 10000.0)
        .clamp(minBalance, maxBalance);
    liveTradingApproved = prefs.getBool(_liveApprovedKey) ?? false;
  }

  /// Saves risk settings after clamping every value to its hard cap.
  /// The in-memory fields always hold the values actually applied.
  Future<void> saveRiskSettings({
    required double riskPct,
    required double dailyLoss,
    required int maxTrades,
    required double balance,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    riskPctPerTrade = riskPct.clamp(minRiskPct, maxRiskPct);
    dailyLossLimit = dailyLoss.clamp(minDailyLoss, maxDailyLoss);
    maxTradesPerDay = maxTrades.clamp(minMaxTrades, maxMaxTrades);
    accountBalance = balance.clamp(minBalance, maxBalance);
    await prefs.setDouble(_riskPctKey, riskPctPerTrade);
    await prefs.setDouble(_dailyLossKey, dailyLossLimit);
    await prefs.setInt(_maxTradesKey, maxTradesPerDay);
    await prefs.setDouble(_accountBalanceKey, accountBalance);
  }

  /// Enables live trading only when the exact confirmation phrase
  /// was typed. Returns true when live was actually enabled.
  Future<bool> approveLiveTrading(String typedPhrase) async {
    if (typedPhrase.trim() != liveConfirmationPhrase) return false;
    final prefs = await SharedPreferences.getInstance();
    liveTradingApproved = true;
    await prefs.setBool(_liveApprovedKey, true);
    await prefs.setBool(_liveConfirmKey, true);
    return true;
  }

  Future<void> revokeLiveTrading() async {
    final prefs = await SharedPreferences.getInstance();
    liveTradingApproved = false;
    await prefs.setBool(_liveApprovedKey, false);
    await prefs.setBool(_liveConfirmKey, false);
  }
}
