// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get libraryCollection => 'Aurora reading collection';

  @override
  String get libraryNoClasses => 'No classes available';

  @override
  String get libraryReadingPosition => 'Your saved reading position';

  @override
  String get readerAppearance => 'Reading appearance';

  @override
  String get readerContents => 'Table of contents';

  @override
  String get readerFollowApp => 'Follow app';

  @override
  String get readerWarmPaper => 'Warm paper';

  @override
  String get readerLargerText => 'Larger reading text';

  @override
  String get readerOpenSpacing => 'More space between lines';

  @override
  String get offlineRevalidate =>
      'Connect to the internet to verify downloads on this device.';

  @override
  String get offlineWithdrawalPending =>
      'Access has been withdrawn. Removal of local files is pending.';

  @override
  String get offlineAccessWithdrawn =>
      'This copy is no longer available offline.';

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
  String get retry => 'Try again';

  @override
  String get loading => 'Loading';

  @override
  String get startupLoading => 'Starting Adhyay…';

  @override
  String get startupSlow =>
      'Adhyay is taking longer to start. Close and reopen the app if this continues.';

  @override
  String get startupFailed =>
      'Adhyay couldn’t start. Try again, or close and reopen the app.';

  @override
  String get homeHeadline => 'Learn from the page, not from guesses.';

  @override
  String get homeDashboardTitle => 'Your study grove';

  @override
  String get homeSubtitle =>
      'Adhyay teaches from the book you open and shows the exact page behind every answer.';

  @override
  String get homeHowTitle => 'How a lesson works';

  @override
  String get homeSubjectsTitle => 'Explore subjects';

  @override
  String get homeBrowseCatalogue => 'Browse the catalogue';

  @override
  String get homeTeacherService =>
      'Ask in Bangla or English. Prepared demo answers are labelled.';

  @override
  String get homeOverviewTitle => 'Learning overview';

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
  String get learnTitle => 'Your library';

  @override
  String get teacherTitle => 'AI Teacher';

  @override
  String get teacherWorkspace => 'Aurora Intelligence';

  @override
  String get teacherWorkspaceDemo => 'Demo: prepared answers, no live AI.';

  @override
  String get teacherContext => 'Learning context';

  @override
  String get teacherChangeContext => 'Change chapter';

  @override
  String get teacherCheckingAccess => 'Checking access to this answer…';

  @override
  String get teacherInspectEvidence => 'Read the excerpt';

  @override
  String get teacherFollowUp => 'Ask a follow-up';

  @override
  String get photoLocalOnly => 'Private on this device';

  @override
  String get teacherEmptyTitle => 'What are you curious about?';

  @override
  String get teacherEmptyBody =>
      'Ask about your chapter and follow the answer back to the book. If the chapter doesn’t cover it, your teacher will say so.';

  @override
  String get teacherComposerLabel => 'Your question';

  @override
  String get practiceTitle => 'Practice';

  @override
  String get practiceArenaTitle => 'Aurora Learning Arena';

  @override
  String get practiceArenaIntro =>
      'Choose a chapter to practise, then use your results to decide what to revisit.';

  @override
  String get practiceWorkspace => 'Chapter practice';

  @override
  String get practiceQuestionMap => 'Question map';

  @override
  String get practiceReviewUnanswered => 'Unanswered questions';

  @override
  String get practiceSubmitting => 'Submitting answers…';

  @override
  String get practiceHistoryGeneric => 'Practice attempt';

  @override
  String get practiceHistoryUnavailable =>
      'Assessment details are unavailable.';

  @override
  String get practiceScoreUnavailable => 'No score available';

  @override
  String get practiceReviewAction => 'Review result';

  @override
  String get practiceOutcomeSummary => 'Question outcomes';

  @override
  String practiceQuestionCount(String count) {
    return '$count questions';
  }

  @override
  String get practiceEvidenceTitle => 'Source evidence';

  @override
  String get practiceEvidenceRead => 'Read the excerpt';

  @override
  String get progressWorkspace => 'Academic Intelligence';

  @override
  String get progressOverview => 'Recorded learning activity';

  @override
  String get progressCompletedCount => 'Chapters marked as read';

  @override
  String get progressAttemptCount => 'Recent submitted attempts';

  @override
  String get progressEvidenceTitle => 'Topic evidence';

  @override
  String get progressNoEvidence => 'No assessment evidence recorded yet.';

  @override
  String get progressNoRevision =>
      'No revision topics were suggested for the recorded attempts.';

  @override
  String get progressLimitedEvidence =>
      'Evidence from a single submitted attempt';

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
  String get appearanceLightweight => 'Lightweight appearance';

  @override
  String get appearanceLightweightDetails =>
      'Use less transparency and motion.';

  @override
  String get appearanceReduceMotion => 'Reduce motion';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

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
  String get demoBookNotice => 'Adhyay\'s own demonstration book.';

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

  @override
  String get signInTitle => 'Sign in';

  @override
  String get signInBody =>
      'Sign in to open your class\'s book and ask the AI teacher about it.';

  @override
  String get signInEmail => 'Email';

  @override
  String get signInPassword => 'Password';

  @override
  String get signInAction => 'Sign in';

  @override
  String get signInCreate => 'Create account';

  @override
  String get signInRequired => 'Enter your email and password.';

  @override
  String get signInEmulatorNotice =>
      'Development sign-in through the local Firebase Auth Emulator. Accounts here are throwaway test accounts: do not use a real password or a student\'s details.';

  @override
  String get signInUnavailable => 'Sign-in isn\'t set up in this build.';

  @override
  String get signInErrorCredentials =>
      'That email and password don\'t match an account.';

  @override
  String get signInErrorEmailInUse =>
      'An account with this email already exists. Sign in instead.';

  @override
  String get signInErrorWeakPassword =>
      'Use a password of at least 6 characters.';

  @override
  String get signInErrorInvalidEmail =>
      'That doesn\'t look like an email address.';

  @override
  String get signInErrorNetwork =>
      'Can\'t reach the sign-in service. Check your connection.';

  @override
  String get signInErrorTooMany =>
      'Too many attempts. Wait a moment and try again.';

  @override
  String get profileSignedInTitle => 'Signed in';

  @override
  String get profileSignOut => 'Sign out';

  @override
  String get profileSignOutNote =>
      'Signing out removes your questions, reading place and class choice from this device.';

  @override
  String get chooseTitle => 'Choose a book';

  @override
  String get chooseBody => 'Available classes will appear here.';

  @override
  String get chooseClass => 'Class';

  @override
  String chooseClassValue(String grade) {
    return 'Class $grade';
  }

  @override
  String get chooseMedium => 'Medium';

  @override
  String get mediumBangla => 'Bangla';

  @override
  String get mediumEnglish => 'English';

  @override
  String get chooseSubject => 'Subject';

  @override
  String get chooseNoSubjects =>
      'No subjects are available for this class and medium in this edition.';

  @override
  String get chooseAction => 'Choose class and subject';

  @override
  String get chooseChange => 'Change class or subject';

  @override
  String get choosePromptTitle => 'Choose your class';

  @override
  String get choosePromptBody =>
      'Pick your class, medium and subject to open its book.';

  @override
  String get bookUnavailableTitle => 'This book isn\'t available';

  @override
  String get bookUnavailableBody =>
      'No book matches this class, medium, subject and edition. Nothing else has been put in its place.';

  @override
  String readerRevision(String edition, String revision) {
    return 'Edition $edition, revision $revision';
  }

  @override
  String get errorForbidden => 'You don\'t have access to this.';

  @override
  String get errorIntegrity =>
      'The original file didn\'t match its published checksum, so it isn\'t shown.';

  @override
  String get teacherStop => 'Stop';

  @override
  String get teacherPartial => 'Draft answer, still being checked';

  @override
  String get teacherCancelledTitle => 'Stopped';

  @override
  String get teacherCancelledBody =>
      'Your question is kept. If the server already received it, Try again loads that same answer instead of asking twice.';

  @override
  String get sourceGoneTitle => 'This source is no longer available';

  @override
  String get sourceGoneBody =>
      'It may belong to an older revision of the book or have been withdrawn. It does not confirm the answer.';

  @override
  String get teacherCancelledNotSent =>
      'Stopped before your question was sent. Nothing was saved; Try again sends it.';

  @override
  String get teacherCancelledSaved =>
      'Stopped showing the answer. The server had already saved it; Try again shows it without asking again.';

  @override
  String get teacherDemoShort =>
      'Demonstration: prepared answers, not live AI.';

  @override
  String get demoBookShort => 'Demonstration book';

  @override
  String get noticeShowDetails => 'Show details';

  @override
  String get noticeHideDetails => 'Hide details';

  @override
  String get zoomOpen => 'Zoom page';

  @override
  String get zoomIn => 'Zoom in';

  @override
  String get zoomOut => 'Zoom out';

  @override
  String get zoomReset => 'Fit page';

  @override
  String zoomLevel(String percent) {
    return '$percent%';
  }

  @override
  String zoomLevelSemantics(String percent) {
    return 'Zoom $percent percent';
  }

  @override
  String get zoomHint => 'Pinch to zoom, drag to move around the page.';

  @override
  String get signInForgot => 'Forgot password?';

  @override
  String get resetTitle => 'Reset your password';

  @override
  String get resetBody =>
      'Enter your account\'s email. If an account exists, a link to choose a new password is sent to it.';

  @override
  String get resetSend => 'Send reset link';

  @override
  String resetSent(String email) {
    return 'If an account exists for $email, a reset link is on its way. Open it, choose a new password, then sign in here.';
  }

  @override
  String get resetEmulatorNote =>
      'Development: the local Auth Emulator records the link instead of sending an email.';

  @override
  String get resetBack => 'Back to sign in';

  @override
  String get offlineTitle => 'Offline reading';

  @override
  String get offlineExplain =>
      'Download this book to read it without a connection. The AI Teacher and Practice still need one.';

  @override
  String get offlineDownload => 'Download for offline reading';

  @override
  String get offlinePreparing => 'Preparing download…';

  @override
  String offlineDownloading(String done, String total) {
    return 'Downloading… $done of $total';
  }

  @override
  String offlineDownloaded(String date) {
    return 'Downloaded on $date. You can read it without a connection.';
  }

  @override
  String get offlineRemove => 'Remove download';

  @override
  String get offlineDamaged =>
      'The downloaded copy failed its integrity check, so it isn\'t used. Download it again.';

  @override
  String get offlineDownloadAgain => 'Download again';

  @override
  String get offlineRightsRestricted =>
      'This book can\'t be kept on your device. Read it online.';

  @override
  String get offlineUpdate =>
      'A newer revision of this book is available. Your downloaded copy is the older revision.';

  @override
  String get offlineUpdateAction => 'Download update';

  @override
  String get offlineRemoveOld => 'Remove old copy';

  @override
  String offlineReading(String date) {
    return 'You\'re offline. Showing the copy you downloaded on $date. The AI Teacher and Practice need a connection.';
  }

  @override
  String get errorNoSpace =>
      'There isn\'t enough storage on this device. Free up some space and try again.';

  @override
  String get practiceDemoNotice =>
      'Questions written for Adhyay\'s demonstration book. Your answers are checked on the server.';

  @override
  String get practiceAiNotice =>
      'AI-generated practice questions, written from this textbook\'s pages and checked against them by software. Not official NCTB questions and not reviewed by a teacher.';

  @override
  String get practiceGeneratedNotice =>
      'Generated from your textbook — not official NCTB or teacher-reviewed';

  @override
  String get practiceGenerate => 'Generate practice for this chapter';

  @override
  String get practiceFormatLabel => 'Question format';

  @override
  String get practiceFormatMcq => 'Multiple choice';

  @override
  String get practiceFormatFill => 'Fill in the blank';

  @override
  String get practiceFormatMixed => 'Both';

  @override
  String get practiceSimilar => 'Practise similar questions';

  @override
  String get practiceChaptersTitle => 'Practise a chapter';

  @override
  String get practiceStart => 'Start practice';

  @override
  String get practiceNoQuestions =>
      'No practice questions for this chapter yet.';

  @override
  String get practiceHistoryTitle => 'Your practice';

  @override
  String get practiceHistoryEmpty =>
      'Practice you finish appears here with its score.';

  @override
  String get practiceInProgress => 'In progress';

  @override
  String get practiceContinue => 'Continue';

  @override
  String practiceScore(String correct, String total) {
    return '$correct of $total correct';
  }

  @override
  String get practiceProgressLink => 'Your progress';

  @override
  String get practiceProgressLinkBody =>
      'The reading and practice recorded for you.';

  @override
  String practiceQuestionCounter(String number, String total) {
    return 'Question $number of $total';
  }

  @override
  String practiceQuestionLabel(String number) {
    return 'Question $number';
  }

  @override
  String get practicePrevious => 'Previous';

  @override
  String get practiceNext => 'Next';

  @override
  String get practiceReview => 'Review answers';

  @override
  String get practiceReviewTitle => 'Review your answers';

  @override
  String practiceAnsweredCount(String answered, String total) {
    return 'Answered $answered of $total';
  }

  @override
  String get practiceAnswered => 'Answered';

  @override
  String get practiceUnanswered => 'Not answered';

  @override
  String get practiceBackToQuestions => 'Back to questions';

  @override
  String get practiceSubmit => 'Submit answers';

  @override
  String get practiceConfirmTitle => 'Submit your answers?';

  @override
  String practiceConfirmUnanswered(String answered, String total) {
    return 'You\'ve answered $answered of $total. Unanswered questions count as incorrect. You can\'t change answers after submitting.';
  }

  @override
  String practiceConfirmAll(String total) {
    return 'You\'ve answered all $total questions. You can\'t change answers after submitting.';
  }

  @override
  String get practiceCancel => 'Keep answering';

  @override
  String get practiceResultTitle => 'Practice result';

  @override
  String get practiceResultNote =>
      'Checked on the server. This is practice, not an exam grade.';

  @override
  String practiceYourAnswer(String answer) {
    return 'Your answer: $answer';
  }

  @override
  String get practiceNotAnswered => 'You didn\'t answer this question.';

  @override
  String practiceCorrectAnswer(String answer) {
    return 'Correct answer: $answer';
  }

  @override
  String get practiceCorrect => 'Correct';

  @override
  String get practiceIncorrect => 'Incorrect';

  @override
  String get practiceExplanation => 'Explanation';

  @override
  String practiceSource(String page) {
    return 'Source: page $page';
  }

  @override
  String get practiceAgain => 'Practise again';

  @override
  String get practiceBack => 'Back to practice';

  @override
  String get progressBasis =>
      'Based only on the reading and practice recorded in this app. It isn\'t a measure of mastery.';

  @override
  String get progressEmptyTitle => 'Nothing recorded yet';

  @override
  String get progressEmptyBody =>
      'Open a chapter or finish a practice set and it will appear here.';

  @override
  String get progressContinue => 'Continue reading';

  @override
  String get progressCompleted => 'Chapters you marked as read';

  @override
  String get progressRecent => 'Recent practice';

  @override
  String get progressRevise => 'Worth revising';

  @override
  String progressWeak(String correct, String total) {
    return '$correct of $total correct in your latest practice of this chapter.';
  }

  @override
  String progressSuggestion(String section, String missed) {
    return 'Re-read “$section” ($missed missed)';
  }

  @override
  String get progressHistory => 'Reading history';

  @override
  String get progressOpened => 'Opened';

  @override
  String get progressMarkedRead => 'Marked as read';

  @override
  String get readerMarkRead => 'Mark chapter as read';

  @override
  String get readerMarkedRead => 'Chapter marked as read.';

  @override
  String get photoTitle => 'Photo question';

  @override
  String get photoNotice =>
      'Adhyay can\'t read photos yet. Your photos stay on this device, marked “Awaiting AI image support”. Nothing is uploaded or sent to the AI Teacher.';

  @override
  String get photoTake => 'Take photo';

  @override
  String get photoChoose => 'Choose from library';

  @override
  String get photoPreview => 'Photo preview';

  @override
  String get photoRetake => 'Retake';

  @override
  String get photoRemove => 'Remove';

  @override
  String get photoNote => 'Add a note (optional)';

  @override
  String get photoSave => 'Save photo question';

  @override
  String get photoSaved => 'Saved on this device.';

  @override
  String get photoSavedTitle => 'Saved on this device';

  @override
  String get photoNoneSaved => 'No saved photo questions.';

  @override
  String get photoNoNote => 'No note';

  @override
  String get photoAwaiting => 'Awaiting AI image support';

  @override
  String get photoDelete => 'Delete photo';

  @override
  String get photoDenied =>
      'Camera access is off for Adhyay. To take a photo, allow it in Settings › Adhyay › Camera. You can still choose a photo from your library.';

  @override
  String get photoUnavailable =>
      'No camera is available on this device right now. You can choose a photo from your library instead.';

  @override
  String get photoTooLarge =>
      'That photo is too large to keep (over 8 MB). Try a smaller one.';

  @override
  String get photoFailed => 'The photo couldn\'t be read or saved. Try again.';

  @override
  String get readerMarkedReadQueued =>
      'Marked as read on this device. It will be saved to your progress when you\'re online.';

  @override
  String get sourceCreditLabel => 'Source credit';

  @override
  String sourceCreditSemantics(String credit) {
    return 'Source credit: $credit';
  }

  @override
  String get sourceUnavailableTitle => 'This source can\'t be shown';

  @override
  String get sourceUnavailableBody => 'This page isn\'t available here.';

  @override
  String get sourcePdfNotPermitted =>
      'The original page image isn\'t available for this book.';

  @override
  String get teacherKindChecked =>
      'AI explanation, checked against the cited pages';

  @override
  String get teacherKindCheckedDetail =>
      'Each sentence was compared with the textbook pages below. Checks can miss mistakes, so open a page if you are unsure.';

  @override
  String get teacherKindTextbook => 'The textbook\'s own words';

  @override
  String get teacherKindTextbookDetail =>
      'Quoted directly from the pages below.';

  @override
  String get teacherKindUnavailable => 'AI explanation unavailable right now';

  @override
  String get teacherKindUnavailableDetail =>
      'Textbook mode still works: the book\'s own words are shown instead.';

  @override
  String get teacherKindLimit => 'AI explanation limit reached';

  @override
  String get teacherKindLimitDetail =>
      'Textbook mode is still available. You can ask for an AI explanation again later.';

  @override
  String get libraryAcademicYear => 'Academic year';

  @override
  String get libraryAllSubjects => 'All subjects';

  @override
  String get libraryBooks => 'Textbooks';

  @override
  String get librarySearch => 'Search this book';

  @override
  String get librarySearchWords => 'Words or phrase';

  @override
  String get libraryNoSearchResults => 'No pages match those words.';

  @override
  String get libraryBookmarks => 'Bookmarks';

  @override
  String get readerAddBookmark => 'Bookmark this page';

  @override
  String get readerRemoveBookmark => 'Remove bookmark';

  @override
  String get readerAskPage => 'Ask about this page';

  @override
  String get readerHighlight => 'Highlight';

  @override
  String get readerRemoveHighlight => 'Remove highlight';

  @override
  String get readerAskSelection => 'Ask AI Teacher';

  @override
  String readerExplainSelection(String excerpt) {
    return 'Explain this passage: “$excerpt”';
  }

  @override
  String get libraryPreviousMatches => 'Previous matches';

  @override
  String get libraryMoreMatches => 'More matches';

  @override
  String get teacherPageScope => 'This question uses the selected page.';

  @override
  String get teacherFollowUpComposer => 'Follow-up question';

  @override
  String get teacherNewQuestion => 'Start a new question';

  @override
  String get teacherKindCorrection => 'Your book says otherwise';

  @override
  String get teacherKindCorrectionDetail =>
      'Your question assumes something the book says differently. Read the cited page.';

  @override
  String get mathTitle => 'Solve a maths problem';

  @override
  String get mathIntro =>
      'Type a sum, a fraction or percentage problem, or an equation with one unknown. Each step is worked out exactly.';

  @override
  String get mathProblemLabel => 'Maths problem';

  @override
  String get mathSolve => 'Solve step by step';

  @override
  String get mathSteps => 'Steps';

  @override
  String get mathAnswer => 'Answer';

  @override
  String get mathUnsupported =>
      'This can\'t be solved here. Try arithmetic, fractions, percentages, or an equation with one unknown (for example 2x + 3 = 11).';

  @override
  String get mathNeedsServer =>
      'Step-by-step solving needs a connection to the Adhyay service.';

  @override
  String get photoRead => 'Read the question';

  @override
  String get photoReadNotice =>
      'The photo is sent once to the Adhyay server to read its text, and is not stored there.';

  @override
  String get photoReadFailed =>
      'The photo couldn\'t be read. Try a sharper photo, or type the question.';

  @override
  String get photoReadLabel => 'Question from the photo';

  @override
  String get photoReadHelper => 'Check and correct the text before using it.';

  @override
  String get photoAskTeacher => 'Ask the AI Teacher';

  @override
  String get practiceTypeNumber => 'Your answer (a number)';

  @override
  String get practiceTypeAnswer => 'Your answer';

  @override
  String practiceTimeLeft(String clock) {
    return 'Time left: $clock';
  }

  @override
  String practiceStartExam(String minutes) {
    return 'Timed test ($minutes minutes)';
  }

  @override
  String get voiceTitle => 'Ask by voice';

  @override
  String get voiceBangla => 'বাংলা';

  @override
  String get voiceEnglish => 'English';

  @override
  String get voiceListening => 'Listening… say your question.';

  @override
  String get voiceEditHint =>
      'Check the words and correct them before you use them.';

  @override
  String get voiceTranscript => 'Your question';

  @override
  String get voiceUnavailable =>
      'Voice input isn\'t available for this language on this phone, or the microphone is off. You can still type.';

  @override
  String get voicePermissionDenied =>
      'The microphone is off for Adhyay. Turn it on in the phone\'s Settings.';

  @override
  String get voiceNeedsOnline =>
      'This phone can\'t recognise this language without the internet. If you allow it, the phone\'s online speech service (Google or Apple) will hear your voice; Adhyay never receives the audio.';

  @override
  String get voiceAllowOnline => 'Allow online recognition';

  @override
  String get voiceFailed => 'Didn\'t catch that. Try again.';

  @override
  String get voiceCancel => 'Cancel';

  @override
  String get voiceStop => 'Stop';

  @override
  String get voiceRetry => 'Say it again';

  @override
  String get voiceUse => 'Use this question';

  @override
  String get voiceNoTtsVoice =>
      'No voice for this language is installed on this phone.';

  @override
  String get voiceReadAloud => 'Read aloud';

  @override
  String get voiceStopReading => 'Stop reading';

  @override
  String get voiceSlow => 'Slower';

  @override
  String get recTitle => 'Next for you';

  @override
  String recWeak(String concept, String correct, String answers) {
    return 'Practise $concept: $correct of your $answers answers were right.';
  }

  @override
  String recInsufficient(String concept, String answers, String needed) {
    return 'Answer a few more questions on $concept ($answers of $needed so far) so Adhyay can estimate it.';
  }

  @override
  String recMistakes(String wrong) {
    return 'Review your $wrong wrong answers from this week.';
  }

  @override
  String recCards(String due) {
    return '$due flashcards are due today.';
  }

  @override
  String get recRead => 'Finish the chapter you were reading.';

  @override
  String recPlanned(String minutes, String days) {
    return 'Today\'s plan: $minutes minutes. $days days to your exam.';
  }

  @override
  String get recSecure =>
      'Every topic you\'ve practised looks secure. Try a timed test.';

  @override
  String get recExamSoon => 'Your exam is close: take a timed test.';

  @override
  String get insightsTitle => 'My learning';

  @override
  String get insightsLink => 'Mastery, accuracy and trends from your answers';

  @override
  String get planTitle => 'Study plan';

  @override
  String get planLink => 'A day-by-day plan up to your exam';

  @override
  String get cardsTitle => 'Flashcards';

  @override
  String get cardsLink => 'Review at the right time, so you remember';

  @override
  String get notesTitle => 'My notes';

  @override
  String get notesLink => 'Your notes, linked to the book';

  @override
  String get insightsBasis =>
      'Worked out only from your own graded answers. Mastery is an estimate from a standard model (Bayesian Knowledge Tracing) whose settings are not yet tuned on real learners.';

  @override
  String get insightsEmptyTitle => 'Nothing to show yet';

  @override
  String get insightsEmptyBody =>
      'Answer some practice questions and your progress will appear here.';

  @override
  String get insightsAccuracy => 'Accuracy';

  @override
  String insightsAnswered(String correct, String answered) {
    return '$correct of $answered answers right';
  }

  @override
  String get insightsTime => 'Study time';

  @override
  String minutes(String count) {
    return '$count min';
  }

  @override
  String get insightsTimeBasis =>
      'Practice and flashcards; reading time isn\'t measured';

  @override
  String get insightsChapters => 'Chapters completed';

  @override
  String get insightsChaptersBasis => 'Marked complete in the reader';

  @override
  String get insightsTrend => 'Last 8 weeks';

  @override
  String get insightsMastery => 'Mastery by topic';

  @override
  String get insightsMasteryBasis =>
      'Each bar is the estimated chance that you know the topic.';

  @override
  String get insightsNotEnough => 'Not enough answers yet';

  @override
  String insightsNotEnoughItem(String concept, String answers) {
    return '$concept: $answers answered, at least 3 needed';
  }

  @override
  String get insightsByKind => 'By question type (right / answered)';

  @override
  String get insightsHistory => 'Recent attempts';

  @override
  String get insightsExam => 'Timed test';

  @override
  String get insightsPractice => 'Practice';

  @override
  String get kindMcq => 'Multiple choice';

  @override
  String get kindTrueFalse => 'True or false';

  @override
  String get kindNumeric => 'Number answers';

  @override
  String get kindFill => 'Fill in the blank';

  @override
  String get kindShort => 'Short answer';

  @override
  String get masterySecure => 'Secure';

  @override
  String get masteryDeveloping => 'Developing';

  @override
  String get masteryNeedsPractice => 'Needs practice';

  @override
  String masteryRow(
    String concept,
    String label,
    String estimate,
    String correct,
    String answers,
  ) {
    return '$concept: $label, estimate $estimate, $correct of $answers right';
  }

  @override
  String weekSummary(String week, String correct, String answered) {
    return 'Week of $week: $correct of $answered right';
  }

  @override
  String get planBasis =>
      'A day-by-day plan from the time you have and what your answers show. It changes when you skip or move something.';

  @override
  String get planExamDate => 'Exam date';

  @override
  String get planPickDate => 'Choose a date';

  @override
  String planDailyMinutes(String minutes) {
    return 'Study time each day: $minutes minutes';
  }

  @override
  String get planChapters => 'Chapters to cover';

  @override
  String get planCreate => 'Make my plan';

  @override
  String planSummary(String date, String days) {
    return 'Exam on $date, $days days left';
  }

  @override
  String planUnscheduled(String minutes) {
    return '$minutes minutes of work didn\'t fit before the exam. Add study time, or start with the top of the list.';
  }

  @override
  String get planRecalculate => 'Update plan';

  @override
  String get planToday => 'Today';

  @override
  String planLearn(String concept) {
    return 'Read: $concept';
  }

  @override
  String planPractice(String concept) {
    return 'Practise: $concept';
  }

  @override
  String planRevise(String concept) {
    return 'Revise: $concept';
  }

  @override
  String get planMock => 'Timed mock test';

  @override
  String get reasonNotRead => 'not read yet';

  @override
  String get reasonLowMastery => 'low estimate';

  @override
  String get reasonInsufficient => 'needs more answers';

  @override
  String get reasonSpaced => 'spaced review';

  @override
  String get reasonRescheduled => 'moved by you';

  @override
  String get reasonRehearsal => 'exam rehearsal';

  @override
  String get planActions => 'Change';

  @override
  String get planDone => 'Mark as done';

  @override
  String get planSkip => 'Skip';

  @override
  String get planTomorrow => 'Move to tomorrow';

  @override
  String get cardsBasis =>
      'Cards come back just before you\'re likely to forget them (FSRS-4.5 with standard settings).';

  @override
  String get cardsReview => 'Review due cards';

  @override
  String get cardsFromMistakes => 'Make cards from my mistakes';

  @override
  String get cardsNew => 'New card';

  @override
  String get cardsFront => 'Question';

  @override
  String get cardsBack => 'Answer';

  @override
  String get cardsSave => 'Save';

  @override
  String get cardsMyDeck => 'My cards';

  @override
  String get cardsNoneDue => 'No cards are due now.';

  @override
  String cardsSessionDone(String count) {
    return 'Done: $count cards reviewed.';
  }

  @override
  String cardsMade(String count) {
    return '$count new cards from your mistakes.';
  }

  @override
  String cardsProgress(String index, String total) {
    return 'Card $index of $total';
  }

  @override
  String get cardsWeak => 'From a topic that needs practice';

  @override
  String get cardsShow => 'Show answer';

  @override
  String get cardsAgain => 'Again';

  @override
  String get cardsHard => 'Hard';

  @override
  String get cardsGood => 'Good';

  @override
  String get cardsEasy => 'Easy';

  @override
  String get cardsStopSession => 'Stop for now';

  @override
  String get cardsEmptyTitle => 'No cards yet';

  @override
  String get cardsEmptyBody =>
      'Add your own, or turn practice mistakes into cards.';

  @override
  String get cardsMistakesDeck => 'My mistakes';

  @override
  String cardsDeckCounts(String cards, String due) {
    return '$cards cards · $due due';
  }

  @override
  String get notesNew => 'New note';

  @override
  String get notesEdit => 'Edit note';

  @override
  String get notesBody => 'Note';

  @override
  String get notesSearch => 'Search my notes';

  @override
  String get notesEmptyTitle => 'No notes yet';

  @override
  String get notesEmptyBody =>
      'Write notes for a chapter, or save a passage from a page.';

  @override
  String notesWhere(String chapter, String page) {
    return '$chapter · page $page';
  }

  @override
  String get notesDelete => 'Delete note';

  @override
  String get notesSaveFromPage => 'Save to my notes';

  @override
  String get notesSaved => 'Saved to your notes.';

  @override
  String get practiceAdaptive => 'For me';

  @override
  String get practiceWeak => 'Weak topics';

  @override
  String get practiceMistakes => 'My mistakes';

  @override
  String get practiceNothingToReview =>
      'Nothing to review here yet. Practise first.';

  @override
  String get notesPassage =>
      'Passage from this page (optional; copy its exact words)';

  @override
  String get officialTitle => 'Official textbooks on nctb.gov.bd';

  @override
  String get officialLink => 'Your class\'s official textbooks on nctb.gov.bd';

  @override
  String get officialBasis =>
      'Your class\'s official NCTB textbooks. Add a book to read it in Adhyay with search, notes and the AI Teacher; the app downloads it from NCTB.';

  @override
  String get officialOpen => 'Open on nctb.gov.bd';

  @override
  String get officialLinkOnly => 'On nctb.gov.bd';

  @override
  String get officialInTeacher => 'In your library';

  @override
  String get officialReady => 'Ready to add';

  @override
  String get officialAdd => 'Add';

  @override
  String get officialOpenInApp => 'Open';

  @override
  String get officialAddFailed =>
      'Couldn\'t download this book from NCTB. Try again.';

  @override
  String get importPdf => 'Import a PDF';

  @override
  String get importMatched =>
      'Added to your library: it matches an official book.';

  @override
  String get importFailed => 'Couldn\'t open this PDF. Try another file.';

  @override
  String get importDeviceOnly => 'On this device only';

  @override
  String get importPrevious => 'Previous page';

  @override
  String get importNext => 'Next page';

  @override
  String get officialEmptyTitle => 'Choose your class first';

  @override
  String get officialEmptyBody => 'The list follows your class and version.';

  @override
  String get connectTitle => 'Learn without internet';

  @override
  String get connectLink => 'Practise by SMS or USSD on any phone';

  @override
  String get connectIntro =>
      'Adhyay Connect: practise questions, see your score and ask the book by SMS or USSD on any Banglalink phone, through AppLink. It uses Adhyay\'s own demonstration books.';

  @override
  String get connectOfflineTitle => 'Connect needs the Adhyay server';

  @override
  String get connectOfflineBody =>
      'Sign in to the online version to set up SMS learning.';

  @override
  String get connectNotProvisioned =>
      'Not available yet: Adhyay\'s AppLink service is waiting for provisioning and approval. Nothing can be sent or received until then.';

  @override
  String get connectReceivingOnly =>
      'Messages can be received, but sending replies is switched off on this server.';

  @override
  String get connectNotYetConfirmed =>
      'Configured, but the network hasn\'t accepted a message from Adhyay yet.';

  @override
  String connectConfirmed(String date) {
    return 'Working: the network last accepted a message on $date.';
  }

  @override
  String get connectCodes => 'Service codes';

  @override
  String get connectShortCode => 'SMS short code';

  @override
  String get connectKeyword => 'SMS keyword';

  @override
  String get connectUssd => 'USSD code';

  @override
  String get connectNotAssigned => 'Not assigned yet';

  @override
  String connectUssdHow(String code) {
    return 'Dial $code and follow the menu: daily quiz, subject, score. Menus are in English (USSD supports plain text only).';
  }

  @override
  String get connectCommands => 'SMS commands';

  @override
  String get connectCommandsHelp =>
      'Send these to the short code. Replies come back by SMS.';

  @override
  String get connectCmdSubject => 'Choose Science or Mathematics';

  @override
  String get connectCmdQuiz => 'Get a practice question';

  @override
  String get connectCmdAnswer =>
      'Answer it; you get the right answer and the book page';

  @override
  String get connectCmdAsk => 'Ask the book a question, or a sum';

  @override
  String get connectCmdScore => 'Your score and what to practise next';

  @override
  String get connectCmdLang => 'Bangla or English';

  @override
  String get connectCmdDaily => 'One question a day';

  @override
  String get connectCmdStop => 'Stop all messages, or start again';

  @override
  String get connectLinkTitle => 'Link your phone';

  @override
  String get connectLinkWhy =>
      'Linking proves the phone is yours, so SMS practice joins your progress in the app. Until you link, nothing from your phone appears here.';

  @override
  String get connectGetCode => 'Get a link code';

  @override
  String get connectSend => 'Send this SMS from your phone:';

  @override
  String connectTo(String code) {
    return 'to $code';
  }

  @override
  String get connectNoShortCodeYet =>
      'The short code will appear here once AppLink assigns it.';

  @override
  String get connectCodeExpiry => 'The code works once, for 10 minutes.';

  @override
  String get connectLinkUnavailable =>
      'Linking opens when the service is available.';

  @override
  String connectLinkedPhone(String phone) {
    return 'Linked phone $phone';
  }

  @override
  String get connectDaily => 'Daily quiz';

  @override
  String get connectDailyNote =>
      'Saved now; daily sending starts after the service is approved.';

  @override
  String get connectOptedIn => 'Messages are on.';

  @override
  String get connectOptedOut =>
      'You stopped messages. Send START from the phone to turn them back on.';

  @override
  String get connectStop => 'Stop messages';

  @override
  String get connectUnlink => 'Unlink this phone';

  @override
  String get connectHistory => 'SMS and USSD history';

  @override
  String get connectHistoryEmpty => 'Nothing yet.';

  @override
  String get connectDelivered => 'delivered';

  @override
  String get connectAccepted => 'accepted by the network';

  @override
  String get connectNotSent => 'not sent (service not active)';

  @override
  String get connectReceived => 'received';

  @override
  String get connectFailed => 'failed';

  @override
  String get teacherCopy => 'Copy';

  @override
  String get teacherCopied => 'Answer copied';

  @override
  String get teacherPartialAnswer => 'Partial answer';

  @override
  String get teacherCancelledServer =>
      'Stopped. The server cancelled your question and saved nothing; Try again asks it again.';

  @override
  String get tutorModeHeading => 'Learning mode';

  @override
  String get tutorModeExplain => 'Explain';

  @override
  String get tutorModeExplainSimply => 'Explain simply';

  @override
  String get tutorModeDeepDive => 'Deep dive';

  @override
  String get tutorModeStepByStep => 'Step by step';

  @override
  String get tutorModeGuideMe => 'Guide me';

  @override
  String get tutorModeSummarize => 'Summarize';

  @override
  String get tutorModeTestMe => 'Test me';

  @override
  String get tutorModeCorrectUnderstanding => 'Check my understanding';

  @override
  String get tutorStudyDefinition => 'Definition';

  @override
  String get tutorStudyExample => 'Example';

  @override
  String get tutorStudyPoint => 'Key point';

  @override
  String get tutorStudyCause => 'Cause';

  @override
  String get tutorStudyEffect => 'Effect';

  @override
  String get tutorStudyStep => 'Step';

  @override
  String get tutorStudySummary => 'Summary';

  @override
  String get tutorStudyHint => 'Hint';

  @override
  String get tutorStudyQuestion => 'Question';

  @override
  String get tutorStudyCorrect => 'Correct';

  @override
  String get tutorStudyNotQuite => 'Not quite';

  @override
  String get tutorStudyDisagree => 'Your book says otherwise';

  @override
  String get tutorStudyAgree => 'Your book agrees';

  @override
  String get tutorStudyVerdict => 'What your book says';

  @override
  String get tutorStudyCorrection => 'Correction';

  @override
  String get tutorStudySupport => 'From your book';

  @override
  String get tutorStudyMathStep => 'Working';

  @override
  String get tutorStudyMathAnswer => 'Answer';

  @override
  String get tutorStudyRelated => 'Related';

  @override
  String get tutorStudyHidden =>
      'The book\'s answer stays hidden until you ask for it or reply.';

  @override
  String get tutorAnotherHint => 'Another hint';

  @override
  String get tutorShowAnswer => 'Show me the answer';

  @override
  String get tutorWriteAnswer => 'Write your answer below';

  @override
  String get tutorHintRequest => 'Another hint';

  @override
  String get tutorRevealRequest => 'Show me the answer';

  @override
  String get tutorRatingHelpful => 'Helpful';

  @override
  String get tutorRatingUnhelpful => 'Not helpful';

  @override
  String get tutorRatingIncorrectExplanation => 'Explanation is wrong';

  @override
  String get tutorRatingIncorrectCitation => 'Citation is wrong';

  @override
  String get tutorRatingTooDifficult => 'Too difficult';

  @override
  String get tutorRatingTooSimple => 'Too simple';

  @override
  String get tutorFeedback => 'Feedback';

  @override
  String get tutorFeedbackTitle => 'Answer feedback';

  @override
  String get tutorFeedbackNote =>
      'Feedback is kept for review only. It does not change the textbook or how answers are checked.';

  @override
  String get tutorFeedbackComment => 'Comment (optional)';

  @override
  String get tutorFeedbackRemove => 'Remove my feedback';

  @override
  String get tutorFeedbackFailed => 'Couldn\'t save your feedback. Try again.';

  @override
  String get tutorHistory => 'History';

  @override
  String get tutorNewConversation => 'New conversation';

  @override
  String get tutorHistoryTitle => 'Conversations';

  @override
  String get tutorHistoryFailed => 'Couldn\'t load your conversations';

  @override
  String get tutorHistoryFailedBody => 'Check your connection and try again.';

  @override
  String get tutorHistoryEmpty => 'No conversations yet';

  @override
  String get tutorHistoryEmptyBody =>
      'Questions you ask the AI Teacher will appear here.';

  @override
  String get tutorHistoryLoadMore => 'Load more';

  @override
  String get tutorHistoryUntitled => 'Untitled conversation';

  @override
  String tutorHistoryTurns(String count) {
    return 'Questions: $count';
  }

  @override
  String get tutorHistoryUnavailable => 'This book is no longer available';

  @override
  String get tutorHistoryOptions => 'Conversation options';

  @override
  String get tutorRename => 'Rename';

  @override
  String get tutorRenameTitle => 'Rename conversation';

  @override
  String get tutorRenameField => 'Title';

  @override
  String get tutorDelete => 'Delete';

  @override
  String get tutorDeleteTitle => 'Delete this conversation?';

  @override
  String get tutorDeleteBody =>
      'Its questions, answers and feedback are removed for good.';

  @override
  String get tutorActionFailed => 'Couldn\'t do that right now. Try again.';

  @override
  String get tutorRestoreFailed => 'Couldn\'t open this conversation';

  @override
  String get tutorRestoreUnavailable =>
      'This conversation\'s book is no longer available to you.';

  @override
  String get tutorRestoreReadOnly =>
      'This conversation is about another book or chapter. Open it to continue the conversation.';

  @override
  String get networkOfflineBanner =>
      'You\'re offline. Downloaded books still open; the AI Teacher and Practice need a connection.';

  @override
  String officialSavedList(String when) {
    return 'Saved list from $when. It may be out of date.';
  }

  @override
  String get officialAddOffline => 'Adding a book needs a connection.';

  @override
  String get teacherWholeBook => 'Whole book';

  @override
  String get teacherChangeBook => 'Change book';

  @override
  String get verifySourceVerified => 'Source verified';

  @override
  String get verifyCalculationVerified => 'Calculation verified';

  @override
  String get verifyCalculationFailed => 'Calculation check failed';

  @override
  String get verifyEvidenceInsufficient => 'Evidence insufficient';

  @override
  String get verifyUnavailable => 'Verification unavailable';

  @override
  String get mathConcept => 'Concept';

  @override
  String get mathGiven => 'Given';

  @override
  String get mathFormula => 'Formula';

  @override
  String get mathFinalAnswer => 'Final answer';

  @override
  String get mathCheckPassed => 'Check passed';

  @override
  String get mathCheckFailed => 'Check did not pass';

  @override
  String get clarifyTitle => 'Which one do you mean?';

  @override
  String get clarifyBody =>
      'This matches more than one place in the book. Pick the page you mean.';

  @override
  String get clarifyNoCandidates =>
      'I couldn\'t tell which page you mean. Open the page in the book and ask about it there.';

  @override
  String clarifyPage(String page) {
    return 'Page $page';
  }

  @override
  String get clarifyPickPage => 'Choose a page in the book';

  @override
  String get officialChooseAddFromNctb => 'Add from NCTB 2026';

  @override
  String get officialChooseAdding =>
      'Downloading from NCTB and checking the file…';

  @override
  String get chooseCombinedClasses => 'Classes 9 and 10 use the same books.';

  @override
  String get visualPlay => 'Play';

  @override
  String get visualPause => 'Pause';

  @override
  String get visualStepBack => 'Step back';

  @override
  String get visualStepForward => 'Step forward';

  @override
  String get visualReplay => 'Replay';

  @override
  String visualDecrease(String name) {
    return 'Decrease $name';
  }

  @override
  String visualIncrease(String name) {
    return 'Increase $name';
  }

  @override
  String visualStep(String current, String total) {
    return 'Step $current of $total';
  }

  @override
  String get visualNumberLine => 'Number line';

  @override
  String get visualFraction => 'Fractions';

  @override
  String get visualLinearEquation => 'Solving the equation';

  @override
  String get visualCoordinateGraph => 'Straight-line graph';

  @override
  String get visualPythagoras => 'Pythagoras\' theorem';

  @override
  String get visualMotion => 'Motion with constant acceleration';

  @override
  String get visualWave => 'Wave';

  @override
  String visualNumberLineState(String min, String max) {
    return 'Number line from $min to $max.';
  }

  @override
  String visualMarked(String marks) {
    return 'Marked: $marks.';
  }

  @override
  String visualIntervalState(String lo, String hi) {
    return 'Shaded interval from $lo to $hi.';
  }

  @override
  String visualFractionState(String fraction, String n, String d) {
    return '$fraction is $n parts, each one of $d equal parts of a whole.';
  }

  @override
  String visualLinearStart(String equation) {
    return 'Start: $equation';
  }

  @override
  String visualLinearSubtract(String value, String equation) {
    return 'Subtract $value from both sides: $equation';
  }

  @override
  String visualLinearAdd(String value, String equation) {
    return 'Add $value to both sides: $equation';
  }

  @override
  String visualLinearSimplify(String equation) {
    return 'Simplify: $equation';
  }

  @override
  String visualLinearDivide(String value, String equation) {
    return 'Divide both sides by $value: $equation';
  }

  @override
  String visualLinearSolution(String equation) {
    return 'Solution: $equation';
  }

  @override
  String visualGraphState(String equation, String x, String y) {
    return 'Line $equation. At x = $x, y = $y.';
  }

  @override
  String visualPythagorasState(
    String a,
    String b,
    String a2,
    String b2,
    String c2,
    String c,
  ) {
    return 'Right triangle with sides a = $a and b = $b. a² + b² = $a2 + $b2 = $c2, so the hypotenuse c = $c.';
  }

  @override
  String visualMotionState(String t, String s, String v) {
    return 'At t = $t s: position s = $s m, velocity v = $v m/s.';
  }

  @override
  String visualWaveState(
    String amplitude,
    String frequency,
    String wavelength,
    String speed,
  ) {
    return 'Amplitude $amplitude m, frequency $frequency Hz, wavelength $wavelength m. Speed v = fλ = $speed m/s.';
  }

  @override
  String get visualXValue => 'Value of x';

  @override
  String get visualSideA => 'Side a';

  @override
  String get visualSideB => 'Side b';

  @override
  String get visualInitialVelocity => 'Initial velocity u';

  @override
  String get visualAcceleration => 'Acceleration a';

  @override
  String get visualAmplitude => 'Amplitude';

  @override
  String get visualFrequency => 'Frequency';

  @override
  String get visualWavelength => 'Wavelength';

  @override
  String visualNumerator(String fraction) {
    return 'Numerator of $fraction';
  }

  @override
  String get transcriptionProvisional =>
      'Read from the page image — please check';

  @override
  String get transcriptionConfirmed => 'Problem confirmed';

  @override
  String get transcriptionFailed =>
      'I couldn\'t read this problem from the page. Type it below and I\'ll solve it.';

  @override
  String get transcriptionField => 'Problem';

  @override
  String get transcriptionConfirm => 'Confirm';

  @override
  String get transcriptionEditSolve => 'Edit and solve';

  @override
  String get transcriptionSolve => 'Solve';

  @override
  String get transcriptionOpenPage => 'Open the page';

  @override
  String get practiseSimilar => 'Practise similar';
}
