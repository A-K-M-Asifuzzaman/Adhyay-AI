import 'package:flutter/foundation.dart';

import '../../../core/content/models.dart';

/// Contract 4.2 additions to the final answer, read from [TutorAnswer.extras]. Every field
/// is optional; anything malformed reads as absent rather than failing the answer.

String? _s(Object? v) => v is String && v.isNotEmpty ? v : null;

List<String> _strings(Object? v) => [
  if (v is List)
    for (final s in v)
      if (s is String && s.isNotEmpty) s,
];

/// `verification`: what the server checked. Never a percentage.
@immutable
class AnswerVerification {
  const AnswerVerification({this.source, this.calculation});

  /// `verified`, `insufficient` or `unavailable`.
  final String? source;

  /// `verified`, `failed`, `not_applicable` or `unavailable`.
  final String? calculation;
}

@immutable
class ReferenceCandidate {
  const ReferenceCandidate({
    required this.pageId,
    this.printedPage,
    this.label,
  });

  final String pageId;
  final String? printedPage;
  final String? label;
}

/// `reference`: the page/exercise the question named, as the server resolved it.
@immutable
class AnswerReference {
  const AnswerReference({
    required this.status,
    this.pageId,
    this.printedPage,
    this.exercise,
    this.question,
    this.subquestion,
    this.candidates = const [],
  });

  /// `resolved`, `ambiguous`, `not_found` or `none`.
  final String status;
  final String? pageId, printedPage, exercise, question, subquestion;
  final List<ReferenceCandidate> candidates;
}

@immutable
class AnswerMath {
  const AnswerMath({
    this.problem,
    this.concept,
    this.given = const [],
    this.formula,
    this.steps = const [],
    this.finalAnswer,
    this.checkMethod,
    this.checkPassed,
    this.checkDetail,
  });

  final String? problem, concept, formula, finalAnswer;
  final List<String> given, steps;

  /// `substitution`, `re-evaluation` or `equivalence`.
  final String? checkMethod;
  final bool? checkPassed;
  final String? checkDetail;
}

/// `transcription`: a maths problem read from a scanned page (or typed), which the learner
/// confirms or corrects before it is solved.
@immutable
class AnswerTranscription {
  const AnswerTranscription({
    required this.status,
    this.problemText,
    this.mathExpression,
    this.readMethod,
    this.pageId,
    this.printedPage,
    this.checks = const [],
  });

  /// `provisional`, `confirmed` or `failed`.
  final String status;
  final String? problemText, mathExpression, readMethod, pageId, printedPage;
  final List<({String name, bool passed})> checks;

  bool get provisional => status == 'provisional';
  bool get failed => status == 'failed';

  /// What the learner is asked to confirm or correct.
  String get editable => mathExpression ?? problemText ?? '';
}

extension TutorAnswerExtras on TutorAnswer {
  AnswerTranscription? get transcription {
    final t = extras['transcription'];
    final status = _s(t?['status']);
    if (t == null || status == null) return null;
    return AnswerTranscription(
      status: status,
      problemText: _s(t['problem_text']),
      mathExpression: _s(t['math_expression']),
      readMethod: _s(t['read_method']),
      pageId: _s(t['page_id']),
      printedPage: _s(t['printed_page']?.toString()),
      checks: [
        if (t['checks'] is List)
          for (final c in t['checks']! as List)
            if (c is Map && _s(c['name']) != null && c['passed'] is bool)
              (name: c['name']! as String, passed: c['passed']! as bool),
      ],
    );
  }

  /// `action.intent`: `practice`, `visualize` or `prerequisite`.
  String? get actionIntent => _s(extras['action']?['intent']);

  bool get needsClarification => status == 'needs_clarification';

  AnswerVerification? get verification {
    final v = extras['verification'];
    if (v == null) return null;
    final result = AnswerVerification(
      source: _s(v['source']),
      calculation: _s(v['calculation']),
    );
    return result.source == null && result.calculation == null ? null : result;
  }

  AnswerReference? get reference {
    final r = extras['reference'];
    final status = _s(r?['status']);
    if (r == null || status == null) return null;
    return AnswerReference(
      status: status,
      pageId: _s(r['page_id']),
      printedPage: _s(r['printed_page']),
      exercise: _s(r['exercise']),
      question: _s(r['question']),
      subquestion: _s(r['subquestion']),
      candidates: [
        if (r['candidates'] is List)
          for (final c in r['candidates']! as List)
            if (c is Map && _s(c['page_id']) != null)
              ReferenceCandidate(
                pageId: c['page_id']! as String,
                printedPage: _s(c['printed_page']),
                label: _s(c['label']),
              ),
      ],
    );
  }

  AnswerMath? get math {
    final m = extras['math'];
    if (m == null) return null;
    final check = m['check'] is Map ? asJson(m['check']) : null;
    final result = AnswerMath(
      problem: _s(m['problem']),
      concept: _s(m['concept']),
      given: _strings(m['given']),
      formula: _s(m['formula']),
      steps: _strings(m['steps']),
      finalAnswer: _s(m['final_answer']),
      checkMethod: _s(check?['method']),
      checkPassed: check?['passed'] is bool ? check!['passed']! as bool : null,
      checkDetail: _s(check?['detail']),
    );
    return result.steps.isEmpty && result.finalAnswer == null ? null : result;
  }

  /// Handed to `VisualizationView` as is; that widget validates it (contract 4.3).
  Map<String, dynamic>? get visualization => extras['visualization'];

  List<String> get mathExplanation =>
      _strings(extras['explanation']?['sentences']);
}
