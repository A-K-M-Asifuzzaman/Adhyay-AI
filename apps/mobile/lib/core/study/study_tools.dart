// F-03 study tools: step-by-step maths and reading a question from a photo, both on the
// Adhyay server (nothing is sent to any other service and nothing is stored there).
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../auth/auth.dart';
import '../content/content_repository.dart';
import '../content/models.dart';

class MathSolution {
  const MathSolution({
    required this.kind,
    required this.problem,
    required this.steps,
    required this.answer,
    this.visualization,
  });

  factory MathSolution.fromJson(Map<String, Object?> json) {
    final steps = json['steps'];
    if (json['answer'] is! String ||
        json['problem'] is! String ||
        json['kind'] is! String ||
        steps is! List ||
        steps.any((s) => s is! String)) {
      throw const ApiException(ApiErrorCode.badResponse);
    }
    return MathSolution(
      kind: json['kind']! as String,
      problem: json['problem']! as String,
      steps: [for (final s in steps) s as String],
      answer: json['answer']! as String,
      visualization: json['visualization'] is Map
          ? asJson(json['visualization'])
          : null,
    );
  }

  final String kind;
  final String problem;
  final List<String> steps;
  final String answer;
  final Map<String, Object?>? visualization;
}

class PhotoText {
  const PhotoText({required this.text, required this.confidence});

  factory PhotoText.fromJson(Map<String, Object?> json) {
    final text = json['text'];
    final confidence = json['mean_confidence'];
    if (text is! String || (confidence != null && confidence is! num)) {
      throw const ApiException(ApiErrorCode.badResponse);
    }
    return PhotoText(text: text, confidence: (confidence as num?)?.toDouble());
  }

  final String text;

  /// Tesseract's mean word confidence (0–100), or null when nothing was read.
  final double? confidence;
}

class StudyToolsRepository {
  StudyToolsRepository(this._api);

  final ApiClient _api;

  Future<MathSolution> solve(String problem, String language) async =>
      (await _api.post('/v1/math/solve', {
        'problem': problem,
        'language': language,
      }, (d) => MathSolution.fromJson(asJson(d)))).data;

  /// The learner chose to have this photo read on the Adhyay server.
  Future<PhotoText> readPhoto(Uint8List bytes, {required bool png}) async =>
      (await _api.post('/v1/photo/text', {
        'image_base64': base64Encode(bytes),
        'content_type': png ? 'image/png' : 'image/jpeg',
        'languages': 'bn+en',
        'consent': true,
      }, (d) => PhotoText.fromJson(asJson(d)))).data;
}

/// Null without the backend: maths steps and photo reading run on the server.
final studyToolsProvider = Provider<StudyToolsRepository?>((ref) {
  ref.watch(sessionOwnerProvider);
  if (!ref.watch(usesApiProvider)) return null;
  return StudyToolsRepository(ref.watch(apiClientProvider));
});
