/// Every route path, in one place. Screens navigate with these, never with literals.
abstract final class Routes {
  static const home = '/home';
  static const learn = '/learn';
  static const teacher = '/teacher';
  static const practice = '/practice';
  static const profile = '/profile';
  static const onboarding = '/profile/onboarding';
  static const signIn = '/sign-in';

  /// Choose class, medium and subject (API mode).
  static const choose = '/learn/choose';

  /// Official NCTB books for the learner's class, opened on nctb.gov.bd (links only).
  static const official = '/learn/official';

  static String section(String chapterId, String sectionId) =>
      '$learn/chapter/${Uri.encodeComponent(chapterId)}/section/${Uri.encodeComponent(sectionId)}';

  /// An original page opened from the library or reader (no cited span).
  static String page(String pageId) =>
      '$learn/page/${Uri.encodeComponent(pageId)}';

  /// The original page behind one citation, opened over the teacher's answer.
  static String citation(String citationId) =>
      '$teacher/source/${Uri.encodeComponent(citationId)}';

  static String attempt(String assessmentId, String attemptId) =>
      '$practice/set/${Uri.encodeComponent(assessmentId)}/attempt/${Uri.encodeComponent(attemptId)}';

  static String practiceResult(String assessmentId, String attemptId) =>
      '$practice/set/${Uri.encodeComponent(assessmentId)}/result/${Uri.encodeComponent(attemptId)}';

  static const progress = '$practice/progress';

  /// F-05/F-06: the learning loop after practice.
  static const insights = '$practice/insights';
  static const plan = '$practice/plan';
  static const cards = '$practice/cards';
  static const notes = '$practice/notes';

  /// H-01: practise by SMS/USSD (AppLink), without internet.
  static const connect = '$practice/connect';

  /// Photograph a question; kept on the device only.
  static const photo = '$teacher/photo';
  static const math = '$teacher/math';

  /// The book chooser opened from the AI Teacher; choosing returns to the teacher.
  static const teacherBooks = '$teacher/books';

  /// An original page opened from an AI Teacher answer (a scanned exercise to check).
  static String teacherPage(String pageId) =>
      '$teacher/page/${Uri.encodeComponent(pageId)}';

  /// The page a practice question's explanation cites.
  static String practiceSource(String citationId, {String? attemptId}) =>
      '$practice/source/${Uri.encodeComponent(citationId)}'
      '${attemptId == null ? '' : '?attempt=${Uri.encodeQueryComponent(attemptId)}'}';
}
