import 'dart:convert';

import 'package:flutter/services.dart';

/// RAG over the bundled course corpus.
///
/// The index (assets/rag/rag_index.json) is generated from the real
/// training dataset (dataset/train.jsonl concept Q&A) — no invented
/// content. Retrieval is simple keyword scoring, top 3 passages.
class RagPassage {
  const RagPassage({
    required this.id,
    required this.concept,
    required this.question,
    required this.text,
  });

  final String id;
  final String concept;
  final String question;
  final String text;

  factory RagPassage.fromJson(Map<String, dynamic> json) => RagPassage(
        id: json['id'] as String? ?? '',
        concept: json['concept'] as String? ?? '',
        question: json['question'] as String? ?? '',
        text: json['text'] as String? ?? '',
      );
}

class RagService {
  List<RagPassage> _passages = [];
  bool _loaded = false;

  bool get isLoaded => _loaded;
  int get passageCount => _passages.length;
  List<RagPassage> get allPassages => List.unmodifiable(_passages);

  Future<void> load() async {
    if (_loaded) return;
    final raw = await rootBundle.loadString('assets/rag/rag_index.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final list = data['passages'] as List<dynamic>;
    _passages = list
        .map((e) => RagPassage.fromJson(e as Map<String, dynamic>))
        .toList();
    _loaded = true;
  }

  /// Simple keyword retrieval: score passages by how many query
  /// words appear in the concept/question/text. Returns top [limit].
  List<RagPassage> retrieve(String query, {int limit = 3}) {
    if (!_loaded || _passages.isEmpty) return const [];
    final words = query
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.length > 2)
        .toSet();
    if (words.isEmpty) return _passages.take(limit).toList();
    final scored = <({RagPassage passage, int score})>[];
    for (final p in _passages) {
      final haystack =
          '${p.concept} ${p.question} ${p.text}'.toLowerCase();
      var score = 0;
      for (final w in words) {
        if (haystack.contains(w)) score++;
      }
      if (score > 0) scored.add((passage: p, score: score));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(limit).map((e) => e.passage).toList();
  }

  /// Concepts available in the corpus, for the Learn browser.
  List<String> get concepts {
    final set = <String>{};
    for (final p in _passages) {
      if (p.concept.isNotEmpty) set.add(p.concept);
    }
    final list = set.toList()..sort();
    return list;
  }
}
