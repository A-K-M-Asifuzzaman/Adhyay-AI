// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Adhyay';

  @override
  String get tabHome => 'Home';

  @override
  String get tabLearn => 'Learn';

  @override
  String get tabTeacher => 'AI Teacher';

  @override
  String get tabPractice => 'Practice';

  @override
  String get tabProfile => 'Profile';

  @override
  String get retry => 'Try again';

  @override
  String get loading => 'Loading';

  @override
  String get homeHeadline => 'Learn from the page, not from guesses.';

  @override
  String get homeSubtitle =>
      'Adhyay teaches from your NCTB textbook and shows the exact page behind every answer.';

  @override
  String get homeHowTitle => 'How a lesson works';

  @override
  String get homeStepReadTitle => 'Read the page';

  @override
  String get homeStepReadBody => 'Open your textbook chapter, page by page.';

  @override
  String get homeStepAskTitle => 'Ask your AI teacher';

  @override
  String get homeStepAskBody =>
      'Ask in Bangla or English about what you are reading.';

  @override
  String get homeStepCheckTitle => 'Check the source';

  @override
  String get homeStepCheckBody =>
      'Every answer links to the page it came from, or says clearly that the book does not cover it.';

  @override
  String get homeStepPracticeTitle => 'Practise and track';

  @override
  String get homeStepPracticeBody =>
      'Answer chapter questions and see progress built from your real answers.';

  @override
  String get homeClassEmptyTitle => 'No class chosen yet';

  @override
  String get homeClassEmptyBody =>
      'After you sign in, choose your class (6–10) and medium to see your books here.';

  @override
  String get learnTitle => 'Your library';

  @override
  String get learnEmptyTitle => 'No textbooks yet';

  @override
  String get learnEmptyBody =>
      'Books appear here once verified NCTB textbooks for your class are added. Adhyay never shows a book without a confirmed source.';

  @override
  String get teacherTitle => 'AI Teacher';

  @override
  String get teacherEmptyTitle => 'Ask about a page you are reading';

  @override
  String get teacherEmptyBody =>
      'Answers will cite the textbook page they come from. When the book does not cover a question, your teacher will say so.';

  @override
  String get teacherComposerLabel => 'Your question';

  @override
  String get teacherComposerHelper =>
      'Open a book chapter first to ask a question.';

  @override
  String get practiceTitle => 'Practice';

  @override
  String get practiceEmptyTitle => 'No practice sets yet';

  @override
  String get practiceEmptyBody =>
      'Chapter quizzes are checked on the server, so the score you see is the one that counts.';

  @override
  String get profileTitle => 'Profile';

  @override
  String get profileSignedOutTitle => 'Not signed in';

  @override
  String get profileSignedOutBody =>
      'Accounts arrive in the next update. The settings below are saved on this device.';

  @override
  String get appearanceTitle => 'Appearance';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Daylight';

  @override
  String get themeDark => 'Night Sky';

  @override
  String get languageTitle => 'Language';

  @override
  String get languageSystem => 'Device';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageBangla => 'বাংলা';

  @override
  String get aboutTitle => 'About this build';

  @override
  String get serviceTitle => 'Adhyay service';

  @override
  String get serviceChecking => 'Checking connection…';

  @override
  String serviceOk(String version) {
    return 'Connected · API $version';
  }

  @override
  String get licensesTitle => 'Open-source licences';

  @override
  String get showPassword => 'Show password';

  @override
  String get hidePassword => 'Hide password';

  @override
  String get errorTitle => 'Couldn’t load';

  @override
  String get errorNetwork =>
      'Can’t reach Adhyay. Check your internet connection.';

  @override
  String get errorTimeout => 'The server took too long to respond.';

  @override
  String get errorUnavailable => 'This service is temporarily unavailable.';

  @override
  String get errorSignIn => 'Please sign in to continue.';

  @override
  String get errorNotConfigured => 'This build has no server configured.';

  @override
  String get errorGeneric => 'Something went wrong.';

  @override
  String get profileOpen => 'Profile and settings';

  @override
  String get demoBadge => 'Demonstration';

  @override
  String get demoBookNotice =>
      'Self-authored demonstration book, not an NCTB textbook. Nothing in it is quoted from an NCTB book.';

  @override
  String bookMeta(String grade, String year) {
    return 'Class $grade, $year edition';
  }

  @override
  String pageLabel(String page) {
    return 'Page $page';
  }

  @override
  String pdfPageLabel(String page) {
    return 'PDF page $page';
  }

  @override
  String chapterLabel(String number) {
    return 'Chapter $number';
  }

  @override
  String homeMapLabel(String section) {
    return 'Map of this book\'s chapters. You are at $section.';
  }

  @override
  String get homeMapLabelStart => 'Map of this book\'s chapters.';

  @override
  String get homeContinueTitle => 'Continue reading';

  @override
  String get homeStartTitle => 'Start reading';

  @override
  String get homeContinueAction => 'Continue';

  @override
  String get homeStartAction => 'Open chapter';

  @override
  String get homeAskAction => 'Ask the teacher';

  @override
  String get homeChaptersTitle => 'In this book';

  @override
  String get learnOpenPdf => 'Original book (PDF)';

  @override
  String get learnPdfOnly => 'Original page only';

  @override
  String get learnMoreBooks =>
      'Other subjects appear here once their books are verified.';

  @override
  String get readerAsk => 'Ask about this section';

  @override
  String readerOriginalPage(String page) {
    return 'Original page $page';
  }

  @override
  String get readerOpenOriginal => 'Open original page';

  @override
  String get readerNext => 'Next section';

  @override
  String get readerGlossaryTitle => 'Words in this section';

  @override
  String get readerFallbackTitle => 'Shown on the original page';

  @override
  String get readerFallbackText => 'Text version';

  @override
  String get readerPdfOnlyTitle => 'Read this section on the original page';

  @override
  String get readerPdfOnlyBody => 'It hasn\'t been converted to text yet.';

  @override
  String get readerMissingTitle => 'This section isn\'t available';

  @override
  String get readerMissingBody =>
      'It may have moved in a newer edition. Go back to the library to choose a section.';

  @override
  String get readerBackToLibrary => 'Back to library';

  @override
  String get readerOpening => 'Opening the section';

  @override
  String get sourceTitle => 'Original page';

  @override
  String get sourceQuoteTitle => 'Cited passage';

  @override
  String get sourcePageTextTitle => 'Text on this page';

  @override
  String get sourceMatched => 'The quote matches this page\'s text exactly.';

  @override
  String get sourceMatchedNote =>
      'This checks the wording, not whether the answer is right.';

  @override
  String get sourceUnverified =>
      'This quote has not been verified against the page.';

  @override
  String get sourceMismatch =>
      'This quote does not match the page text, so nothing is highlighted.';

  @override
  String sourceImageLabel(String page) {
    return 'Image of original page $page. The page text is below.';
  }

  @override
  String get sourceRendering => 'Preparing the original page';

  @override
  String get sourceImageFailed =>
      'Couldn\'t show the page image. Its text is below.';

  @override
  String get sourceNoPdfPage => 'This source has no original page to open.';

  @override
  String get teacherDemoNotice =>
      'Demonstration mode: answers are prepared samples from the demonstration book, not live AI. Only a few questions have answers.';

  @override
  String teacherScope(String scope) {
    return 'Searching $scope';
  }

  @override
  String get teacherSuggestions => 'Try asking';

  @override
  String get teacherComposerHint => 'Ask about your book';

  @override
  String get teacherSend => 'Send question';

  @override
  String get teacherStageStarting => 'Sending your question';

  @override
  String get teacherStageRetrieving => 'Searching the book';

  @override
  String get teacherStageVerifying => 'Checking the quotes against the pages';

  @override
  String get teacherStageAnswering => 'Writing the answer';

  @override
  String teacherAnswerFrom(String count) {
    return 'From $count pages of the book';
  }

  @override
  String get teacherAnswerFromOne => 'From one page of the book';

  @override
  String get teacherDemoAnswer =>
      'Prepared demonstration answer, not generated live';

  @override
  String get teacherSourcesTitle => 'Sources';

  @override
  String teacherSourceMark(String n) {
    return 'source $n';
  }

  @override
  String teacherOpenPage(String page) {
    return 'Open page $page';
  }

  @override
  String teacherOpenPageSemantics(String n, String page) {
    return 'Source $n: open page $page of the original book';
  }

  @override
  String teacherEvidenceId(String id) {
    return 'Evidence ID $id';
  }

  @override
  String get teacherStatusMatched => 'Quote matches the page text';

  @override
  String get teacherStatusUnverified => 'Not verified against the page';

  @override
  String get teacherAbstainTitle => 'Your book doesn\'t answer this';

  @override
  String teacherAbstainBody(String scope) {
    return 'I searched $scope and won\'t guess beyond the book.';
  }

  @override
  String get teacherEditQuestion => 'Edit question';

  @override
  String get teacherOfflineTitle => 'You seem to be offline';

  @override
  String get teacherOfflineBody =>
      'Reading still works. The teacher needs a connection, and your question is kept.';

  @override
  String get teacherFailedTitle => 'Couldn\'t get an answer';

  @override
  String get teacherBackToReading => 'Back to reading';
}
