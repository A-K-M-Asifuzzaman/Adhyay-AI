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
}
