import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../services/local_ai_service.dart';
import '../services/rag_service.dart';
import '../theme.dart';

/// Learn Trading (user decision, 2026-11-29): a structured lesson
/// path in five modules, plus a Watch & Learn watchlist module
/// (added 2026-11-30 from a user-supplied reel), with Ask AI kept
/// at the top of the same screen on the existing local LoRA + RAG
/// wiring.
///
/// Lessons ship as app/assets/lessons.json — an array of
/// {module: "a".."f", order, title, body, note?} authored from the
/// course corpus (the watchlist entries are film/series lessons). The screen renders whatever lessons the file
/// contains; a module with no lessons yet says so plainly instead
/// of inventing content. The CRT lesson (module b) carries its
/// required honest note in the data itself: an unproven model.
class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key});

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _Lesson {
  const _Lesson({
    required this.module,
    required this.order,
    required this.title,
    required this.body,
    this.note,
  });

  final String module;
  final int order;
  final String title;
  final String body;
  final String? note;

  factory _Lesson.fromJson(Map<String, dynamic> json) => _Lesson(
        module: (json['module'] as String? ?? '').trim().toLowerCase(),
        order: (json['order'] as num?)?.toInt() ?? 0,
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        note: (json['note'] as String?)?.trim().isEmpty ?? true
            ? null
            : (json['note'] as String).trim(),
      );
}

/// The modules of the path, in order (a–e the user's structure;
/// f is the Watch & Learn watchlist, added 2026-11-30).
const Map<String, (String, String)> _moduleMeta = {
  'a': (
    'Trading Basics & Candle Anatomy',
    'What a candle is, how price is read, and the vocabulary every later module uses.',
  ),
  'b': (
    'Candlestick Patterns — With Context',
    'Patterns mean little on their own; location and context decide. Includes candle prediction and the CRT model — labelled unproven.',
  ),
  'c': (
    'SMC / ICT Core',
    'Market structure, liquidity, order blocks, fair value gaps and equilibrium.',
  ),
  'd': (
    'Daily Bias & the Previous-Day Candle',
    'Set the day\'s bias before the session from the previous day\'s candle and the pre-market routine.',
  ),
  'e': (
    'Risk & Discipline',
    'The 1% risk rule, the daily loss limit, and the pre-market checklist routine.',
  ),
  'f': (
    'Watch & Learn',
    'Films and series that teach trading psychology and discipline — not strategy. Optional enrichment alongside Module E: watch what happens when real traders break the rules this app enforces.',
  ),
};

class _LearnScreenState extends State<LearnScreen> {
  final _rag = RagService();
  final _ai = LocalAiService();
  final _questionCtrl = TextEditingController();

  bool _loaded = false;
  bool _asking = false;
  bool _engineReady = false;
  String? _answer;
  List<RagPassage> _sources = [];

