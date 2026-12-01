import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/trade_verdict.dart';

/// A saved verdict / demo trade in the journal.
class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.savedAt,
    required this.verdict,
    this.outcome,
    this.outcomeR,
  });

  final String id;
  final DateTime savedAt;
  final TradeVerdict verdict;

  /// 'win', 'loss', 'open', or null (not yet marked).
  final String? outcome;

  /// Outcome in R multiples, when the user marks it.
  final double? outcomeR;

  Map<String, dynamic> toJson() => {
        'id': id,
        'savedAt': savedAt.toIso8601String(),
        'verdict': verdict.toJson(),
        'outcome': outcome,
        'outcomeR': outcomeR,
      };

  factory JournalEntry.fromJson(Map<String, dynamic> json) => JournalEntry(
        id: json['id'] as String? ?? '',
        savedAt:
            DateTime.tryParse(json['savedAt'] as String? ?? '') ??
                DateTime.now(),
        verdict: TradeVerdict.fromJson(
            json['verdict'] as Map<String, dynamic>? ?? const {}),
        outcome: json['outcome'] as String?,
        outcomeR: (json['outcomeR'] as num?)?.toDouble(),
      );

  JournalEntry copyWith({String? outcome, double? outcomeR}) => JournalEntry(
        id: id,
        savedAt: savedAt,
        verdict: verdict,
        outcome: outcome ?? this.outcome,
        outcomeR: outcomeR ?? this.outcomeR,
      );
}

/// Journal persistence (shared_preferences, JSON).
/// Totals are always computed from the stored entries only.
class JournalStore {
  static const String _key = 'zonesight_journal_entries';
  static const String _auditKey = 'zonesight_audit_log';

  List<JournalEntry> _entries = [];
  bool _loaded = false;

  List<JournalEntry> get entries => List.unmodifiable(_entries);

  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      final list = jsonDecode(raw) as List<dynamic>;
      _entries = list
          .map((e) => JournalEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    _loaded = true;
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _key, jsonEncode(_entries.map((e) => e.toJson()).toList()));
  }

  Future<JournalEntry> addVerdict(TradeVerdict verdict) async {
    await load();
    final entry = JournalEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      savedAt: DateTime.now(),
      verdict: verdict,
    );
    _entries.insert(0, entry);
    await _save();
    return entry;
  }

  Future<void> updateOutcome(
      String id, String outcome, double? outcomeR) async {
    await load();
    final idx = _entries.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    _entries[idx] = _entries[idx].copyWith(outcome: outcome, outcomeR: outcomeR);
    await _save();
  }

  Future<void> delete(String id) async {
    await load();
    _entries.removeWhere((e) => e.id == id);
    await _save();
  }

  /// Win rate computed from marked entries only. Null when none marked.
  double? get winRate {
    final marked =
        _entries.where((e) => e.outcome == 'win' || e.outcome == 'loss');
    if (marked.isEmpty) return null;
    final wins = marked.where((e) => e.outcome == 'win').length;
    return wins / marked.length * 100;
  }

  /// Total R from marked entries only. Null when none marked.
  double? get totalR {
    final marked = _entries.where((e) => e.outcomeR != null);
    if (marked.isEmpty) return null;
    var sum = 0.0;
    for (final e in marked) {
      sum += e.outcomeR!;
    }
    return sum;
  }

  /// Audit log: every decision (including NO TRADE) as plain lines.
  Future<List<String>> auditLog() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_auditKey) ?? const [];
  }

  Future<void> logDecision(String line) async {
    final prefs = await SharedPreferences.getInstance();
    final log = prefs.getStringList(_auditKey) ?? <String>[];
    log.insert(
        0, '${DateTime.now().toIso8601String().substring(0, 19)}  $line');
    await prefs.setStringList(_auditKey, log.take(500).toList());
  }
}
