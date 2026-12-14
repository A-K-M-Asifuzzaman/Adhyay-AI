import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_bn.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('bn'),
    Locale('en'),
  ];

  /// No description provided for @libraryCollection.
  ///
  /// In en, this message translates to:
  /// **'Aurora reading collection'**
  String get libraryCollection;

  /// No description provided for @libraryNoClasses.
  ///
  /// In en, this message translates to:
  /// **'No classes available'**
  String get libraryNoClasses;

  /// No description provided for @libraryReadingPosition.
  ///
  /// In en, this message translates to:
  /// **'Your saved reading position'**
  String get libraryReadingPosition;

  /// No description provided for @readerAppearance.
  ///
  /// In en, this message translates to:
  /// **'Reading appearance'**
  String get readerAppearance;

  /// No description provided for @readerContents.
  ///
  /// In en, this message translates to:
  /// **'Table of contents'**
  String get readerContents;

  /// No description provided for @readerFollowApp.
  ///
  /// In en, this message translates to:
  /// **'Follow app'**
  String get readerFollowApp;

  /// No description provided for @readerWarmPaper.
  ///
  /// In en, this message translates to:
  /// **'Warm paper'**
  String get readerWarmPaper;

  /// No description provided for @readerLargerText.
  ///
  /// In en, this message translates to:
  /// **'Larger reading text'**
  String get readerLargerText;

  /// No description provided for @readerOpenSpacing.
  ///
  /// In en, this message translates to:
  /// **'More space between lines'**
  String get readerOpenSpacing;

  /// No description provided for @offlineRevalidate.
  ///
  /// In en, this message translates to:
  /// **'Connect to the internet to verify downloads on this device.'**
  String get offlineRevalidate;

  /// No description provided for @offlineWithdrawalPending.
  ///
  /// In en, this message translates to:
  /// **'Access has been withdrawn. Removal of local files is pending.'**
  String get offlineWithdrawalPending;

  /// No description provided for @offlineAccessWithdrawn.
  ///
  /// In en, this message translates to:
  /// **'This copy is no longer available offline.'**
  String get offlineAccessWithdrawn;

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Adhyay'**
  String get appName;

  /// No description provided for @tabHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get tabHome;

  /// No description provided for @tabLearn.
  ///
  /// In en, this message translates to:
  /// **'Learn'**
  String get tabLearn;

  /// No description provided for @tabTeacher.
  ///
  /// In en, this message translates to:
  /// **'AI Teacher'**
  String get tabTeacher;

  /// No description provided for @tabPractice.
  ///
  /// In en, this message translates to:
  /// **'Practice'**
  String get tabPractice;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retry;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loading;

  /// No description provided for @startupLoading.
  ///
  /// In en, this message translates to:
  /// **'Starting Adhyay…'**
  String get startupLoading;

  /// No description provided for @startupSlow.
  ///
  /// In en, this message translates to:
  /// **'Adhyay is taking longer to start. Close and reopen the app if this continues.'**
  String get startupSlow;

  /// No description provided for @startupFailed.
  ///
  /// In en, this message translates to:
  /// **'Adhyay couldn’t start. Try again, or close and reopen the app.'**
  String get startupFailed;

  /// No description provided for @homeHeadline.
  ///
  /// In en, this message translates to:
  /// **'Learn from the page, not from guesses.'**
  String get homeHeadline;

  /// No description provided for @homeDashboardTitle.
  ///
  /// In en, this message translates to:
  /// **'Your study grove'**
  String get homeDashboardTitle;

  /// No description provided for @homeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Adhyay teaches from the book you open and shows the exact page behind every answer.'**
  String get homeSubtitle;

  /// No description provided for @homeHowTitle.
  ///
  /// In en, this message translates to:
  /// **'How a lesson works'**
  String get homeHowTitle;

  /// No description provided for @homeSubjectsTitle.
  ///
  /// In en, this message translates to:
  /// **'Explore subjects'**
  String get homeSubjectsTitle;

  /// No description provided for @homeBrowseCatalogue.
  ///
  /// In en, this message translates to:
  /// **'Browse the catalogue'**
  String get homeBrowseCatalogue;

  /// No description provided for @homeTeacherService.
  ///
  /// In en, this message translates to:
  /// **'Ask in Bangla or English. Prepared demo answers are labelled.'**
  String get homeTeacherService;

  /// No description provided for @homeOverviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Learning overview'**
  String get homeOverviewTitle;

  /// No description provided for @homeStepReadTitle.
  ///
  /// In en, this message translates to:
  /// **'Read the page'**
  String get homeStepReadTitle;

  /// No description provided for @homeStepReadBody.
  ///
  /// In en, this message translates to:
  /// **'Open your textbook chapter, page by page.'**
  String get homeStepReadBody;

  /// No description provided for @homeStepAskTitle.
  ///
  /// In en, this message translates to:
  /// **'Ask your AI teacher'**
  String get homeStepAskTitle;

  /// No description provided for @homeStepAskBody.
  ///
  /// In en, this message translates to:
  /// **'Ask in Bangla or English about what you are reading.'**
  String get homeStepAskBody;

  /// No description provided for @homeStepCheckTitle.
  ///
  /// In en, this message translates to:
  /// **'Check the source'**
  String get homeStepCheckTitle;

  /// No description provided for @homeStepCheckBody.
  ///
  /// In en, this message translates to:
  /// **'Every answer links to the page it came from, or says clearly that the book does not cover it.'**
  String get homeStepCheckBody;

  /// No description provided for @homeStepPracticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Practise and track'**
  String get homeStepPracticeTitle;

  /// No description provided for @homeStepPracticeBody.
  ///
  /// In en, this message translates to:
  /// **'Answer chapter questions and see progress built from your real answers.'**
  String get homeStepPracticeBody;

  /// No description provided for @learnTitle.
  ///
  /// In en, this message translates to:
  /// **'Your library'**
  String get learnTitle;

  /// No description provided for @teacherTitle.
  ///
  /// In en, this message translates to:
  /// **'AI Teacher'**
  String get teacherTitle;

  /// No description provided for @teacherWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Aurora Intelligence'**
  String get teacherWorkspace;

  /// No description provided for @teacherWorkspaceDemo.
  ///
  /// In en, this message translates to:
  /// **'Demo: prepared answers, no live AI.'**
  String get teacherWorkspaceDemo;

  /// No description provided for @teacherContext.
  ///
  /// In en, this message translates to:
  /// **'Learning context'**
  String get teacherContext;

  /// No description provided for @teacherChangeContext.
  ///
  /// In en, this message translates to:
  /// **'Change chapter'**
  String get teacherChangeContext;

  /// No description provided for @teacherCheckingAccess.
  ///
  /// In en, this message translates to:
  /// **'Checking access to this answer…'**
  String get teacherCheckingAccess;

  /// No description provided for @teacherInspectEvidence.
  ///
  /// In en, this message translates to:
  /// **'Read the excerpt'**
  String get teacherInspectEvidence;

  /// No description provided for @teacherFollowUp.
  ///
  /// In en, this message translates to:
  /// **'Ask a follow-up'**
  String get teacherFollowUp;

  /// No description provided for @photoLocalOnly.
  ///
  /// In en, this message translates to:
  /// **'Private on this device'**
  String get photoLocalOnly;

  /// No description provided for @teacherEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'What are you curious about?'**
  String get teacherEmptyTitle;

  /// No description provided for @teacherEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Ask about your chapter and follow the answer back to the book. If the chapter doesn’t cover it, your teacher will say so.'**
  String get teacherEmptyBody;

  /// No description provided for @teacherComposerLabel.
  ///
  /// In en, this message translates to:
  /// **'Your question'**
  String get teacherComposerLabel;

  /// No description provided for @practiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Practice'**
  String get practiceTitle;

  /// No description provided for @practiceArenaTitle.
  ///
  /// In en, this message translates to:
  /// **'Aurora Learning Arena'**
  String get practiceArenaTitle;

  /// No description provided for @practiceArenaIntro.
  ///
  /// In en, this message translates to:
  /// **'Choose a chapter to practise, then use your results to decide what to revisit.'**
  String get practiceArenaIntro;

  /// No description provided for @practiceWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Chapter practice'**
  String get practiceWorkspace;

  /// No description provided for @practiceQuestionMap.
  ///
  /// In en, this message translates to:
  /// **'Question map'**
  String get practiceQuestionMap;

  /// No description provided for @practiceReviewUnanswered.
  ///
  /// In en, this message translates to:
  /// **'Unanswered questions'**
  String get practiceReviewUnanswered;

  /// No description provided for @practiceSubmitting.
  ///
  /// In en, this message translates to:
  /// **'Submitting answers…'**
  String get practiceSubmitting;

  /// No description provided for @practiceHistoryGeneric.
  ///
  /// In en, this message translates to:
  /// **'Practice attempt'**
  String get practiceHistoryGeneric;

  /// No description provided for @practiceHistoryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Assessment details are unavailable.'**
  String get practiceHistoryUnavailable;

  /// No description provided for @practiceScoreUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No score available'**
  String get practiceScoreUnavailable;

  /// No description provided for @practiceReviewAction.
  ///
  /// In en, this message translates to:
  /// **'Review result'**
  String get practiceReviewAction;

  /// No description provided for @practiceOutcomeSummary.
  ///
  /// In en, this message translates to:
  /// **'Question outcomes'**
  String get practiceOutcomeSummary;

  /// No description provided for @practiceQuestionCount.
  ///
  /// In en, this message translates to:
  /// **'{count} questions'**
  String practiceQuestionCount(String count);

  /// No description provided for @practiceEvidenceTitle.
  ///
  /// In en, this message translates to:
  /// **'Source evidence'**
  String get practiceEvidenceTitle;

  /// No description provided for @practiceEvidenceRead.
  ///
  /// In en, this message translates to:
  /// **'Read the excerpt'**
  String get practiceEvidenceRead;

  /// No description provided for @progressWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Academic Intelligence'**
  String get progressWorkspace;

  /// No description provided for @progressOverview.
  ///
  /// In en, this message translates to:
  /// **'Recorded learning activity'**
  String get progressOverview;

  /// No description provided for @progressCompletedCount.
  ///
  /// In en, this message translates to:
  /// **'Chapters marked as read'**
  String get progressCompletedCount;

  /// No description provided for @progressAttemptCount.
  ///
  /// In en, this message translates to:
  /// **'Recent submitted attempts'**
  String get progressAttemptCount;

  /// No description provided for @progressEvidenceTitle.
  ///
  /// In en, this message translates to:
  /// **'Topic evidence'**
  String get progressEvidenceTitle;

  /// No description provided for @progressNoEvidence.
  ///
  /// In en, this message translates to:
  /// **'No assessment evidence recorded yet.'**
  String get progressNoEvidence;

  /// No description provided for @progressNoRevision.
  ///
  /// In en, this message translates to:
  /// **'No revision topics were suggested for the recorded attempts.'**
  String get progressNoRevision;

  /// No description provided for @progressLimitedEvidence.
  ///
  /// In en, this message translates to:
  /// **'Evidence from a single submitted attempt'**
  String get progressLimitedEvidence;

  /// No description provided for @practiceEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No practice sets yet'**
  String get practiceEmptyTitle;

  /// No description provided for @practiceEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Chapter quizzes are checked on the server, so the score you see is the one that counts.'**
  String get practiceEmptyBody;

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// No description provided for @profileSignedOutTitle.
  ///
  /// In en, this message translates to:
  /// **'Not signed in'**
  String get profileSignedOutTitle;

  /// No description provided for @profileSignedOutBody.
  ///
  /// In en, this message translates to:
  /// **'Accounts arrive in the next update. The settings below are saved on this device.'**
  String get profileSignedOutBody;

  /// No description provided for @appearanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearanceTitle;

  /// No description provided for @appearanceLightweight.
  ///
  /// In en, this message translates to:
  /// **'Lightweight appearance'**
  String get appearanceLightweight;

  /// No description provided for @appearanceLightweightDetails.
  ///
  /// In en, this message translates to:
  /// **'Use less transparency and motion.'**
  String get appearanceLightweightDetails;

  /// No description provided for @appearanceReduceMotion.
  ///
  /// In en, this message translates to:
  /// **'Reduce motion'**
  String get appearanceReduceMotion;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @languageTitle.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageTitle;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get languageSystem;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageBangla.
  ///
  /// In en, this message translates to:
  /// **'বাংলা'**
  String get languageBangla;

  /// No description provided for @aboutTitle.
  ///
  /// In en, this message translates to:
  /// **'About this build'**
  String get aboutTitle;

  /// No description provided for @serviceTitle.
  ///
  /// In en, this message translates to:
  /// **'Adhyay service'**
  String get serviceTitle;

  /// No description provided for @serviceChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking connection…'**
  String get serviceChecking;

  /// No description provided for @serviceOk.
  ///
  /// In en, this message translates to:
  /// **'Connected · API {version}'**
  String serviceOk(String version);

  /// No description provided for @licensesTitle.
  ///
  /// In en, this message translates to:
  /// **'Open-source licences'**
  String get licensesTitle;

  /// No description provided for @showPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get showPassword;

  /// No description provided for @hidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hidePassword;

  /// No description provided for @errorTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load'**
  String get errorTitle;

  /// No description provided for @errorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Can’t reach Adhyay. Check your internet connection.'**
  String get errorNetwork;

  /// No description provided for @errorTimeout.
  ///
  /// In en, this message translates to:
  /// **'The server took too long to respond.'**
  String get errorTimeout;

  /// No description provided for @errorUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This service is temporarily unavailable.'**
  String get errorUnavailable;

  /// No description provided for @errorSignIn.
  ///
  /// In en, this message translates to:
  /// **'Please sign in to continue.'**
  String get errorSignIn;

  /// No description provided for @errorNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'This build has no server configured.'**
  String get errorNotConfigured;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong.'**
  String get errorGeneric;

  /// No description provided for @profileOpen.
  ///
  /// In en, this message translates to:
  /// **'Profile and settings'**
  String get profileOpen;

  /// No description provided for @demoBadge.
  ///
  /// In en, this message translates to:
  /// **'Demonstration'**
  String get demoBadge;

  /// No description provided for @demoBookNotice.
  ///
  /// In en, this message translates to:
  /// **'Adhyay\'s own demonstration book.'**
  String get demoBookNotice;

  /// No description provided for @bookMeta.
  ///
  /// In en, this message translates to:
  /// **'Class {grade}, {year} edition'**
  String bookMeta(String grade, String year);

  /// No description provided for @pageLabel.
  ///
  /// In en, this message translates to:
  /// **'Page {page}'**
  String pageLabel(String page);

  /// No description provided for @pdfPageLabel.
  ///
  /// In en, this message translates to:
  /// **'PDF page {page}'**
  String pdfPageLabel(String page);

  /// No description provided for @chapterLabel.
  ///
  /// In en, this message translates to:
  /// **'Chapter {number}'**
  String chapterLabel(String number);

  /// No description provided for @homeMapLabel.
  ///
  /// In en, this message translates to:
  /// **'Map of this book\'s chapters. You are at {section}.'**
  String homeMapLabel(String section);

  /// No description provided for @homeMapLabelStart.
  ///
  /// In en, this message translates to:
  /// **'Map of this book\'s chapters.'**
  String get homeMapLabelStart;

  /// No description provided for @homeContinueTitle.
  ///
  /// In en, this message translates to:
  /// **'Continue reading'**
  String get homeContinueTitle;

  /// No description provided for @homeStartTitle.
  ///
  /// In en, this message translates to:
  /// **'Start reading'**
  String get homeStartTitle;

  /// No description provided for @homeContinueAction.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get homeContinueAction;

  /// No description provided for @homeStartAction.
  ///
  /// In en, this message translates to:
  /// **'Open chapter'**
  String get homeStartAction;

  /// No description provided for @homeAskAction.
  ///
  /// In en, this message translates to:
  /// **'Ask the teacher'**
  String get homeAskAction;

  /// No description provided for @homeChaptersTitle.
  ///
  /// In en, this message translates to:
  /// **'In this book'**
  String get homeChaptersTitle;

  /// No description provided for @learnPdfOnly.
  ///
  /// In en, this message translates to:
  /// **'Original page only'**
  String get learnPdfOnly;

  /// No description provided for @learnMoreBooks.
  ///
  /// In en, this message translates to:
  /// **'Other subjects appear here once their books are verified.'**
  String get learnMoreBooks;

  /// No description provided for @readerAsk.
  ///
  /// In en, this message translates to:
  /// **'Ask about this section'**
  String get readerAsk;

  /// No description provided for @readerOriginalPage.
  ///
  /// In en, this message translates to:
  /// **'Original page {page}'**
  String readerOriginalPage(String page);

  /// No description provided for @readerOpenOriginal.
  ///
  /// In en, this message translates to:
  /// **'Open original page'**
  String get readerOpenOriginal;

  /// No description provided for @readerNext.
  ///
  /// In en, this message translates to:
  /// **'Next section'**
  String get readerNext;

  /// No description provided for @readerGlossaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Words in this section'**
  String get readerGlossaryTitle;

  /// No description provided for @readerFallbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Shown on the original page'**
  String get readerFallbackTitle;

  /// No description provided for @readerFallbackText.
  ///
  /// In en, this message translates to:
  /// **'Text version'**
  String get readerFallbackText;

  /// No description provided for @readerPdfOnlyTitle.
  ///
  /// In en, this message translates to:
  /// **'Read this section on the original page'**
  String get readerPdfOnlyTitle;

  /// No description provided for @readerPdfOnlyBody.
  ///
  /// In en, this message translates to:
  /// **'It hasn\'t been converted to text yet.'**
  String get readerPdfOnlyBody;

  /// No description provided for @readerMissingTitle.
  ///
  /// In en, this message translates to:
  /// **'This section isn\'t available'**
  String get readerMissingTitle;

  /// No description provided for @readerMissingBody.
  ///
  /// In en, this message translates to:
  /// **'It may have moved in a newer edition. Go back to the library to choose a section.'**
  String get readerMissingBody;

  /// No description provided for @readerBackToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Back to library'**
  String get readerBackToLibrary;

  /// No description provided for @readerOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening the section'**
  String get readerOpening;

  /// No description provided for @sourceTitle.
  ///
  /// In en, this message translates to:
  /// **'Original page'**
  String get sourceTitle;

  /// No description provided for @sourceQuoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Cited passage'**
  String get sourceQuoteTitle;

  /// No description provided for @sourcePageTextTitle.
  ///
  /// In en, this message translates to:
  /// **'Text on this page'**
  String get sourcePageTextTitle;

  /// No description provided for @sourceMatched.
  ///
  /// In en, this message translates to:
  /// **'The quote matches this page\'s text exactly.'**
  String get sourceMatched;

  /// No description provided for @sourceMatchedNote.
  ///
  /// In en, this message translates to:
  /// **'This checks the wording, not whether the answer is right.'**
  String get sourceMatchedNote;

  /// No description provided for @sourceUnverified.
  ///
  /// In en, this message translates to:
  /// **'This quote has not been verified against the page.'**
  String get sourceUnverified;

  /// No description provided for @sourceMismatch.
  ///
  /// In en, this message translates to:
  /// **'This quote does not match the page text, so nothing is highlighted.'**
  String get sourceMismatch;

  /// No description provided for @sourceImageLabel.
  ///
  /// In en, this message translates to:
  /// **'Image of original page {page}. The page text is below.'**
  String sourceImageLabel(String page);

  /// No description provided for @sourceRendering.
  ///
  /// In en, this message translates to:
  /// **'Preparing the original page'**
  String get sourceRendering;

  /// No description provided for @sourceImageFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t show the page image. Its text is below.'**
  String get sourceImageFailed;

  /// No description provided for @sourceNoPdfPage.
  ///
  /// In en, this message translates to:
  /// **'This source has no original page to open.'**
  String get sourceNoPdfPage;

  /// No description provided for @teacherDemoNotice.
  ///
  /// In en, this message translates to:
  /// **'Demonstration mode: answers are prepared samples from the demonstration book, not live AI. Only a few questions have answers.'**
  String get teacherDemoNotice;

  /// No description provided for @teacherScope.
  ///
  /// In en, this message translates to:
  /// **'Searching {scope}'**
  String teacherScope(String scope);

  /// No description provided for @teacherSuggestions.
  ///
  /// In en, this message translates to:
  /// **'Try asking'**
  String get teacherSuggestions;

  /// No description provided for @teacherComposerHint.
  ///
  /// In en, this message translates to:
  /// **'Ask about your book'**
  String get teacherComposerHint;

  /// No description provided for @teacherSend.
  ///
  /// In en, this message translates to:
  /// **'Send question'**
  String get teacherSend;

  /// No description provided for @teacherStageStarting.
  ///
  /// In en, this message translates to:
  /// **'Sending your question'**
  String get teacherStageStarting;

  /// No description provided for @teacherStageRetrieving.
  ///
  /// In en, this message translates to:
  /// **'Searching the book'**
  String get teacherStageRetrieving;

  /// No description provided for @teacherStageVerifying.
  ///
  /// In en, this message translates to:
  /// **'Checking the quotes against the pages'**
  String get teacherStageVerifying;

  /// No description provided for @teacherStageAnswering.
  ///
  /// In en, this message translates to:
  /// **'Writing the answer'**
  String get teacherStageAnswering;

  /// No description provided for @teacherAnswerFrom.
  ///
  /// In en, this message translates to:
  /// **'From {count} pages of the book'**
  String teacherAnswerFrom(String count);

  /// No description provided for @teacherAnswerFromOne.
  ///
  /// In en, this message translates to:
  /// **'From one page of the book'**
  String get teacherAnswerFromOne;

  /// No description provided for @teacherDemoAnswer.
  ///
  /// In en, this message translates to:
  /// **'Prepared demonstration answer, not generated live'**
  String get teacherDemoAnswer;

  /// No description provided for @teacherSourcesTitle.
  ///
  /// In en, this message translates to:
  /// **'Sources'**
  String get teacherSourcesTitle;

  /// No description provided for @teacherSourceMark.
  ///
  /// In en, this message translates to:
  /// **'source {n}'**
  String teacherSourceMark(String n);

  /// No description provided for @teacherOpenPage.
  ///
  /// In en, this message translates to:
  /// **'Open page {page}'**
  String teacherOpenPage(String page);

  /// No description provided for @teacherOpenPageSemantics.
  ///
  /// In en, this message translates to:
  /// **'Source {n}: open page {page} of the original book'**
  String teacherOpenPageSemantics(String n, String page);

  /// No description provided for @teacherEvidenceId.
  ///
  /// In en, this message translates to:
  /// **'Evidence ID {id}'**
  String teacherEvidenceId(String id);

  /// No description provided for @teacherStatusMatched.
  ///
  /// In en, this message translates to:
  /// **'Quote matches the page text'**
  String get teacherStatusMatched;

  /// No description provided for @teacherStatusUnverified.
  ///
  /// In en, this message translates to:
  /// **'Not verified against the page'**
  String get teacherStatusUnverified;

  /// No description provided for @teacherAbstainTitle.
  ///
  /// In en, this message translates to:
  /// **'Your book doesn\'t answer this'**
  String get teacherAbstainTitle;

  /// No description provided for @teacherAbstainBody.
  ///
  /// In en, this message translates to:
  /// **'I searched {scope} and won\'t guess beyond the book.'**
  String teacherAbstainBody(String scope);

  /// No description provided for @teacherEditQuestion.
  ///
  /// In en, this message translates to:
  /// **'Edit question'**
  String get teacherEditQuestion;

  /// No description provided for @teacherOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You seem to be offline'**
  String get teacherOfflineTitle;

  /// No description provided for @teacherOfflineBody.
  ///
  /// In en, this message translates to:
  /// **'Reading still works. The teacher needs a connection, and your question is kept.'**
  String get teacherOfflineBody;

  /// No description provided for @teacherFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get an answer'**
  String get teacherFailedTitle;

  /// No description provided for @teacherBackToReading.
  ///
  /// In en, this message translates to:
  /// **'Back to reading'**
  String get teacherBackToReading;

  /// No description provided for @signInTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInTitle;

  /// No description provided for @signInBody.
  ///
  /// In en, this message translates to:
  /// **'Sign in to open your class\'s book and ask the AI teacher about it.'**
  String get signInBody;

  /// No description provided for @signInEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get signInEmail;

  /// No description provided for @signInPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get signInPassword;

  /// No description provided for @signInAction.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInAction;

  /// No description provided for @signInCreate.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get signInCreate;

  /// No description provided for @signInRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your email and password.'**
  String get signInRequired;

  /// No description provided for @signInEmulatorNotice.
  ///
  /// In en, this message translates to:
  /// **'Development sign-in through the local Firebase Auth Emulator. Accounts here are throwaway test accounts: do not use a real password or a student\'s details.'**
  String get signInEmulatorNotice;

  /// No description provided for @signInUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Sign-in isn\'t set up in this build.'**
  String get signInUnavailable;

  /// No description provided for @signInErrorCredentials.
  ///
  /// In en, this message translates to:
  /// **'That email and password don\'t match an account.'**
  String get signInErrorCredentials;

  /// No description provided for @signInErrorEmailInUse.
  ///
  /// In en, this message translates to:
  /// **'An account with this email already exists. Sign in instead.'**
  String get signInErrorEmailInUse;

  /// No description provided for @signInErrorWeakPassword.
  ///
  /// In en, this message translates to:
  /// **'Use a password of at least 6 characters.'**
  String get signInErrorWeakPassword;

  /// No description provided for @signInErrorInvalidEmail.
  ///
  /// In en, this message translates to:
  /// **'That doesn\'t look like an email address.'**
  String get signInErrorInvalidEmail;

  /// No description provided for @signInErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the sign-in service. Check your connection.'**
  String get signInErrorNetwork;

  /// No description provided for @signInErrorTooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a moment and try again.'**
  String get signInErrorTooMany;

  /// No description provided for @profileSignedInTitle.
  ///
  /// In en, this message translates to:
  /// **'Signed in'**
  String get profileSignedInTitle;

  /// No description provided for @profileSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get profileSignOut;

  /// No description provided for @profileSignOutNote.
  ///
  /// In en, this message translates to:
  /// **'Signing out removes your questions, reading place and class choice from this device.'**
  String get profileSignOutNote;

  /// No description provided for @chooseTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a book'**
  String get chooseTitle;

  /// No description provided for @chooseBody.
  ///
  /// In en, this message translates to:
  /// **'Available classes will appear here.'**
  String get chooseBody;

  /// No description provided for @chooseClass.
  ///
  /// In en, this message translates to:
  /// **'Class'**
  String get chooseClass;

  /// No description provided for @chooseClassValue.
  ///
  /// In en, this message translates to:
  /// **'Class {grade}'**
  String chooseClassValue(String grade);

  /// No description provided for @chooseMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get chooseMedium;

  /// No description provided for @mediumBangla.
  ///
  /// In en, this message translates to:
  /// **'Bangla'**
  String get mediumBangla;

  /// No description provided for @mediumEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get mediumEnglish;

  /// No description provided for @chooseSubject.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get chooseSubject;

  /// No description provided for @chooseNoSubjects.
  ///
  /// In en, this message translates to:
  /// **'No subjects are available for this class and medium in this edition.'**
  String get chooseNoSubjects;

  /// No description provided for @chooseAction.
  ///
  /// In en, this message translates to:
  /// **'Choose class and subject'**
  String get chooseAction;

  /// No description provided for @chooseChange.
  ///
  /// In en, this message translates to:
  /// **'Change class or subject'**
  String get chooseChange;

  /// No description provided for @choosePromptTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose your class'**
  String get choosePromptTitle;

  /// No description provided for @choosePromptBody.
  ///
  /// In en, this message translates to:
  /// **'Pick your class, medium and subject to open its book.'**
  String get choosePromptBody;

  /// No description provided for @bookUnavailableTitle.
  ///
  /// In en, this message translates to:
  /// **'This book isn\'t available'**
  String get bookUnavailableTitle;

  /// No description provided for @bookUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'No book matches this class, medium, subject and edition. Nothing else has been put in its place.'**
  String get bookUnavailableBody;

  /// No description provided for @readerRevision.
  ///
  /// In en, this message translates to:
  /// **'Edition {edition}, revision {revision}'**
  String readerRevision(String edition, String revision);

  /// No description provided for @errorForbidden.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have access to this.'**
  String get errorForbidden;

  /// No description provided for @errorIntegrity.
  ///
  /// In en, this message translates to:
  /// **'The original file didn\'t match its published checksum, so it isn\'t shown.'**
  String get errorIntegrity;

  /// No description provided for @teacherStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get teacherStop;

  /// No description provided for @teacherPartial.
  ///
  /// In en, this message translates to:
  /// **'Draft answer, still being checked'**
  String get teacherPartial;

  /// No description provided for @teacherCancelledTitle.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get teacherCancelledTitle;

  /// No description provided for @teacherCancelledBody.
  ///
  /// In en, this message translates to:
  /// **'Your question is kept. If the server already received it, Try again loads that same answer instead of asking twice.'**
  String get teacherCancelledBody;

  /// No description provided for @sourceGoneTitle.
  ///
  /// In en, this message translates to:
  /// **'This source is no longer available'**
  String get sourceGoneTitle;

  /// No description provided for @sourceGoneBody.
  ///
  /// In en, this message translates to:
  /// **'It may belong to an older revision of the book or have been withdrawn. It does not confirm the answer.'**
  String get sourceGoneBody;

  /// No description provided for @teacherCancelledNotSent.
  ///
  /// In en, this message translates to:
  /// **'Stopped before your question was sent. Nothing was saved; Try again sends it.'**
  String get teacherCancelledNotSent;

  /// No description provided for @teacherCancelledSaved.
  ///
  /// In en, this message translates to:
  /// **'Stopped showing the answer. The server had already saved it; Try again shows it without asking again.'**
  String get teacherCancelledSaved;

  /// No description provided for @teacherDemoShort.
  ///
  /// In en, this message translates to:
  /// **'Demonstration: prepared answers, not live AI.'**
  String get teacherDemoShort;

  /// No description provided for @demoBookShort.
  ///
  /// In en, this message translates to:
  /// **'Demonstration book'**
  String get demoBookShort;

  /// No description provided for @noticeShowDetails.
  ///
  /// In en, this message translates to:
  /// **'Show details'**
  String get noticeShowDetails;

  /// No description provided for @noticeHideDetails.
  ///
  /// In en, this message translates to:
  /// **'Hide details'**
  String get noticeHideDetails;

  /// No description provided for @zoomOpen.
  ///
  /// In en, this message translates to:
  /// **'Zoom page'**
  String get zoomOpen;

  /// No description provided for @zoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get zoomIn;

  /// No description provided for @zoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get zoomOut;

  /// No description provided for @zoomReset.
  ///
  /// In en, this message translates to:
  /// **'Fit page'**
  String get zoomReset;

  /// No description provided for @zoomLevel.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String zoomLevel(String percent);

  /// No description provided for @zoomLevelSemantics.
  ///
  /// In en, this message translates to:
  /// **'Zoom {percent} percent'**
  String zoomLevelSemantics(String percent);

  /// No description provided for @zoomHint.
  ///
  /// In en, this message translates to:
  /// **'Pinch to zoom, drag to move around the page.'**
  String get zoomHint;

  /// No description provided for @signInForgot.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get signInForgot;

  /// No description provided for @resetTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset your password'**
  String get resetTitle;

  /// No description provided for @resetBody.
  ///
  /// In en, this message translates to:
  /// **'Enter your account\'s email. If an account exists, a link to choose a new password is sent to it.'**
  String get resetBody;

  /// No description provided for @resetSend.
  ///
  /// In en, this message translates to:
  /// **'Send reset link'**
  String get resetSend;

  /// No description provided for @resetSent.
  ///
  /// In en, this message translates to:
  /// **'If an account exists for {email}, a reset link is on its way. Open it, choose a new password, then sign in here.'**
  String resetSent(String email);

  /// No description provided for @resetEmulatorNote.
  ///
  /// In en, this message translates to:
  /// **'Development: the local Auth Emulator records the link instead of sending an email.'**
  String get resetEmulatorNote;

  /// No description provided for @resetBack.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get resetBack;

  /// No description provided for @offlineTitle.
  ///
  /// In en, this message translates to:
  /// **'Offline reading'**
  String get offlineTitle;

  /// No description provided for @offlineExplain.
  ///
  /// In en, this message translates to:
  /// **'Download this book to read it without a connection. The AI Teacher and Practice still need one.'**
  String get offlineExplain;

  /// No description provided for @offlineDownload.
  ///
  /// In en, this message translates to:
  /// **'Download for offline reading'**
  String get offlineDownload;

  /// No description provided for @offlinePreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing download…'**
  String get offlinePreparing;

  /// No description provided for @offlineDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading… {done} of {total}'**
  String offlineDownloading(String done, String total);

  /// No description provided for @offlineDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Downloaded on {date}. You can read it without a connection.'**
  String offlineDownloaded(String date);

  /// No description provided for @offlineRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove download'**
  String get offlineRemove;

  /// No description provided for @offlineDamaged.
  ///
  /// In en, this message translates to:
  /// **'The downloaded copy failed its integrity check, so it isn\'t used. Download it again.'**
  String get offlineDamaged;

  /// No description provided for @offlineDownloadAgain.
  ///
  /// In en, this message translates to:
  /// **'Download again'**
  String get offlineDownloadAgain;

  /// No description provided for @offlineRightsRestricted.
  ///
  /// In en, this message translates to:
  /// **'This book can\'t be kept on your device. Read it online.'**
  String get offlineRightsRestricted;

  /// No description provided for @offlineUpdate.
  ///
  /// In en, this message translates to:
  /// **'A newer revision of this book is available. Your downloaded copy is the older revision.'**
  String get offlineUpdate;

  /// No description provided for @offlineUpdateAction.
  ///
  /// In en, this message translates to:
  /// **'Download update'**
  String get offlineUpdateAction;

  /// No description provided for @offlineRemoveOld.
  ///
  /// In en, this message translates to:
  /// **'Remove old copy'**
  String get offlineRemoveOld;

  /// No description provided for @offlineReading.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Showing the copy you downloaded on {date}. The AI Teacher and Practice need a connection.'**
  String offlineReading(String date);

  /// No description provided for @errorNoSpace.
  ///
  /// In en, this message translates to:
  /// **'There isn\'t enough storage on this device. Free up some space and try again.'**
  String get errorNoSpace;

  /// No description provided for @practiceDemoNotice.
  ///
  /// In en, this message translates to:
  /// **'Questions written for Adhyay\'s demonstration book. Your answers are checked on the server.'**
  String get practiceDemoNotice;

  /// No description provided for @practiceAiNotice.
  ///
  /// In en, this message translates to:
  /// **'AI-generated practice questions, written from this textbook\'s pages and checked against them by software. Not official NCTB questions and not reviewed by a teacher.'**
  String get practiceAiNotice;

  /// No description provided for @practiceGeneratedNotice.
  ///
  /// In en, this message translates to:
  /// **'Generated from your textbook — not official NCTB or teacher-reviewed'**
  String get practiceGeneratedNotice;

  /// No description provided for @practiceGenerate.
  ///
  /// In en, this message translates to:
  /// **'Generate practice for this chapter'**
  String get practiceGenerate;

  /// No description provided for @practiceFormatLabel.
  ///
  /// In en, this message translates to:
  /// **'Question format'**
  String get practiceFormatLabel;

  /// No description provided for @practiceFormatMcq.
  ///
  /// In en, this message translates to:
  /// **'Multiple choice'**
  String get practiceFormatMcq;

  /// No description provided for @practiceFormatFill.
  ///
  /// In en, this message translates to:
  /// **'Fill in the blank'**
  String get practiceFormatFill;

  /// No description provided for @practiceFormatMixed.
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get practiceFormatMixed;

  /// No description provided for @practiceSimilar.
  ///
  /// In en, this message translates to:
  /// **'Practise similar questions'**
  String get practiceSimilar;

  /// No description provided for @practiceChaptersTitle.
  ///
  /// In en, this message translates to:
  /// **'Practise a chapter'**
  String get practiceChaptersTitle;

  /// No description provided for @practiceStart.
  ///
  /// In en, this message translates to:
  /// **'Start practice'**
  String get practiceStart;

  /// No description provided for @practiceNoQuestions.
  ///
  /// In en, this message translates to:
  /// **'No practice questions for this chapter yet.'**
  String get practiceNoQuestions;

  /// No description provided for @practiceHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Your practice'**
  String get practiceHistoryTitle;

  /// No description provided for @practiceHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'Practice you finish appears here with its score.'**
  String get practiceHistoryEmpty;

  /// No description provided for @practiceInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get practiceInProgress;

  /// No description provided for @practiceContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get practiceContinue;

  /// No description provided for @practiceScore.
  ///
  /// In en, this message translates to:
  /// **'{correct} of {total} correct'**
  String practiceScore(String correct, String total);

  /// No description provided for @practiceProgressLink.
  ///
  /// In en, this message translates to:
  /// **'Your progress'**
  String get practiceProgressLink;

  /// No description provided for @practiceProgressLinkBody.
  ///
  /// In en, this message translates to:
  /// **'The reading and practice recorded for you.'**
  String get practiceProgressLinkBody;

  /// No description provided for @practiceQuestionCounter.
  ///
  /// In en, this message translates to:
  /// **'Question {number} of {total}'**
  String practiceQuestionCounter(String number, String total);

  /// No description provided for @practiceQuestionLabel.
  ///
  /// In en, this message translates to:
  /// **'Question {number}'**
  String practiceQuestionLabel(String number);

  /// No description provided for @practicePrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get practicePrevious;

  /// No description provided for @practiceNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get practiceNext;

  /// No description provided for @practiceReview.
  ///
  /// In en, this message translates to:
  /// **'Review answers'**
  String get practiceReview;

  /// No description provided for @practiceReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Review your answers'**
  String get practiceReviewTitle;

  /// No description provided for @practiceAnsweredCount.
  ///
  /// In en, this message translates to:
  /// **'Answered {answered} of {total}'**
  String practiceAnsweredCount(String answered, String total);

  /// No description provided for @practiceAnswered.
  ///
  /// In en, this message translates to:
  /// **'Answered'**
  String get practiceAnswered;

  /// No description provided for @practiceUnanswered.
  ///
  /// In en, this message translates to:
  /// **'Not answered'**
  String get practiceUnanswered;

  /// No description provided for @practiceBackToQuestions.
  ///
  /// In en, this message translates to:
  /// **'Back to questions'**
  String get practiceBackToQuestions;

  /// No description provided for @practiceSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit answers'**
  String get practiceSubmit;

  /// No description provided for @practiceConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Submit your answers?'**
  String get practiceConfirmTitle;

  /// No description provided for @practiceConfirmUnanswered.
  ///
  /// In en, this message translates to:
  /// **'You\'ve answered {answered} of {total}. Unanswered questions count as incorrect. You can\'t change answers after submitting.'**
  String practiceConfirmUnanswered(String answered, String total);

  /// No description provided for @practiceConfirmAll.
  ///
  /// In en, this message translates to:
  /// **'You\'ve answered all {total} questions. You can\'t change answers after submitting.'**
  String practiceConfirmAll(String total);

  /// No description provided for @practiceCancel.
  ///
  /// In en, this message translates to:
  /// **'Keep answering'**
  String get practiceCancel;

  /// No description provided for @practiceResultTitle.
  ///
  /// In en, this message translates to:
  /// **'Practice result'**
  String get practiceResultTitle;

  /// No description provided for @practiceResultNote.
  ///
  /// In en, this message translates to:
  /// **'Checked on the server. This is practice, not an exam grade.'**
  String get practiceResultNote;

  /// No description provided for @practiceYourAnswer.
  ///
  /// In en, this message translates to:
  /// **'Your answer: {answer}'**
  String practiceYourAnswer(String answer);

  /// No description provided for @practiceNotAnswered.
  ///
  /// In en, this message translates to:
  /// **'You didn\'t answer this question.'**
  String get practiceNotAnswered;

  /// No description provided for @practiceCorrectAnswer.
  ///
  /// In en, this message translates to:
  /// **'Correct answer: {answer}'**
  String practiceCorrectAnswer(String answer);

  /// No description provided for @practiceCorrect.
  ///
  /// In en, this message translates to:
  /// **'Correct'**
  String get practiceCorrect;

  /// No description provided for @practiceIncorrect.
  ///
  /// In en, this message translates to:
  /// **'Incorrect'**
  String get practiceIncorrect;

  /// No description provided for @practiceExplanation.
  ///
  /// In en, this message translates to:
  /// **'Explanation'**
  String get practiceExplanation;

  /// No description provided for @practiceSource.
  ///
  /// In en, this message translates to:
  /// **'Source: page {page}'**
  String practiceSource(String page);

  /// No description provided for @practiceAgain.
  ///
  /// In en, this message translates to:
  /// **'Practise again'**
  String get practiceAgain;

  /// No description provided for @practiceBack.
  ///
  /// In en, this message translates to:
  /// **'Back to practice'**
  String get practiceBack;

  /// No description provided for @progressBasis.
  ///
  /// In en, this message translates to:
  /// **'Based only on the reading and practice recorded in this app. It isn\'t a measure of mastery.'**
  String get progressBasis;

  /// No description provided for @progressEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing recorded yet'**
  String get progressEmptyTitle;

  /// No description provided for @progressEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Open a chapter or finish a practice set and it will appear here.'**
  String get progressEmptyBody;

  /// No description provided for @progressContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue reading'**
  String get progressContinue;

  /// No description provided for @progressCompleted.
  ///
  /// In en, this message translates to:
  /// **'Chapters you marked as read'**
  String get progressCompleted;

  /// No description provided for @progressRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent practice'**
  String get progressRecent;

  /// No description provided for @progressRevise.
  ///
  /// In en, this message translates to:
  /// **'Worth revising'**
  String get progressRevise;

  /// No description provided for @progressWeak.
  ///
  /// In en, this message translates to:
  /// **'{correct} of {total} correct in your latest practice of this chapter.'**
  String progressWeak(String correct, String total);

  /// No description provided for @progressSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Re-read “{section}” ({missed} missed)'**
  String progressSuggestion(String section, String missed);

  /// No description provided for @progressHistory.
  ///
  /// In en, this message translates to:
  /// **'Reading history'**
  String get progressHistory;

  /// No description provided for @progressOpened.
  ///
  /// In en, this message translates to:
  /// **'Opened'**
  String get progressOpened;

  /// No description provided for @progressMarkedRead.
  ///
  /// In en, this message translates to:
  /// **'Marked as read'**
  String get progressMarkedRead;

  /// No description provided for @readerMarkRead.
  ///
  /// In en, this message translates to:
  /// **'Mark chapter as read'**
  String get readerMarkRead;

  /// No description provided for @readerMarkedRead.
  ///
  /// In en, this message translates to:
  /// **'Chapter marked as read.'**
  String get readerMarkedRead;

  /// No description provided for @photoTitle.
  ///
  /// In en, this message translates to:
  /// **'Photo question'**
  String get photoTitle;

  /// No description provided for @photoNotice.
  ///
  /// In en, this message translates to:
  /// **'Adhyay can\'t read photos yet. Your photos stay on this device, marked “Awaiting AI image support”. Nothing is uploaded or sent to the AI Teacher.'**
  String get photoNotice;

  /// No description provided for @photoTake.
  ///
  /// In en, this message translates to:
  /// **'Take photo'**
  String get photoTake;

  /// No description provided for @photoChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose from library'**
  String get photoChoose;

  /// No description provided for @photoPreview.
  ///
  /// In en, this message translates to:
  /// **'Photo preview'**
  String get photoPreview;

  /// No description provided for @photoRetake.
  ///
  /// In en, this message translates to:
  /// **'Retake'**
  String get photoRetake;

  /// No description provided for @photoRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get photoRemove;

  /// No description provided for @photoNote.
  ///
  /// In en, this message translates to:
  /// **'Add a note (optional)'**
  String get photoNote;

  /// No description provided for @photoSave.
  ///
  /// In en, this message translates to:
  /// **'Save photo question'**
  String get photoSave;

  /// No description provided for @photoSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved on this device.'**
  String get photoSaved;

  /// No description provided for @photoSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved on this device'**
  String get photoSavedTitle;

  /// No description provided for @photoNoneSaved.
  ///
  /// In en, this message translates to:
  /// **'No saved photo questions.'**
  String get photoNoneSaved;

  /// No description provided for @photoNoNote.
  ///
  /// In en, this message translates to:
  /// **'No note'**
  String get photoNoNote;

  /// No description provided for @photoAwaiting.
  ///
  /// In en, this message translates to:
  /// **'Awaiting AI image support'**
  String get photoAwaiting;

  /// No description provided for @photoDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete photo'**
  String get photoDelete;

  /// No description provided for @photoDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera access is off for Adhyay. To take a photo, allow it in Settings › Adhyay › Camera. You can still choose a photo from your library.'**
  String get photoDenied;

  /// No description provided for @photoUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No camera is available on this device right now. You can choose a photo from your library instead.'**
  String get photoUnavailable;

  /// No description provided for @photoTooLarge.
  ///
  /// In en, this message translates to:
  /// **'That photo is too large to keep (over 8 MB). Try a smaller one.'**
  String get photoTooLarge;

  /// No description provided for @photoFailed.
  ///
  /// In en, this message translates to:
  /// **'The photo couldn\'t be read or saved. Try again.'**
  String get photoFailed;

  /// No description provided for @readerMarkedReadQueued.
  ///
  /// In en, this message translates to:
  /// **'Marked as read on this device. It will be saved to your progress when you\'re online.'**
  String get readerMarkedReadQueued;

  /// No description provided for @sourceCreditLabel.
  ///
  /// In en, this message translates to:
  /// **'Source credit'**
  String get sourceCreditLabel;

  /// No description provided for @sourceCreditSemantics.
  ///
  /// In en, this message translates to:
  /// **'Source credit: {credit}'**
  String sourceCreditSemantics(String credit);

  /// No description provided for @sourceUnavailableTitle.
  ///
  /// In en, this message translates to:
  /// **'This source can\'t be shown'**
  String get sourceUnavailableTitle;

  /// No description provided for @sourceUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'This page isn\'t available here.'**
  String get sourceUnavailableBody;

  /// No description provided for @sourcePdfNotPermitted.
  ///
  /// In en, this message translates to:
  /// **'The original page image isn\'t available for this book.'**
  String get sourcePdfNotPermitted;

  /// No description provided for @teacherKindChecked.
  ///
  /// In en, this message translates to:
  /// **'AI explanation, checked against the cited pages'**
  String get teacherKindChecked;

  /// No description provided for @teacherKindCheckedDetail.
  ///
  /// In en, this message translates to:
  /// **'Each sentence was compared with the textbook pages below. Checks can miss mistakes, so open a page if you are unsure.'**
  String get teacherKindCheckedDetail;

  /// No description provided for @teacherKindTextbook.
  ///
  /// In en, this message translates to:
  /// **'The textbook\'s own words'**
  String get teacherKindTextbook;

  /// No description provided for @teacherKindTextbookDetail.
  ///
  /// In en, this message translates to:
  /// **'Quoted directly from the pages below.'**
  String get teacherKindTextbookDetail;

  /// No description provided for @teacherKindUnavailable.
  ///
  /// In en, this message translates to:
  /// **'AI explanation unavailable right now'**
  String get teacherKindUnavailable;

  /// No description provided for @teacherKindUnavailableDetail.
  ///
  /// In en, this message translates to:
  /// **'Textbook mode still works: the book\'s own words are shown instead.'**
  String get teacherKindUnavailableDetail;

  /// No description provided for @teacherKindLimit.
  ///
  /// In en, this message translates to:
  /// **'AI explanation limit reached'**
  String get teacherKindLimit;

  /// No description provided for @teacherKindLimitDetail.
  ///
  /// In en, this message translates to:
  /// **'Textbook mode is still available. You can ask for an AI explanation again later.'**
  String get teacherKindLimitDetail;

  /// No description provided for @libraryAcademicYear.
  ///
  /// In en, this message translates to:
  /// **'Academic year'**
  String get libraryAcademicYear;

  /// No description provided for @libraryAllSubjects.
  ///
  /// In en, this message translates to:
  /// **'All subjects'**
  String get libraryAllSubjects;

  /// No description provided for @libraryBooks.
  ///
  /// In en, this message translates to:
  /// **'Textbooks'**
  String get libraryBooks;

  /// No description provided for @librarySearch.
  ///
  /// In en, this message translates to:
  /// **'Search this book'**
  String get librarySearch;

  /// No description provided for @librarySearchWords.
  ///
  /// In en, this message translates to:
  /// **'Words or phrase'**
  String get librarySearchWords;

  /// No description provided for @libraryNoSearchResults.
  ///
  /// In en, this message translates to:
  /// **'No pages match those words.'**
  String get libraryNoSearchResults;

  /// No description provided for @libraryBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get libraryBookmarks;

  /// No description provided for @readerAddBookmark.
  ///
  /// In en, this message translates to:
  /// **'Bookmark this page'**
  String get readerAddBookmark;

  /// No description provided for @readerRemoveBookmark.
  ///
  /// In en, this message translates to:
  /// **'Remove bookmark'**
  String get readerRemoveBookmark;

  /// No description provided for @readerAskPage.
  ///
  /// In en, this message translates to:
  /// **'Ask about this page'**
  String get readerAskPage;

  /// No description provided for @readerHighlight.
  ///
  /// In en, this message translates to:
  /// **'Highlight'**
  String get readerHighlight;

  /// No description provided for @readerRemoveHighlight.
  ///
  /// In en, this message translates to:
  /// **'Remove highlight'**
  String get readerRemoveHighlight;

  /// No description provided for @readerAskSelection.
  ///
  /// In en, this message translates to:
  /// **'Ask AI Teacher'**
  String get readerAskSelection;

  /// No description provided for @readerExplainSelection.
  ///
  /// In en, this message translates to:
  /// **'Explain this passage: “{excerpt}”'**
  String readerExplainSelection(String excerpt);

  /// No description provided for @libraryPreviousMatches.
  ///
  /// In en, this message translates to:
  /// **'Previous matches'**
  String get libraryPreviousMatches;

  /// No description provided for @libraryMoreMatches.
  ///
  /// In en, this message translates to:
  /// **'More matches'**
  String get libraryMoreMatches;

  /// No description provided for @teacherPageScope.
  ///
  /// In en, this message translates to:
  /// **'This question uses the selected page.'**
  String get teacherPageScope;

  /// No description provided for @teacherFollowUpComposer.
  ///
  /// In en, this message translates to:
  /// **'Follow-up question'**
  String get teacherFollowUpComposer;

  /// No description provided for @teacherNewQuestion.
  ///
  /// In en, this message translates to:
  /// **'Start a new question'**
  String get teacherNewQuestion;

  /// Answer label when the book's own words correct a false assumption in the question
  ///
  /// In en, this message translates to:
  /// **'Your book says otherwise'**
  String get teacherKindCorrection;

  /// Explains the misconception-correction label
  ///
  /// In en, this message translates to:
  /// **'Your question assumes something the book says differently. Read the cited page.'**
  String get teacherKindCorrectionDetail;

  /// No description provided for @mathTitle.
  ///
  /// In en, this message translates to:
  /// **'Solve a maths problem'**
  String get mathTitle;

  /// No description provided for @mathIntro.
  ///
  /// In en, this message translates to:
  /// **'Type a sum, a fraction or percentage problem, or an equation with one unknown. Each step is worked out exactly.'**
  String get mathIntro;

  /// No description provided for @mathProblemLabel.
  ///
  /// In en, this message translates to:
  /// **'Maths problem'**
  String get mathProblemLabel;

  /// No description provided for @mathSolve.
  ///
  /// In en, this message translates to:
  /// **'Solve step by step'**
  String get mathSolve;

  /// No description provided for @mathSteps.
  ///
  /// In en, this message translates to:
  /// **'Steps'**
  String get mathSteps;

  /// No description provided for @mathAnswer.
  ///
  /// In en, this message translates to:
  /// **'Answer'**
  String get mathAnswer;

  /// No description provided for @mathUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This can\'t be solved here. Try arithmetic, fractions, percentages, or an equation with one unknown (for example 2x + 3 = 11).'**
  String get mathUnsupported;

  /// No description provided for @mathNeedsServer.
  ///
  /// In en, this message translates to:
  /// **'Step-by-step solving needs a connection to the Adhyay service.'**
  String get mathNeedsServer;

  /// No description provided for @photoRead.
  ///
  /// In en, this message translates to:
  /// **'Read the question'**
  String get photoRead;

  /// No description provided for @photoReadNotice.
  ///
  /// In en, this message translates to:
  /// **'The photo is sent once to the Adhyay server to read its text, and is not stored there.'**
  String get photoReadNotice;

  /// No description provided for @photoReadFailed.
  ///
  /// In en, this message translates to:
  /// **'The photo couldn\'t be read. Try a sharper photo, or type the question.'**
  String get photoReadFailed;

  /// No description provided for @photoReadLabel.
  ///
  /// In en, this message translates to:
  /// **'Question from the photo'**
  String get photoReadLabel;

  /// No description provided for @photoReadHelper.
  ///
  /// In en, this message translates to:
  /// **'Check and correct the text before using it.'**
  String get photoReadHelper;

  /// No description provided for @photoAskTeacher.
  ///
  /// In en, this message translates to:
  /// **'Ask the AI Teacher'**
  String get photoAskTeacher;

  /// No description provided for @practiceTypeNumber.
  ///
  /// In en, this message translates to:
  /// **'Your answer (a number)'**
  String get practiceTypeNumber;

  /// No description provided for @practiceTypeAnswer.
  ///
  /// In en, this message translates to:
  /// **'Your answer'**
  String get practiceTypeAnswer;

  /// No description provided for @practiceTimeLeft.
  ///
  /// In en, this message translates to:
  /// **'Time left: {clock}'**
  String practiceTimeLeft(String clock);

  /// No description provided for @practiceStartExam.
  ///
  /// In en, this message translates to:
  /// **'Timed test ({minutes} minutes)'**
  String practiceStartExam(String minutes);

  /// No description provided for @voiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Ask by voice'**
  String get voiceTitle;

  /// No description provided for @voiceBangla.
  ///
  /// In en, this message translates to:
  /// **'বাংলা'**
  String get voiceBangla;

  /// No description provided for @voiceEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get voiceEnglish;

  /// No description provided for @voiceListening.
  ///
  /// In en, this message translates to:
  /// **'Listening… say your question.'**
  String get voiceListening;

  /// No description provided for @voiceEditHint.
  ///
  /// In en, this message translates to:
  /// **'Check the words and correct them before you use them.'**
  String get voiceEditHint;

  /// No description provided for @voiceTranscript.
  ///
  /// In en, this message translates to:
  /// **'Your question'**
  String get voiceTranscript;

  /// No description provided for @voiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Voice input isn\'t available for this language on this phone, or the microphone is off. You can still type.'**
  String get voiceUnavailable;

  /// No description provided for @voicePermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'The microphone is off for Adhyay. Turn it on in the phone\'s Settings.'**
  String get voicePermissionDenied;

  /// No description provided for @voiceNeedsOnline.
  ///
  /// In en, this message translates to:
  /// **'This phone can\'t recognise this language without the internet. If you allow it, the phone\'s online speech service (Google or Apple) will hear your voice; Adhyay never receives the audio.'**
  String get voiceNeedsOnline;

  /// No description provided for @voiceAllowOnline.
  ///
  /// In en, this message translates to:
  /// **'Allow online recognition'**
  String get voiceAllowOnline;

  /// No description provided for @voiceFailed.
  ///
  /// In en, this message translates to:
  /// **'Didn\'t catch that. Try again.'**
  String get voiceFailed;

  /// No description provided for @voiceCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get voiceCancel;

  /// No description provided for @voiceStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get voiceStop;

  /// No description provided for @voiceRetry.
  ///
  /// In en, this message translates to:
  /// **'Say it again'**
  String get voiceRetry;

  /// No description provided for @voiceUse.
  ///
  /// In en, this message translates to:
  /// **'Use this question'**
  String get voiceUse;

  /// No description provided for @voiceNoTtsVoice.
  ///
  /// In en, this message translates to:
  /// **'No voice for this language is installed on this phone.'**
  String get voiceNoTtsVoice;

  /// No description provided for @voiceReadAloud.
  ///
  /// In en, this message translates to:
  /// **'Read aloud'**
  String get voiceReadAloud;

  /// No description provided for @voiceStopReading.
  ///
  /// In en, this message translates to:
  /// **'Stop reading'**
  String get voiceStopReading;

  /// No description provided for @voiceSlow.
  ///
  /// In en, this message translates to:
  /// **'Slower'**
  String get voiceSlow;

  /// No description provided for @recTitle.
  ///
  /// In en, this message translates to:
  /// **'Next for you'**
  String get recTitle;

  /// No description provided for @recWeak.
  ///
  /// In en, this message translates to:
  /// **'Practise {concept}: {correct} of your {answers} answers were right.'**
  String recWeak(String concept, String correct, String answers);

  /// No description provided for @recInsufficient.
  ///
  /// In en, this message translates to:
  /// **'Answer a few more questions on {concept} ({answers} of {needed} so far) so Adhyay can estimate it.'**
  String recInsufficient(String concept, String answers, String needed);

  /// No description provided for @recMistakes.
  ///
  /// In en, this message translates to:
  /// **'Review your {wrong} wrong answers from this week.'**
  String recMistakes(String wrong);

  /// No description provided for @recCards.
  ///
  /// In en, this message translates to:
  /// **'{due} flashcards are due today.'**
  String recCards(String due);

  /// No description provided for @recRead.
  ///
  /// In en, this message translates to:
  /// **'Finish the chapter you were reading.'**
  String get recRead;

  /// No description provided for @recPlanned.
  ///
  /// In en, this message translates to:
  /// **'Today\'s plan: {minutes} minutes. {days} days to your exam.'**
  String recPlanned(String minutes, String days);

  /// No description provided for @recSecure.
  ///
  /// In en, this message translates to:
  /// **'Every topic you\'ve practised looks secure. Try a timed test.'**
  String get recSecure;

  /// No description provided for @recExamSoon.
  ///
  /// In en, this message translates to:
  /// **'Your exam is close: take a timed test.'**
  String get recExamSoon;

  /// No description provided for @insightsTitle.
  ///
  /// In en, this message translates to:
  /// **'My learning'**
  String get insightsTitle;

  /// No description provided for @insightsLink.
  ///
  /// In en, this message translates to:
  /// **'Mastery, accuracy and trends from your answers'**
  String get insightsLink;

  /// No description provided for @planTitle.
  ///
  /// In en, this message translates to:
  /// **'Study plan'**
  String get planTitle;

  /// No description provided for @planLink.
  ///
  /// In en, this message translates to:
  /// **'A day-by-day plan up to your exam'**
  String get planLink;

  /// No description provided for @cardsTitle.
  ///
  /// In en, this message translates to:
  /// **'Flashcards'**
  String get cardsTitle;

  /// No description provided for @cardsLink.
  ///
  /// In en, this message translates to:
  /// **'Review at the right time, so you remember'**
  String get cardsLink;

  /// No description provided for @notesTitle.
  ///
  /// In en, this message translates to:
  /// **'My notes'**
  String get notesTitle;

  /// No description provided for @notesLink.
  ///
  /// In en, this message translates to:
  /// **'Your notes, linked to the book'**
  String get notesLink;

  /// No description provided for @insightsBasis.
  ///
  /// In en, this message translates to:
  /// **'Worked out only from your own graded answers. Mastery is an estimate from a standard model (Bayesian Knowledge Tracing) whose settings are not yet tuned on real learners.'**
  String get insightsBasis;

  /// No description provided for @insightsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing to show yet'**
  String get insightsEmptyTitle;

  /// No description provided for @insightsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Answer some practice questions and your progress will appear here.'**
  String get insightsEmptyBody;

  /// No description provided for @insightsAccuracy.
  ///
  /// In en, this message translates to:
  /// **'Accuracy'**
  String get insightsAccuracy;

  /// No description provided for @insightsAnswered.
  ///
  /// In en, this message translates to:
  /// **'{correct} of {answered} answers right'**
  String insightsAnswered(String correct, String answered);

  /// No description provided for @insightsTime.
  ///
  /// In en, this message translates to:
  /// **'Study time'**
  String get insightsTime;

  /// No description provided for @minutes.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String minutes(String count);

  /// No description provided for @insightsTimeBasis.
  ///
  /// In en, this message translates to:
  /// **'Practice and flashcards; reading time isn\'t measured'**
  String get insightsTimeBasis;

  /// No description provided for @insightsChapters.
  ///
  /// In en, this message translates to:
  /// **'Chapters completed'**
  String get insightsChapters;

  /// No description provided for @insightsChaptersBasis.
  ///
  /// In en, this message translates to:
  /// **'Marked complete in the reader'**
  String get insightsChaptersBasis;

  /// No description provided for @insightsTrend.
  ///
  /// In en, this message translates to:
  /// **'Last 8 weeks'**
  String get insightsTrend;

  /// No description provided for @insightsMastery.
  ///
  /// In en, this message translates to:
  /// **'Mastery by topic'**
  String get insightsMastery;

  /// No description provided for @insightsMasteryBasis.
  ///
  /// In en, this message translates to:
  /// **'Each bar is the estimated chance that you know the topic.'**
  String get insightsMasteryBasis;

  /// No description provided for @insightsNotEnough.
  ///
  /// In en, this message translates to:
  /// **'Not enough answers yet'**
  String get insightsNotEnough;

  /// No description provided for @insightsNotEnoughItem.
  ///
  /// In en, this message translates to:
  /// **'{concept}: {answers} answered, at least 3 needed'**
  String insightsNotEnoughItem(String concept, String answers);

  /// No description provided for @insightsByKind.
  ///
  /// In en, this message translates to:
  /// **'By question type (right / answered)'**
  String get insightsByKind;

  /// No description provided for @insightsHistory.
  ///
  /// In en, this message translates to:
  /// **'Recent attempts'**
  String get insightsHistory;

  /// No description provided for @insightsExam.
  ///
  /// In en, this message translates to:
  /// **'Timed test'**
  String get insightsExam;

  /// No description provided for @insightsPractice.
  ///
  /// In en, this message translates to:
  /// **'Practice'**
  String get insightsPractice;

  /// No description provided for @kindMcq.
  ///
  /// In en, this message translates to:
  /// **'Multiple choice'**
  String get kindMcq;

  /// No description provided for @kindTrueFalse.
  ///
  /// In en, this message translates to:
  /// **'True or false'**
  String get kindTrueFalse;

  /// No description provided for @kindNumeric.
  ///
  /// In en, this message translates to:
  /// **'Number answers'**
  String get kindNumeric;

  /// No description provided for @kindFill.
  ///
  /// In en, this message translates to:
  /// **'Fill in the blank'**
  String get kindFill;

  /// No description provided for @kindShort.
  ///
  /// In en, this message translates to:
  /// **'Short answer'**
  String get kindShort;

  /// No description provided for @masterySecure.
  ///
  /// In en, this message translates to:
  /// **'Secure'**
  String get masterySecure;

  /// No description provided for @masteryDeveloping.
  ///
  /// In en, this message translates to:
  /// **'Developing'**
  String get masteryDeveloping;

  /// No description provided for @masteryNeedsPractice.
  ///
  /// In en, this message translates to:
  /// **'Needs practice'**
  String get masteryNeedsPractice;

  /// No description provided for @masteryRow.
  ///
  /// In en, this message translates to:
  /// **'{concept}: {label}, estimate {estimate}, {correct} of {answers} right'**
  String masteryRow(
    String concept,
    String label,
    String estimate,
    String correct,
    String answers,
  );

  /// No description provided for @weekSummary.
  ///
  /// In en, this message translates to:
  /// **'Week of {week}: {correct} of {answered} right'**
  String weekSummary(String week, String correct, String answered);

  /// No description provided for @planBasis.
  ///
  /// In en, this message translates to:
  /// **'A day-by-day plan from the time you have and what your answers show. It changes when you skip or move something.'**
  String get planBasis;

  /// No description provided for @planExamDate.
  ///
  /// In en, this message translates to:
  /// **'Exam date'**
  String get planExamDate;

  /// No description provided for @planPickDate.
  ///
  /// In en, this message translates to:
  /// **'Choose a date'**
  String get planPickDate;

  /// No description provided for @planDailyMinutes.
  ///
  /// In en, this message translates to:
  /// **'Study time each day: {minutes} minutes'**
  String planDailyMinutes(String minutes);

  /// No description provided for @planChapters.
  ///
  /// In en, this message translates to:
  /// **'Chapters to cover'**
  String get planChapters;

  /// No description provided for @planCreate.
  ///
  /// In en, this message translates to:
  /// **'Make my plan'**
  String get planCreate;

  /// No description provided for @planSummary.
  ///
  /// In en, this message translates to:
  /// **'Exam on {date}, {days} days left'**
  String planSummary(String date, String days);

  /// No description provided for @planUnscheduled.
  ///
  /// In en, this message translates to:
  /// **'{minutes} minutes of work didn\'t fit before the exam. Add study time, or start with the top of the list.'**
  String planUnscheduled(String minutes);

  /// No description provided for @planRecalculate.
  ///
  /// In en, this message translates to:
  /// **'Update plan'**
  String get planRecalculate;

  /// No description provided for @planToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get planToday;

  /// No description provided for @planLearn.
  ///
  /// In en, this message translates to:
  /// **'Read: {concept}'**
  String planLearn(String concept);

  /// No description provided for @planPractice.
  ///
  /// In en, this message translates to:
  /// **'Practise: {concept}'**
  String planPractice(String concept);

  /// No description provided for @planRevise.
  ///
  /// In en, this message translates to:
  /// **'Revise: {concept}'**
  String planRevise(String concept);

  /// No description provided for @planMock.
  ///
  /// In en, this message translates to:
  /// **'Timed mock test'**
  String get planMock;

  /// No description provided for @reasonNotRead.
  ///
  /// In en, this message translates to:
  /// **'not read yet'**
  String get reasonNotRead;

  /// No description provided for @reasonLowMastery.
  ///
  /// In en, this message translates to:
  /// **'low estimate'**
  String get reasonLowMastery;

  /// No description provided for @reasonInsufficient.
  ///
  /// In en, this message translates to:
  /// **'needs more answers'**
  String get reasonInsufficient;

  /// No description provided for @reasonSpaced.
  ///
  /// In en, this message translates to:
  /// **'spaced review'**
  String get reasonSpaced;

  /// No description provided for @reasonRescheduled.
  ///
  /// In en, this message translates to:
  /// **'moved by you'**
  String get reasonRescheduled;

  /// No description provided for @reasonRehearsal.
  ///
  /// In en, this message translates to:
  /// **'exam rehearsal'**
  String get reasonRehearsal;

  /// No description provided for @planActions.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get planActions;

  /// No description provided for @planDone.
  ///
  /// In en, this message translates to:
  /// **'Mark as done'**
  String get planDone;

  /// No description provided for @planSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get planSkip;

  /// No description provided for @planTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Move to tomorrow'**
  String get planTomorrow;

  /// No description provided for @cardsBasis.
  ///
  /// In en, this message translates to:
  /// **'Cards come back just before you\'re likely to forget them (FSRS-4.5 with standard settings).'**
  String get cardsBasis;

  /// No description provided for @cardsReview.
  ///
  /// In en, this message translates to:
  /// **'Review due cards'**
  String get cardsReview;

  /// No description provided for @cardsFromMistakes.
  ///
  /// In en, this message translates to:
  /// **'Make cards from my mistakes'**
  String get cardsFromMistakes;

  /// No description provided for @cardsNew.
  ///
  /// In en, this message translates to:
  /// **'New card'**
  String get cardsNew;

  /// No description provided for @cardsFront.
  ///
  /// In en, this message translates to:
  /// **'Question'**
  String get cardsFront;

  /// No description provided for @cardsBack.
  ///
  /// In en, this message translates to:
  /// **'Answer'**
  String get cardsBack;

  /// No description provided for @cardsSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get cardsSave;

  /// No description provided for @cardsMyDeck.
  ///
  /// In en, this message translates to:
  /// **'My cards'**
  String get cardsMyDeck;

  /// No description provided for @cardsNoneDue.
  ///
  /// In en, this message translates to:
  /// **'No cards are due now.'**
  String get cardsNoneDue;

  /// No description provided for @cardsSessionDone.
  ///
  /// In en, this message translates to:
  /// **'Done: {count} cards reviewed.'**
  String cardsSessionDone(String count);

  /// No description provided for @cardsMade.
  ///
  /// In en, this message translates to:
  /// **'{count} new cards from your mistakes.'**
  String cardsMade(String count);

  /// No description provided for @cardsProgress.
  ///
  /// In en, this message translates to:
  /// **'Card {index} of {total}'**
  String cardsProgress(String index, String total);

  /// No description provided for @cardsWeak.
  ///
  /// In en, this message translates to:
  /// **'From a topic that needs practice'**
  String get cardsWeak;

  /// No description provided for @cardsShow.
  ///
  /// In en, this message translates to:
  /// **'Show answer'**
  String get cardsShow;

  /// No description provided for @cardsAgain.
  ///
  /// In en, this message translates to:
  /// **'Again'**
  String get cardsAgain;

  /// No description provided for @cardsHard.
  ///
  /// In en, this message translates to:
  /// **'Hard'**
  String get cardsHard;

  /// No description provided for @cardsGood.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get cardsGood;

  /// No description provided for @cardsEasy.
  ///
  /// In en, this message translates to:
  /// **'Easy'**
  String get cardsEasy;

  /// No description provided for @cardsStopSession.
  ///
  /// In en, this message translates to:
  /// **'Stop for now'**
  String get cardsStopSession;

  /// No description provided for @cardsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No cards yet'**
  String get cardsEmptyTitle;

  /// No description provided for @cardsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Add your own, or turn practice mistakes into cards.'**
  String get cardsEmptyBody;

  /// No description provided for @cardsMistakesDeck.
  ///
  /// In en, this message translates to:
  /// **'My mistakes'**
  String get cardsMistakesDeck;

  /// No description provided for @cardsDeckCounts.
  ///
  /// In en, this message translates to:
  /// **'{cards} cards · {due} due'**
  String cardsDeckCounts(String cards, String due);

  /// No description provided for @notesNew.
  ///
  /// In en, this message translates to:
  /// **'New note'**
  String get notesNew;

  /// No description provided for @notesEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit note'**
  String get notesEdit;

  /// No description provided for @notesBody.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get notesBody;

  /// No description provided for @notesSearch.
  ///
  /// In en, this message translates to:
  /// **'Search my notes'**
  String get notesSearch;

  /// No description provided for @notesEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No notes yet'**
  String get notesEmptyTitle;

  /// No description provided for @notesEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Write notes for a chapter, or save a passage from a page.'**
  String get notesEmptyBody;

  /// No description provided for @notesWhere.
  ///
  /// In en, this message translates to:
  /// **'{chapter} · page {page}'**
  String notesWhere(String chapter, String page);

  /// No description provided for @notesDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete note'**
  String get notesDelete;

  /// No description provided for @notesSaveFromPage.
  ///
  /// In en, this message translates to:
  /// **'Save to my notes'**
  String get notesSaveFromPage;

  /// No description provided for @notesSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to your notes.'**
  String get notesSaved;

  /// No description provided for @practiceAdaptive.
  ///
  /// In en, this message translates to:
  /// **'For me'**
  String get practiceAdaptive;

  /// No description provided for @practiceWeak.
  ///
  /// In en, this message translates to:
  /// **'Weak topics'**
  String get practiceWeak;

  /// No description provided for @practiceMistakes.
  ///
  /// In en, this message translates to:
  /// **'My mistakes'**
  String get practiceMistakes;

  /// No description provided for @practiceNothingToReview.
  ///
  /// In en, this message translates to:
  /// **'Nothing to review here yet. Practise first.'**
  String get practiceNothingToReview;

  /// No description provided for @notesPassage.
  ///
  /// In en, this message translates to:
  /// **'Passage from this page (optional; copy its exact words)'**
  String get notesPassage;

  /// No description provided for @officialTitle.
  ///
  /// In en, this message translates to:
  /// **'Official textbooks on nctb.gov.bd'**
  String get officialTitle;

  /// No description provided for @officialLink.
  ///
  /// In en, this message translates to:
  /// **'Your class\'s official textbooks on nctb.gov.bd'**
  String get officialLink;

  /// No description provided for @officialBasis.
  ///
  /// In en, this message translates to:
  /// **'Your class\'s official NCTB textbooks. Add a book to read it in Adhyay with search, notes and the AI Teacher; the app downloads it from NCTB.'**
  String get officialBasis;

  /// No description provided for @officialOpen.
  ///
  /// In en, this message translates to:
  /// **'Open on nctb.gov.bd'**
  String get officialOpen;

  /// No description provided for @officialLinkOnly.
  ///
  /// In en, this message translates to:
  /// **'On nctb.gov.bd'**
  String get officialLinkOnly;

  /// No description provided for @officialInTeacher.
  ///
  /// In en, this message translates to:
  /// **'In your library'**
  String get officialInTeacher;

  /// No description provided for @officialReady.
  ///
  /// In en, this message translates to:
  /// **'Ready to add'**
  String get officialReady;

  /// No description provided for @officialAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get officialAdd;

  /// No description provided for @officialOpenInApp.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get officialOpenInApp;

  /// No description provided for @officialAddFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t download this book from NCTB. Try again.'**
  String get officialAddFailed;

  /// No description provided for @importPdf.
  ///
  /// In en, this message translates to:
  /// **'Import a PDF'**
  String get importPdf;

  /// No description provided for @importMatched.
  ///
  /// In en, this message translates to:
  /// **'Added to your library: it matches an official book.'**
  String get importMatched;

  /// No description provided for @importFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open this PDF. Try another file.'**
  String get importFailed;

  /// No description provided for @importDeviceOnly.
  ///
  /// In en, this message translates to:
  /// **'On this device only'**
  String get importDeviceOnly;

  /// No description provided for @importPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get importPrevious;

  /// No description provided for @importNext.
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get importNext;

  /// No description provided for @officialEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose your class first'**
  String get officialEmptyTitle;

  /// No description provided for @officialEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'The list follows your class and version.'**
  String get officialEmptyBody;

  /// No description provided for @connectTitle.
  ///
  /// In en, this message translates to:
  /// **'Learn without internet'**
  String get connectTitle;

  /// No description provided for @connectLink.
  ///
  /// In en, this message translates to:
  /// **'Practise by SMS or USSD on any phone'**
  String get connectLink;

  /// No description provided for @connectIntro.
  ///
  /// In en, this message translates to:
  /// **'Adhyay Connect: practise questions, see your score and ask the book by SMS or USSD on any Banglalink phone, through AppLink. It uses Adhyay\'s own demonstration books.'**
  String get connectIntro;

  /// No description provided for @connectOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect needs the Adhyay server'**
  String get connectOfflineTitle;

  /// No description provided for @connectOfflineBody.
  ///
  /// In en, this message translates to:
  /// **'Sign in to the online version to set up SMS learning.'**
  String get connectOfflineBody;

  /// No description provided for @connectNotProvisioned.
  ///
  /// In en, this message translates to:
  /// **'Not available yet: Adhyay\'s AppLink service is waiting for provisioning and approval. Nothing can be sent or received until then.'**
  String get connectNotProvisioned;

  /// No description provided for @connectReceivingOnly.
  ///
  /// In en, this message translates to:
  /// **'Messages can be received, but sending replies is switched off on this server.'**
  String get connectReceivingOnly;

  /// No description provided for @connectNotYetConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Configured, but the network hasn\'t accepted a message from Adhyay yet.'**
  String get connectNotYetConfirmed;

  /// No description provided for @connectConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Working: the network last accepted a message on {date}.'**
  String connectConfirmed(String date);

  /// No description provided for @connectCodes.
  ///
  /// In en, this message translates to:
  /// **'Service codes'**
  String get connectCodes;

  /// No description provided for @connectShortCode.
  ///
  /// In en, this message translates to:
  /// **'SMS short code'**
  String get connectShortCode;

  /// No description provided for @connectKeyword.
  ///
  /// In en, this message translates to:
  /// **'SMS keyword'**
  String get connectKeyword;

  /// No description provided for @connectUssd.
  ///
  /// In en, this message translates to:
  /// **'USSD code'**
  String get connectUssd;

  /// No description provided for @connectNotAssigned.
  ///
  /// In en, this message translates to:
  /// **'Not assigned yet'**
  String get connectNotAssigned;

  /// No description provided for @connectUssdHow.
  ///
  /// In en, this message translates to:
  /// **'Dial {code} and follow the menu: daily quiz, subject, score. Menus are in English (USSD supports plain text only).'**
  String connectUssdHow(String code);

  /// No description provided for @connectCommands.
  ///
  /// In en, this message translates to:
  /// **'SMS commands'**
  String get connectCommands;

  /// No description provided for @connectCommandsHelp.
  ///
  /// In en, this message translates to:
  /// **'Send these to the short code. Replies come back by SMS.'**
  String get connectCommandsHelp;

  /// No description provided for @connectCmdSubject.
  ///
  /// In en, this message translates to:
  /// **'Choose Science or Mathematics'**
  String get connectCmdSubject;

  /// No description provided for @connectCmdQuiz.
  ///
  /// In en, this message translates to:
  /// **'Get a practice question'**
  String get connectCmdQuiz;

  /// No description provided for @connectCmdAnswer.
  ///
  /// In en, this message translates to:
  /// **'Answer it; you get the right answer and the book page'**
  String get connectCmdAnswer;

  /// No description provided for @connectCmdAsk.
  ///
  /// In en, this message translates to:
  /// **'Ask the book a question, or a sum'**
  String get connectCmdAsk;

  /// No description provided for @connectCmdScore.
  ///
  /// In en, this message translates to:
  /// **'Your score and what to practise next'**
  String get connectCmdScore;

  /// No description provided for @connectCmdLang.
  ///
  /// In en, this message translates to:
  /// **'Bangla or English'**
  String get connectCmdLang;

  /// No description provided for @connectCmdDaily.
  ///
  /// In en, this message translates to:
  /// **'One question a day'**
  String get connectCmdDaily;

  /// No description provided for @connectCmdStop.
  ///
  /// In en, this message translates to:
  /// **'Stop all messages, or start again'**
  String get connectCmdStop;

  /// No description provided for @connectLinkTitle.
  ///
  /// In en, this message translates to:
  /// **'Link your phone'**
  String get connectLinkTitle;

  /// No description provided for @connectLinkWhy.
  ///
  /// In en, this message translates to:
  /// **'Linking proves the phone is yours, so SMS practice joins your progress in the app. Until you link, nothing from your phone appears here.'**
  String get connectLinkWhy;

  /// No description provided for @connectGetCode.
  ///
  /// In en, this message translates to:
  /// **'Get a link code'**
  String get connectGetCode;

  /// No description provided for @connectSend.
  ///
  /// In en, this message translates to:
  /// **'Send this SMS from your phone:'**
  String get connectSend;

  /// No description provided for @connectTo.
  ///
  /// In en, this message translates to:
  /// **'to {code}'**
  String connectTo(String code);

  /// No description provided for @connectNoShortCodeYet.
  ///
  /// In en, this message translates to:
  /// **'The short code will appear here once AppLink assigns it.'**
  String get connectNoShortCodeYet;

  /// No description provided for @connectCodeExpiry.
  ///
  /// In en, this message translates to:
  /// **'The code works once, for 10 minutes.'**
  String get connectCodeExpiry;

  /// No description provided for @connectLinkUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Linking opens when the service is available.'**
  String get connectLinkUnavailable;

  /// No description provided for @connectLinkedPhone.
  ///
  /// In en, this message translates to:
  /// **'Linked phone {phone}'**
  String connectLinkedPhone(String phone);

  /// No description provided for @connectDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily quiz'**
  String get connectDaily;

  /// No description provided for @connectDailyNote.
  ///
  /// In en, this message translates to:
  /// **'Saved now; daily sending starts after the service is approved.'**
  String get connectDailyNote;

  /// No description provided for @connectOptedIn.
  ///
  /// In en, this message translates to:
  /// **'Messages are on.'**
  String get connectOptedIn;

  /// No description provided for @connectOptedOut.
  ///
  /// In en, this message translates to:
  /// **'You stopped messages. Send START from the phone to turn them back on.'**
  String get connectOptedOut;

  /// No description provided for @connectStop.
  ///
  /// In en, this message translates to:
  /// **'Stop messages'**
  String get connectStop;

  /// No description provided for @connectUnlink.
  ///
  /// In en, this message translates to:
  /// **'Unlink this phone'**
  String get connectUnlink;

  /// No description provided for @connectHistory.
  ///
  /// In en, this message translates to:
  /// **'SMS and USSD history'**
  String get connectHistory;

  /// No description provided for @connectHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing yet.'**
  String get connectHistoryEmpty;

  /// No description provided for @connectDelivered.
  ///
  /// In en, this message translates to:
  /// **'delivered'**
  String get connectDelivered;

  /// No description provided for @connectAccepted.
  ///
  /// In en, this message translates to:
  /// **'accepted by the network'**
  String get connectAccepted;

  /// No description provided for @connectNotSent.
  ///
  /// In en, this message translates to:
  /// **'not sent (service not active)'**
  String get connectNotSent;

  /// No description provided for @connectReceived.
  ///
  /// In en, this message translates to:
  /// **'received'**
  String get connectReceived;

  /// No description provided for @connectFailed.
  ///
  /// In en, this message translates to:
  /// **'failed'**
  String get connectFailed;

  /// No description provided for @teacherCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get teacherCopy;

  /// No description provided for @teacherCopied.
  ///
  /// In en, this message translates to:
  /// **'Answer copied'**
  String get teacherCopied;

  /// No description provided for @teacherPartialAnswer.
  ///
  /// In en, this message translates to:
  /// **'Partial answer'**
  String get teacherPartialAnswer;

  /// No description provided for @teacherCancelledServer.
  ///
  /// In en, this message translates to:
  /// **'Stopped. The server cancelled your question and saved nothing; Try again asks it again.'**
  String get teacherCancelledServer;

  /// No description provided for @tutorModeHeading.
  ///
  /// In en, this message translates to:
  /// **'Learning mode'**
  String get tutorModeHeading;

  /// No description provided for @tutorModeExplain.
  ///
  /// In en, this message translates to:
  /// **'Explain'**
  String get tutorModeExplain;

  /// No description provided for @tutorModeExplainSimply.
  ///
  /// In en, this message translates to:
  /// **'Explain simply'**
  String get tutorModeExplainSimply;

  /// No description provided for @tutorModeDeepDive.
  ///
  /// In en, this message translates to:
  /// **'Deep dive'**
  String get tutorModeDeepDive;

  /// No description provided for @tutorModeStepByStep.
  ///
  /// In en, this message translates to:
  /// **'Step by step'**
  String get tutorModeStepByStep;

  /// No description provided for @tutorModeGuideMe.
  ///
  /// In en, this message translates to:
  /// **'Guide me'**
  String get tutorModeGuideMe;

  /// No description provided for @tutorModeSummarize.
  ///
  /// In en, this message translates to:
  /// **'Summarize'**
  String get tutorModeSummarize;

  /// No description provided for @tutorModeTestMe.
  ///
  /// In en, this message translates to:
  /// **'Test me'**
  String get tutorModeTestMe;

  /// No description provided for @tutorModeCorrectUnderstanding.
  ///
  /// In en, this message translates to:
  /// **'Check my understanding'**
  String get tutorModeCorrectUnderstanding;

  /// No description provided for @tutorStudyDefinition.
  ///
  /// In en, this message translates to:
  /// **'Definition'**
  String get tutorStudyDefinition;

  /// No description provided for @tutorStudyExample.
  ///
  /// In en, this message translates to:
  /// **'Example'**
  String get tutorStudyExample;

  /// No description provided for @tutorStudyPoint.
  ///
  /// In en, this message translates to:
  /// **'Key point'**
  String get tutorStudyPoint;

  /// No description provided for @tutorStudyCause.
  ///
  /// In en, this message translates to:
  /// **'Cause'**
  String get tutorStudyCause;

  /// No description provided for @tutorStudyEffect.
  ///
  /// In en, this message translates to:
  /// **'Effect'**
  String get tutorStudyEffect;

  /// No description provided for @tutorStudyStep.
  ///
  /// In en, this message translates to:
  /// **'Step'**
  String get tutorStudyStep;

  /// No description provided for @tutorStudySummary.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get tutorStudySummary;

  /// No description provided for @tutorStudyHint.
  ///
  /// In en, this message translates to:
  /// **'Hint'**
  String get tutorStudyHint;

  /// No description provided for @tutorStudyQuestion.
  ///
  /// In en, this message translates to:
  /// **'Question'**
  String get tutorStudyQuestion;

  /// No description provided for @tutorStudyCorrect.
  ///
  /// In en, this message translates to:
  /// **'Correct'**
  String get tutorStudyCorrect;

  /// No description provided for @tutorStudyNotQuite.
  ///
  /// In en, this message translates to:
  /// **'Not quite'**
  String get tutorStudyNotQuite;

  /// No description provided for @tutorStudyDisagree.
  ///
  /// In en, this message translates to:
  /// **'Your book says otherwise'**
  String get tutorStudyDisagree;

  /// No description provided for @tutorStudyAgree.
  ///
  /// In en, this message translates to:
  /// **'Your book agrees'**
  String get tutorStudyAgree;

  /// No description provided for @tutorStudyVerdict.
  ///
  /// In en, this message translates to:
  /// **'What your book says'**
  String get tutorStudyVerdict;

  /// No description provided for @tutorStudyCorrection.
  ///
  /// In en, this message translates to:
  /// **'Correction'**
  String get tutorStudyCorrection;

  /// No description provided for @tutorStudySupport.
  ///
  /// In en, this message translates to:
  /// **'From your book'**
  String get tutorStudySupport;

  /// No description provided for @tutorStudyMathStep.
  ///
  /// In en, this message translates to:
  /// **'Working'**
  String get tutorStudyMathStep;

  /// No description provided for @tutorStudyMathAnswer.
  ///
  /// In en, this message translates to:
  /// **'Answer'**
  String get tutorStudyMathAnswer;

  /// No description provided for @tutorStudyRelated.
  ///
  /// In en, this message translates to:
  /// **'Related'**
  String get tutorStudyRelated;

  /// No description provided for @tutorStudyHidden.
  ///
  /// In en, this message translates to:
  /// **'The book\'s answer stays hidden until you ask for it or reply.'**
  String get tutorStudyHidden;

  /// No description provided for @tutorAnotherHint.
  ///
  /// In en, this message translates to:
  /// **'Another hint'**
  String get tutorAnotherHint;

  /// No description provided for @tutorShowAnswer.
  ///
  /// In en, this message translates to:
  /// **'Show me the answer'**
  String get tutorShowAnswer;

  /// No description provided for @tutorWriteAnswer.
  ///
  /// In en, this message translates to:
  /// **'Write your answer below'**
  String get tutorWriteAnswer;

  /// No description provided for @tutorHintRequest.
  ///
  /// In en, this message translates to:
  /// **'Another hint'**
  String get tutorHintRequest;

  /// No description provided for @tutorRevealRequest.
  ///
  /// In en, this message translates to:
  /// **'Show me the answer'**
  String get tutorRevealRequest;

  /// No description provided for @tutorRatingHelpful.
  ///
  /// In en, this message translates to:
  /// **'Helpful'**
  String get tutorRatingHelpful;

  /// No description provided for @tutorRatingUnhelpful.
  ///
  /// In en, this message translates to:
  /// **'Not helpful'**
  String get tutorRatingUnhelpful;

  /// No description provided for @tutorRatingIncorrectExplanation.
  ///
  /// In en, this message translates to:
  /// **'Explanation is wrong'**
  String get tutorRatingIncorrectExplanation;

  /// No description provided for @tutorRatingIncorrectCitation.
  ///
  /// In en, this message translates to:
  /// **'Citation is wrong'**
  String get tutorRatingIncorrectCitation;

  /// No description provided for @tutorRatingTooDifficult.
  ///
  /// In en, this message translates to:
  /// **'Too difficult'**
  String get tutorRatingTooDifficult;

  /// No description provided for @tutorRatingTooSimple.
  ///
  /// In en, this message translates to:
  /// **'Too simple'**
  String get tutorRatingTooSimple;

  /// No description provided for @tutorFeedback.
  ///
  /// In en, this message translates to:
  /// **'Feedback'**
  String get tutorFeedback;

  /// No description provided for @tutorFeedbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Answer feedback'**
  String get tutorFeedbackTitle;

  /// No description provided for @tutorFeedbackNote.
  ///
  /// In en, this message translates to:
  /// **'Feedback is kept for review only. It does not change the textbook or how answers are checked.'**
  String get tutorFeedbackNote;

  /// No description provided for @tutorFeedbackComment.
  ///
  /// In en, this message translates to:
  /// **'Comment (optional)'**
  String get tutorFeedbackComment;

  /// No description provided for @tutorFeedbackRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove my feedback'**
  String get tutorFeedbackRemove;

  /// No description provided for @tutorFeedbackFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save your feedback. Try again.'**
  String get tutorFeedbackFailed;

  /// No description provided for @tutorHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get tutorHistory;

  /// No description provided for @tutorNewConversation.
  ///
  /// In en, this message translates to:
  /// **'New conversation'**
  String get tutorNewConversation;

  /// No description provided for @tutorHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Conversations'**
  String get tutorHistoryTitle;

  /// No description provided for @tutorHistoryFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your conversations'**
  String get tutorHistoryFailed;

  /// No description provided for @tutorHistoryFailedBody.
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again.'**
  String get tutorHistoryFailedBody;

  /// No description provided for @tutorHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No conversations yet'**
  String get tutorHistoryEmpty;

  /// No description provided for @tutorHistoryEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Questions you ask the AI Teacher will appear here.'**
  String get tutorHistoryEmptyBody;

  /// No description provided for @tutorHistoryLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get tutorHistoryLoadMore;

  /// No description provided for @tutorHistoryUntitled.
  ///
  /// In en, this message translates to:
  /// **'Untitled conversation'**
  String get tutorHistoryUntitled;

  /// No description provided for @tutorHistoryTurns.
  ///
  /// In en, this message translates to:
  /// **'Questions: {count}'**
  String tutorHistoryTurns(String count);

  /// No description provided for @tutorHistoryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This book is no longer available'**
  String get tutorHistoryUnavailable;

  /// No description provided for @tutorHistoryOptions.
  ///
  /// In en, this message translates to:
  /// **'Conversation options'**
  String get tutorHistoryOptions;

  /// No description provided for @tutorRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get tutorRename;

  /// No description provided for @tutorRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename conversation'**
  String get tutorRenameTitle;

  /// No description provided for @tutorRenameField.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get tutorRenameField;

  /// No description provided for @tutorDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get tutorDelete;

  /// No description provided for @tutorDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this conversation?'**
  String get tutorDeleteTitle;

  /// No description provided for @tutorDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Its questions, answers and feedback are removed for good.'**
  String get tutorDeleteBody;

  /// No description provided for @tutorActionFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t do that right now. Try again.'**
  String get tutorActionFailed;

  /// No description provided for @tutorRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open this conversation'**
  String get tutorRestoreFailed;

  /// No description provided for @tutorRestoreUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This conversation\'s book is no longer available to you.'**
  String get tutorRestoreUnavailable;

  /// No description provided for @tutorRestoreReadOnly.
  ///
  /// In en, this message translates to:
  /// **'This conversation is about another book or chapter. Open it to continue the conversation.'**
  String get tutorRestoreReadOnly;

  /// No description provided for @networkOfflineBanner.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Downloaded books still open; the AI Teacher and Practice need a connection.'**
  String get networkOfflineBanner;

  /// No description provided for @officialSavedList.
  ///
  /// In en, this message translates to:
  /// **'Saved list from {when}. It may be out of date.'**
  String officialSavedList(String when);

  /// No description provided for @officialAddOffline.
  ///
  /// In en, this message translates to:
  /// **'Adding a book needs a connection.'**
  String get officialAddOffline;

  /// No description provided for @teacherWholeBook.
  ///
  /// In en, this message translates to:
  /// **'Whole book'**
  String get teacherWholeBook;

  /// No description provided for @teacherChangeBook.
  ///
  /// In en, this message translates to:
  /// **'Change book'**
  String get teacherChangeBook;

  /// No description provided for @verifySourceVerified.
  ///
  /// In en, this message translates to:
  /// **'Source verified'**
  String get verifySourceVerified;

  /// No description provided for @verifyCalculationVerified.
  ///
  /// In en, this message translates to:
  /// **'Calculation verified'**
  String get verifyCalculationVerified;

  /// No description provided for @verifyCalculationFailed.
  ///
  /// In en, this message translates to:
  /// **'Calculation check failed'**
  String get verifyCalculationFailed;

  /// No description provided for @verifyEvidenceInsufficient.
  ///
  /// In en, this message translates to:
  /// **'Evidence insufficient'**
  String get verifyEvidenceInsufficient;

  /// No description provided for @verifyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Verification unavailable'**
  String get verifyUnavailable;

  /// No description provided for @mathConcept.
  ///
  /// In en, this message translates to:
  /// **'Concept'**
  String get mathConcept;

  /// No description provided for @mathGiven.
  ///
  /// In en, this message translates to:
  /// **'Given'**
  String get mathGiven;

  /// No description provided for @mathFormula.
  ///
  /// In en, this message translates to:
  /// **'Formula'**
  String get mathFormula;

  /// No description provided for @mathFinalAnswer.
  ///
  /// In en, this message translates to:
  /// **'Final answer'**
  String get mathFinalAnswer;

  /// No description provided for @mathCheckPassed.
  ///
  /// In en, this message translates to:
  /// **'Check passed'**
  String get mathCheckPassed;

  /// No description provided for @mathCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Check did not pass'**
  String get mathCheckFailed;

  /// No description provided for @clarifyTitle.
  ///
  /// In en, this message translates to:
  /// **'Which one do you mean?'**
  String get clarifyTitle;

  /// No description provided for @clarifyBody.
  ///
  /// In en, this message translates to:
  /// **'This matches more than one place in the book. Pick the page you mean.'**
  String get clarifyBody;

  /// No description provided for @clarifyNoCandidates.
  ///
  /// In en, this message translates to:
  /// **'I couldn\'t tell which page you mean. Open the page in the book and ask about it there.'**
  String get clarifyNoCandidates;

  /// No description provided for @clarifyPage.
  ///
  /// In en, this message translates to:
  /// **'Page {page}'**
  String clarifyPage(String page);

  /// No description provided for @clarifyPickPage.
  ///
  /// In en, this message translates to:
  /// **'Choose a page in the book'**
  String get clarifyPickPage;

  /// No description provided for @officialChooseAddFromNctb.
  ///
  /// In en, this message translates to:
  /// **'Add from NCTB 2026'**
  String get officialChooseAddFromNctb;

  /// No description provided for @officialChooseAdding.
  ///
  /// In en, this message translates to:
  /// **'Downloading from NCTB and checking the file…'**
  String get officialChooseAdding;

  /// No description provided for @chooseCombinedClasses.
  ///
  /// In en, this message translates to:
  /// **'Classes 9 and 10 use the same books.'**
  String get chooseCombinedClasses;

  /// No description provided for @visualPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get visualPlay;

  /// No description provided for @visualPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get visualPause;

  /// No description provided for @visualStepBack.
  ///
  /// In en, this message translates to:
  /// **'Step back'**
  String get visualStepBack;

  /// No description provided for @visualStepForward.
  ///
  /// In en, this message translates to:
  /// **'Step forward'**
  String get visualStepForward;

  /// No description provided for @visualReplay.
  ///
  /// In en, this message translates to:
  /// **'Replay'**
  String get visualReplay;

  /// No description provided for @visualDecrease.
  ///
  /// In en, this message translates to:
  /// **'Decrease {name}'**
  String visualDecrease(String name);

  /// No description provided for @visualIncrease.
  ///
  /// In en, this message translates to:
  /// **'Increase {name}'**
  String visualIncrease(String name);

  /// No description provided for @visualStep.
  ///
  /// In en, this message translates to:
  /// **'Step {current} of {total}'**
  String visualStep(String current, String total);

  /// No description provided for @visualNumberLine.
  ///
  /// In en, this message translates to:
  /// **'Number line'**
  String get visualNumberLine;

  /// No description provided for @visualFraction.
  ///
  /// In en, this message translates to:
  /// **'Fractions'**
  String get visualFraction;

  /// No description provided for @visualLinearEquation.
  ///
  /// In en, this message translates to:
  /// **'Solving the equation'**
  String get visualLinearEquation;

  /// No description provided for @visualCoordinateGraph.
  ///
  /// In en, this message translates to:
  /// **'Straight-line graph'**
  String get visualCoordinateGraph;

  /// No description provided for @visualPythagoras.
  ///
  /// In en, this message translates to:
  /// **'Pythagoras\' theorem'**
  String get visualPythagoras;

  /// No description provided for @visualMotion.
  ///
  /// In en, this message translates to:
  /// **'Motion with constant acceleration'**
  String get visualMotion;

  /// No description provided for @visualWave.
  ///
  /// In en, this message translates to:
  /// **'Wave'**
  String get visualWave;

  /// No description provided for @visualNumberLineState.
  ///
  /// In en, this message translates to:
  /// **'Number line from {min} to {max}.'**
  String visualNumberLineState(String min, String max);

  /// No description provided for @visualMarked.
  ///
  /// In en, this message translates to:
  /// **'Marked: {marks}.'**
  String visualMarked(String marks);

  /// No description provided for @visualIntervalState.
  ///
  /// In en, this message translates to:
  /// **'Shaded interval from {lo} to {hi}.'**
  String visualIntervalState(String lo, String hi);

  /// No description provided for @visualFractionState.
  ///
  /// In en, this message translates to:
  /// **'{fraction} is {n} parts, each one of {d} equal parts of a whole.'**
  String visualFractionState(String fraction, String n, String d);

  /// No description provided for @visualLinearStart.
  ///
  /// In en, this message translates to:
  /// **'Start: {equation}'**
  String visualLinearStart(String equation);

  /// No description provided for @visualLinearSubtract.
  ///
  /// In en, this message translates to:
  /// **'Subtract {value} from both sides: {equation}'**
  String visualLinearSubtract(String value, String equation);

  /// No description provided for @visualLinearAdd.
  ///
  /// In en, this message translates to:
  /// **'Add {value} to both sides: {equation}'**
  String visualLinearAdd(String value, String equation);

  /// No description provided for @visualLinearSimplify.
  ///
  /// In en, this message translates to:
  /// **'Simplify: {equation}'**
  String visualLinearSimplify(String equation);

  /// No description provided for @visualLinearDivide.
  ///
  /// In en, this message translates to:
  /// **'Divide both sides by {value}: {equation}'**
  String visualLinearDivide(String value, String equation);

  /// No description provided for @visualLinearSolution.
  ///
  /// In en, this message translates to:
  /// **'Solution: {equation}'**
  String visualLinearSolution(String equation);

  /// No description provided for @visualGraphState.
  ///
  /// In en, this message translates to:
  /// **'Line {equation}. At x = {x}, y = {y}.'**
  String visualGraphState(String equation, String x, String y);

  /// No description provided for @visualPythagorasState.
  ///
  /// In en, this message translates to:
  /// **'Right triangle with sides a = {a} and b = {b}. a² + b² = {a2} + {b2} = {c2}, so the hypotenuse c = {c}.'**
  String visualPythagorasState(
    String a,
    String b,
    String a2,
    String b2,
    String c2,
    String c,
  );

  /// No description provided for @visualMotionState.
  ///
  /// In en, this message translates to:
  /// **'At t = {t} s: position s = {s} m, velocity v = {v} m/s.'**
  String visualMotionState(String t, String s, String v);

  /// No description provided for @visualWaveState.
  ///
  /// In en, this message translates to:
  /// **'Amplitude {amplitude} m, frequency {frequency} Hz, wavelength {wavelength} m. Speed v = fλ = {speed} m/s.'**
  String visualWaveState(
    String amplitude,
    String frequency,
    String wavelength,
    String speed,
  );

  /// No description provided for @visualXValue.
  ///
  /// In en, this message translates to:
  /// **'Value of x'**
  String get visualXValue;

  /// No description provided for @visualSideA.
  ///
  /// In en, this message translates to:
  /// **'Side a'**
  String get visualSideA;

  /// No description provided for @visualSideB.
  ///
  /// In en, this message translates to:
  /// **'Side b'**
  String get visualSideB;

  /// No description provided for @visualInitialVelocity.
  ///
  /// In en, this message translates to:
  /// **'Initial velocity u'**
  String get visualInitialVelocity;

  /// No description provided for @visualAcceleration.
  ///
  /// In en, this message translates to:
  /// **'Acceleration a'**
  String get visualAcceleration;

  /// No description provided for @visualAmplitude.
  ///
  /// In en, this message translates to:
  /// **'Amplitude'**
  String get visualAmplitude;

  /// No description provided for @visualFrequency.
  ///
  /// In en, this message translates to:
  /// **'Frequency'**
  String get visualFrequency;

  /// No description provided for @visualWavelength.
  ///
  /// In en, this message translates to:
  /// **'Wavelength'**
  String get visualWavelength;

  /// No description provided for @visualNumerator.
  ///
  /// In en, this message translates to:
  /// **'Numerator of {fraction}'**
  String visualNumerator(String fraction);

  /// No description provided for @transcriptionProvisional.
  ///
  /// In en, this message translates to:
  /// **'Read from the page image — please check'**
  String get transcriptionProvisional;

  /// No description provided for @transcriptionConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Problem confirmed'**
  String get transcriptionConfirmed;

  /// No description provided for @transcriptionFailed.
  ///
  /// In en, this message translates to:
  /// **'I couldn\'t read this problem from the page. Type it below and I\'ll solve it.'**
  String get transcriptionFailed;

  /// No description provided for @transcriptionField.
  ///
  /// In en, this message translates to:
  /// **'Problem'**
  String get transcriptionField;

  /// No description provided for @transcriptionConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get transcriptionConfirm;

  /// No description provided for @transcriptionEditSolve.
  ///
  /// In en, this message translates to:
  /// **'Edit and solve'**
  String get transcriptionEditSolve;

  /// No description provided for @transcriptionSolve.
  ///
  /// In en, this message translates to:
  /// **'Solve'**
  String get transcriptionSolve;

  /// No description provided for @transcriptionOpenPage.
  ///
  /// In en, this message translates to:
  /// **'Open the page'**
  String get transcriptionOpenPage;

  /// No description provided for @practiseSimilar.
  ///
  /// In en, this message translates to:
  /// **'Practise similar'**
  String get practiseSimilar;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['bn', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'bn':
      return AppLocalizationsBn();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
