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

  /// No description provided for @tabProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get tabProfile;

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

  /// No description provided for @homeHeadline.
  ///
  /// In en, this message translates to:
  /// **'Learn from the page, not from guesses.'**
  String get homeHeadline;

  /// No description provided for @homeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Adhyay teaches from your NCTB textbook and shows the exact page behind every answer.'**
  String get homeSubtitle;

  /// No description provided for @homeHowTitle.
  ///
  /// In en, this message translates to:
  /// **'How a lesson works'**
  String get homeHowTitle;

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

  /// No description provided for @homeClassEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No class chosen yet'**
  String get homeClassEmptyTitle;

  /// No description provided for @homeClassEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'After you sign in, choose your class (6–10) and medium to see your books here.'**
  String get homeClassEmptyBody;

  /// No description provided for @learnTitle.
  ///
  /// In en, this message translates to:
  /// **'Your library'**
  String get learnTitle;

  /// No description provided for @learnEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No textbooks yet'**
  String get learnEmptyTitle;

  /// No description provided for @learnEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Books appear here once verified NCTB textbooks for your class are added. Adhyay never shows a book without a confirmed source.'**
  String get learnEmptyBody;

  /// No description provided for @teacherTitle.
  ///
  /// In en, this message translates to:
  /// **'AI Teacher'**
  String get teacherTitle;

  /// No description provided for @teacherEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Ask about a page you are reading'**
  String get teacherEmptyTitle;

  /// No description provided for @teacherEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Answers will cite the textbook page they come from. When the book does not cover a question, your teacher will say so.'**
  String get teacherEmptyBody;

  /// No description provided for @teacherComposerLabel.
  ///
  /// In en, this message translates to:
  /// **'Your question'**
  String get teacherComposerLabel;

  /// No description provided for @teacherComposerHelper.
  ///
  /// In en, this message translates to:
  /// **'Open a book chapter first to ask a question.'**
  String get teacherComposerHelper;

  /// No description provided for @practiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Practice'**
  String get practiceTitle;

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

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Daylight'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Night Sky'**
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