  List<_Lesson> _lessons = [];
  String _selectedModule = 'a';
  _Lesson? _selectedLesson;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _rag.load();
    await _loadLessons();
    _engineReady = await _ai.textReady();
    if (mounted) setState(() => _loaded = true);
    // Start the bundled local engine in the background; answers
    // are generated on this device only (own-model order,
    // 2026-11-29).
    _ai.ensureTextStarted().then((ok) {
      if (mounted) setState(() => _engineReady = ok);
    });
  }

  Future<void> _loadLessons() async {
    try {
      final raw = await rootBundle.loadString('assets/lessons.json');
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final lessons = decoded
            .whereType<Map<String, dynamic>>()
            .map(_Lesson.fromJson)
            .where((l) => _moduleMeta.containsKey(l.module))
            .toList()
          ..sort((a, b) {
            final byModule = a.module.compareTo(b.module);
            return byModule != 0 ? byModule : a.order.compareTo(b.order);
          });
        _lessons = lessons;
        _selectedLesson = _firstLessonOf(_selectedModule);
      }
    } catch (_) {
      // No lessons file bundled (or unreadable): the structure
      // still renders, with honest per-module empty states.
      _lessons = [];
    }
  }

  List<_Lesson> _lessonsOf(String module) =>
      _lessons.where((l) => l.module == module).toList();

  _Lesson? _firstLessonOf(String module) {
    final list = _lessonsOf(module);
    return list.isEmpty ? null : list.first;
  }

  @override
  void dispose() {
    _questionCtrl.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final question = _questionCtrl.text.trim();
    if (question.isEmpty || _asking) return;
    setState(() {
      _asking = true;
      _answer = null;
      _sources = [];
    });
    final passages = _rag.retrieve(question);
    final grounded = await _ai.askGrounded(
      question: question,
      ragPassages: passages.map((p) => p.text).toList(),
    );
    if (!mounted) return;
    setState(() {
      _asking = false;
      _sources = passages;
      _answer = grounded ??
          (_engineReady
              ? 'The request failed. The retrieved course passages are shown below.'
              : 'The local AI engine is not running, so here are the most relevant course passages directly:');
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    return Padding(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ZsScreenBand(
            eyebrow: 'Structured Course Path • From the Course Corpus',
            title: 'Learn Trading',
            subtitle:
                'Five lesson modules, in order, plus a Watch & Learn list. Work through the lessons, then ask the AI anything — answers are grounded in the same course material.',
            trailing: ZsBadge(
              _engineReady ? 'Local Model Ready' : 'Passages Only',
              color: _engineReady ? ZsColors.green : ZsColors.gold,
              dot: true,
            ),
          ),
          _askPanel(),
          const SizedBox(height: ZsSpace.md),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 340, child: _moduleList()),
                const SizedBox(width: ZsSpace.md),
                Expanded(child: _reader()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // Ask AI (kept at the top, same local LoRA + RAG wiring)
  // ----------------------------------------------------------------
  Widget _askPanel() {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.smart_toy, size: 18, color: ZsColors.gold),
              const SizedBox(width: 6),
              const Expanded(child: Text('Ask AI', style: ZsText.titleSm)),
              ZsCaps(_engineReady
                  ? 'ZoneSight local model • RAG-grounded'
                  : 'Engine off • Course passages only'),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _questionCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Ask about a trading concept',
                    hintText: 'What is an order block?',
                    isDense: true,
                  ),
                  onSubmitted: (_) => _ask(),
                ),
              ),
              const SizedBox(width: ZsSpace.md),
              ElevatedButton(
                onPressed: _asking ? null : _ask,
                child: _asking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: ZsColors.onGold))
                    : const Text('Ask'),
              ),
            ],
          ),
          if (_answer != null) ...[
            const SizedBox(height: 12),
            Text(_answer!, style: ZsText.bodyMd),
          ],
          if (_sources.isNotEmpty) ...[
            const SizedBox(height: 10),
            const ZsCaps('Sources'),
            const SizedBox(height: 6),
            ..._sources.take(3).map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.concept,
                          style: ZsText.bodySm.copyWith(
                              color: ZsColors.gold,
                              fontWeight: FontWeight.w700)),
                      Text(p.text,
                          style: ZsText.bodySm
                              .copyWith(color: ZsColors.textVariant)),
                    ],
                  ),
                )),
          ],
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // Module path (left): modules in order, lessons of the selected
  // module listed under its header.
  // ----------------------------------------------------------------
  Widget _moduleList() {
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: ListView(
        children: [
          const ZsCaps('Lesson Path'),
          const SizedBox(height: 10),
          for (final entry in _moduleMeta.entries) ...[
            _moduleHeader(entry.key, entry.value),
            if (_selectedModule == entry.key) _lessonRows(entry.key),
            const SizedBox(height: 8),
          ],
          if (_lessons.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Lessons are being prepared from the course corpus. The module structure is final; lesson content lands in the first content update.',
                style: ZsText.bodySm.copyWith(color: ZsColors.muted),
              ),
            ),
        ],
      ),
    );
  }

  Widget _moduleHeader(String module, (String, String) meta) {
    final selected = _selectedModule == module;
    final count = _lessonsOf(module).length;
    return InkWell(
      onTap: () => setState(() {
        _selectedModule = module;
        _selectedLesson = _firstLessonOf(module);
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? ZsColors.panelHigh : Colors.transparent,
          border: Border.all(
              color: selected ? ZsColors.gold : ZsColors.border),
          borderRadius: BorderRadius.circular(ZsRadii.md),
        ),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: selected ? ZsColors.gold : ZsColors.panelHighest,
                borderRadius: BorderRadius.circular(ZsRadii.sm),
              ),
              child: Center(
                child: Text(
                  module.toUpperCase(),
                  style: ZsText.dataSm.copyWith(
                    color: selected ? ZsColors.onGold : ZsColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(meta.$1,
                      style: ZsText.bodyMd.copyWith(
                          fontWeight: FontWeight.w600,
                          color: selected ? ZsColors.gold : ZsColors.text)),
                  Text(
                    count == 0
                        ? 'Lessons in preparation'
                        : '$count lesson${count == 1 ? '' : 's'}',
                    style: ZsText.bodySm.copyWith(color: ZsColors.muted),
                  ),
                ],
              ),
            ),
            Icon(selected ? Icons.expand_less : Icons.expand_more,
                size: 18, color: ZsColors.muted),
          ],
        ),
      ),
    );
  }

  Widget _lessonRows(String module) {
    final lessons = _lessonsOf(module);
    if (lessons.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 2),
        child: Text(
          'No lessons in this module yet.',
          style: ZsText.bodySm.copyWith(color: ZsColors.muted),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        children: lessons.map((lesson) {
          final selected = _selectedLesson == lesson;
          return InkWell(
            onTap: () => setState(() => _selectedLesson = lesson),
            child: Container(
              margin: const EdgeInsets.only(bottom: 3),
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: selected
                    ? ZsColors.gold.withOpacity(0.10)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(ZsRadii.sm),
                border: Border(
                  left: BorderSide(
                    color: selected ? ZsColors.gold : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Text('${lesson.order}.',
                      style: ZsText.dataSm.copyWith(color: ZsColors.muted)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(lesson.title,
                        style: ZsText.bodySm.copyWith(
                            fontSize: 13,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: selected
                                ? ZsColors.text
                                : ZsColors.textVariant)),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ----------------------------------------------------------------
  // Lesson reader (right)
  // ----------------------------------------------------------------
  Widget _reader() {
    final meta = _moduleMeta[_selectedModule]!;
    final lesson = _selectedLesson;
    return ZsPanel(
      padding: const EdgeInsets.all(ZsSpace.md),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ZsCaps('Module ${_selectedModule.toUpperCase()} • ${meta.$1}',
                color: ZsColors.gold),
            const SizedBox(height: 8),
            if (lesson == null) ...[
              Text(meta.$1, style: ZsText.headlineMd),
              const SizedBox(height: 8),
              Text(meta.$2,
                  style: ZsText.bodyMd.copyWith(color: ZsColors.textVariant)),
              const SizedBox(height: 12),
              Text(
                _lessonsOf(_selectedModule).isEmpty
                    ? 'Lessons for this module are being prepared from the course corpus and will appear here.'
                    : 'Pick a lesson from the list to read it here.',
                style: ZsText.bodySm.copyWith(color: ZsColors.muted),
              ),
            ] else ...[
              Text(lesson.title, style: ZsText.headlineMd),
              const SizedBox(height: 10),
              Text(lesson.body,
                  style: ZsText.bodyMd.copyWith(height: 1.55)),
              if (lesson.note != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: ZsColors.gold.withOpacity(0.07),
                    border: Border.all(
                        color: ZsColors.gold.withOpacity(0.45)),
                    borderRadius: BorderRadius.circular(ZsRadii.md),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ZsCaps('Honest Note', color: ZsColors.gold),
                      const SizedBox(height: 5),
                      Text(lesson.note!,
                          style: ZsText.bodySm
                              .copyWith(color: ZsColors.textVariant)),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
