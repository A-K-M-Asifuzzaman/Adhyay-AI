// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Bengali Bangla (`bn`).
class AppLocalizationsBn extends AppLocalizations {
  AppLocalizationsBn([String locale = 'bn']) : super(locale);

  @override
  String get appName => 'অধ্যায়';

  @override
  String get tabHome => 'হোম';

  @override
  String get tabLearn => 'শেখা';

  @override
  String get tabTeacher => 'এআই শিক্ষক';

  @override
  String get tabPractice => 'অনুশীলন';

  @override
  String get tabProfile => 'প্রোফাইল';

  @override
  String get retry => 'আবার চেষ্টা করো';

  @override
  String get loading => 'লোড হচ্ছে';

  @override
  String get homeHeadline => 'অনুমান নয়, বইয়ের পাতা থেকে শেখো।';

  @override
  String get homeSubtitle =>
      'অধ্যায় তোমার NCTB পাঠ্যবই থেকে শেখায় এবং প্রতিটি উত্তরের পেছনের সঠিক পৃষ্ঠাটি দেখায়।';

  @override
  String get homeHowTitle => 'একটি পাঠ যেভাবে চলে';

  @override
  String get homeStepReadTitle => 'পৃষ্ঠাটি পড়ো';

  @override
  String get homeStepReadBody =>
      'তোমার পাঠ্যবইয়ের অধ্যায় পৃষ্ঠা ধরে ধরে খোলো।';

  @override
  String get homeStepAskTitle => 'এআই শিক্ষককে প্রশ্ন করো';

  @override
  String get homeStepAskBody =>
      'যা পড়ছ তা নিয়ে বাংলা বা ইংরেজিতে প্রশ্ন করো।';

  @override
  String get homeStepCheckTitle => 'উৎস যাচাই করো';

  @override
  String get homeStepCheckBody =>
      'প্রতিটি উত্তর যে পৃষ্ঠা থেকে এসেছে তা দেখায়, অথবা স্পষ্ট জানায় যে বইয়ে বিষয়টি নেই।';

  @override
  String get homeStepPracticeTitle => 'অনুশীলন ও অগ্রগতি';

  @override
  String get homeStepPracticeBody =>
      'অধ্যায়ের প্রশ্নের উত্তর দাও এবং তোমার আসল উত্তর থেকে তৈরি অগ্রগতি দেখো।';

  @override
  String get homeClassEmptyTitle => 'এখনো কোনো শ্রেণি বাছাই করা হয়নি';

  @override
  String get homeClassEmptyBody =>
      'সাইন ইন করার পর তোমার শ্রেণি (৬–১০) ও মাধ্যম বেছে নাও, তাহলে এখানে তোমার বইগুলো দেখতে পাবে।';

  @override
  String get learnTitle => 'তোমার লাইব্রেরি';

  @override
  String get learnEmptyTitle => 'এখনো কোনো পাঠ্যবই নেই';

  @override
  String get learnEmptyBody =>
      'তোমার শ্রেণির যাচাইকৃত NCTB পাঠ্যবই যুক্ত হলে এখানে দেখা যাবে। নিশ্চিত উৎস ছাড়া অধ্যায় কোনো বই দেখায় না।';

  @override
  String get teacherTitle => 'এআই শিক্ষক';

  @override
  String get teacherEmptyTitle => 'যে পৃষ্ঠা পড়ছ তা নিয়ে প্রশ্ন করো';

  @override
  String get teacherEmptyBody =>
      'উত্তরে পাঠ্যবইয়ের সংশ্লিষ্ট পৃষ্ঠার উল্লেখ থাকবে। বইয়ে কোনো প্রশ্নের উত্তর না থাকলে শিক্ষক তা জানিয়ে দেবেন।';

  @override
  String get teacherComposerLabel => 'তোমার প্রশ্ন';

  @override
  String get teacherComposerHelper =>
      'প্রশ্ন করতে আগে বইয়ের একটি অধ্যায় খোলো।';

  @override
  String get practiceTitle => 'অনুশীলন';

  @override
  String get practiceEmptyTitle => 'এখনো কোনো অনুশীলন সেট নেই';

  @override
  String get practiceEmptyBody =>
      'অধ্যায়ের কুইজ সার্ভারে যাচাই হয়, তাই তুমি যে নম্বর দেখবে সেটিই চূড়ান্ত।';

  @override
  String get profileTitle => 'প্রোফাইল';

  @override
  String get profileSignedOutTitle => 'সাইন ইন করা হয়নি';

  @override
  String get profileSignedOutBody =>
      'অ্যাকাউন্ট সুবিধা পরবর্তী আপডেটে আসছে। নিচের সেটিংস এই ডিভাইসে সংরক্ষিত থাকে।';

  @override
  String get appearanceTitle => 'থিম';

  @override
  String get themeSystem => 'সিস্টেম';

  @override
  String get themeLight => 'দিনের আলো';

  @override
  String get themeDark => 'রাতের আকাশ';

  @override
  String get languageTitle => 'ভাষা';

  @override
  String get languageSystem => 'ডিভাইস';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageBangla => 'বাংলা';

  @override
  String get aboutTitle => 'এই সংস্করণ সম্পর্কে';

  @override
  String get serviceTitle => 'অধ্যায় সার্ভিস';

  @override
  String get serviceChecking => 'সংযোগ যাচাই হচ্ছে…';

  @override
  String serviceOk(String version) {
    return 'সংযুক্ত · API $version';
  }

  @override
  String get licensesTitle => 'ওপেন-সোর্স লাইসেন্স';

  @override
  String get showPassword => 'পাসওয়ার্ড দেখাও';

  @override
  String get hidePassword => 'পাসওয়ার্ড লুকাও';

  @override
  String get errorTitle => 'লোড করা যায়নি';

  @override
  String get errorNetwork =>
      'অধ্যায়ের সাথে সংযোগ করা যাচ্ছে না। ইন্টারনেট সংযোগ পরীক্ষা করো।';

  @override
  String get errorTimeout => 'সার্ভার সাড়া দিতে বেশি সময় নিচ্ছে।';

  @override
  String get errorUnavailable => 'সেবাটি সাময়িকভাবে বন্ধ আছে।';

  @override
  String get errorSignIn => 'চালিয়ে যেতে সাইন ইন করো।';

  @override
  String get errorNotConfigured => 'এই সংস্করণে কোনো সার্ভার নির্ধারণ করা নেই।';

  @override
  String get errorGeneric => 'কিছু একটা ভুল হয়েছে।';

  @override
  String get profileOpen => 'প্রোফাইল ও সেটিংস';

  @override
  String get demoBadge => 'প্রদর্শনী';

  @override
  String get demoBookNotice =>
      'অধ্যায়ের নিজস্ব রচিত প্রদর্শনী বই, NCTB পাঠ্যবই নয়। এতে কোনো NCTB বই থেকে উদ্ধৃতি নেই।';

  @override
  String bookMeta(String grade, String year) {
    return 'শ্রেণি $grade, $year সংস্করণ';
  }

  @override
  String pageLabel(String page) {
    return 'পৃষ্ঠা $page';
  }

  @override
  String pdfPageLabel(String page) {
    return 'PDF-এর $page নম্বর পাতা';
  }

  @override
  String chapterLabel(String number) {
    return 'অধ্যায় $number';
  }

  @override
  String homeMapLabel(String section) {
    return 'এই বইয়ের অধ্যায়ের মানচিত্র। তুমি এখন $section অংশে।';
  }

  @override
  String get homeMapLabelStart => 'এই বইয়ের অধ্যায়ের মানচিত্র।';

  @override
  String get homeContinueTitle => 'পড়া চালিয়ে যাও';

  @override
  String get homeStartTitle => 'পড়া শুরু করো';

  @override
  String get homeContinueAction => 'চালিয়ে যাও';

  @override
  String get homeStartAction => 'অধ্যায় খোলো';

  @override
  String get homeAskAction => 'শিক্ষককে প্রশ্ন করো';

  @override
  String get homeChaptersTitle => 'এই বইয়ে';

  @override
  String get learnOpenPdf => 'মূল বই (PDF)';

  @override
  String get learnPdfOnly => 'শুধু মূল পৃষ্ঠা';

  @override
  String get learnMoreBooks => 'অন্য বিষয়ের বই যাচাই হলে এখানে আসবে।';

  @override
  String get readerAsk => 'এই অংশ নিয়ে প্রশ্ন করো';

  @override
  String readerOriginalPage(String page) {
    return 'মূল পৃষ্ঠা $page';
  }

  @override
  String get readerOpenOriginal => 'মূল পৃষ্ঠা খোলো';

  @override
  String get readerNext => 'পরের অংশ';

  @override
  String get readerGlossaryTitle => 'এই অংশের শব্দ';

  @override
  String get readerFallbackTitle => 'মূল পৃষ্ঠায় দেখানো আছে';

  @override
  String get readerFallbackText => 'লেখায় পড়ো';

  @override
  String get readerPdfOnlyTitle => 'এই অংশটি মূল পৃষ্ঠায় পড়ো';

  @override
  String get readerPdfOnlyBody => 'অংশটি এখনো লেখায় রূপান্তর করা হয়নি।';

  @override
  String get readerMissingTitle => 'অংশটি পাওয়া যায়নি';

  @override
  String get readerMissingBody =>
      'নতুন সংস্করণে হয়তো সরানো হয়েছে। লাইব্রেরিতে ফিরে অংশ বেছে নাও।';

  @override
  String get readerBackToLibrary => 'লাইব্রেরিতে ফেরো';

  @override
  String get readerOpening => 'অংশটি খোলা হচ্ছে';

  @override
  String get sourceTitle => 'মূল পৃষ্ঠা';

  @override
  String get sourceQuoteTitle => 'উদ্ধৃত অংশ';

  @override
  String get sourcePageTextTitle => 'এই পৃষ্ঠার লেখা';

  @override
  String get sourceMatched => 'উদ্ধৃতিটি এই পৃষ্ঠার লেখার সঙ্গে হুবহু মিলেছে।';

  @override
  String get sourceMatchedNote =>
      'এটি শব্দ মিলিয়ে দেখে, উত্তর ঠিক কি না তা নয়।';

  @override
  String get sourceUnverified => 'উদ্ধৃতিটি পৃষ্ঠার সঙ্গে যাচাই করা হয়নি।';

  @override
  String get sourceMismatch =>
      'উদ্ধৃতিটি পৃষ্ঠার লেখার সঙ্গে মেলেনি, তাই কিছু চিহ্নিত করা হয়নি।';

  @override
  String sourceImageLabel(String page) {
    return 'মূল পৃষ্ঠা $page-এর ছবি। পৃষ্ঠার লেখা নিচে আছে।';
  }

  @override
  String get sourceRendering => 'মূল পৃষ্ঠা তৈরি হচ্ছে';

  @override
  String get sourceImageFailed => 'পৃষ্ঠার ছবি দেখানো গেল না। লেখা নিচে আছে।';

  @override
  String get sourceNoPdfPage => 'এই উৎসের মূল পৃষ্ঠা খোলা যাচ্ছে না।';

  @override
  String get teacherDemoNotice =>
      'প্রদর্শনী মোড: উত্তরগুলো প্রদর্শনী বই থেকে আগে তৈরি নমুনা, লাইভ এআই নয়। অল্প কয়েকটি প্রশ্নেরই উত্তর আছে।';

  @override
  String teacherScope(String scope) {
    return 'খোঁজা হচ্ছে: $scope';
  }

  @override
  String get teacherSuggestions => 'এভাবে জিজ্ঞেস করো';

  @override
  String get teacherComposerHint => 'তোমার বই নিয়ে প্রশ্ন লেখো';

  @override
  String get teacherSend => 'প্রশ্ন পাঠাও';

  @override
  String get teacherStageStarting => 'প্রশ্ন পাঠানো হচ্ছে';

  @override
  String get teacherStageRetrieving => 'বইয়ে খোঁজা হচ্ছে';

  @override
  String get teacherStageVerifying => 'উদ্ধৃতি পৃষ্ঠার সঙ্গে মেলানো হচ্ছে';

  @override
  String get teacherStageAnswering => 'উত্তর লেখা হচ্ছে';

  @override
  String teacherAnswerFrom(String count) {
    return 'বইয়ের $countটি পৃষ্ঠা থেকে';
  }

  @override
  String get teacherAnswerFromOne => 'বইয়ের একটি পৃষ্ঠা থেকে';

  @override
  String get teacherDemoAnswer => 'আগে তৈরি প্রদর্শনী উত্তর, লাইভ তৈরি নয়';

  @override
  String get teacherSourcesTitle => 'উৎস';

  @override
  String teacherSourceMark(String n) {
    return 'উৎস $n';
  }

  @override
  String teacherOpenPage(String page) {
    return 'পৃষ্ঠা $page খোলো';
  }

  @override
  String teacherOpenPageSemantics(String n, String page) {
    return 'উৎস $n: মূল বইয়ের পৃষ্ঠা $page খোলো';
  }

  @override
  String teacherEvidenceId(String id) {
    return 'প্রমাণ আইডি $id';
  }

  @override
  String get teacherStatusMatched => 'উদ্ধৃতি পৃষ্ঠার লেখার সঙ্গে মিলেছে';

  @override
  String get teacherStatusUnverified => 'পৃষ্ঠার সঙ্গে যাচাই করা হয়নি';

  @override
  String get teacherAbstainTitle => 'তোমার বইয়ে এর উত্তর পাইনি';

  @override
  String teacherAbstainBody(String scope) {
    return '$scope খুঁজে দেখেছি। বইয়ের বাইরে আন্দাজ করব না।';
  }

  @override
  String get teacherEditQuestion => 'প্রশ্নটা বদলাও';

  @override
  String get teacherOfflineTitle => 'মনে হচ্ছে তুমি অফলাইনে';

  @override
  String get teacherOfflineBody =>
      'পড়া চলবে। শিক্ষকের উত্তরের জন্য সংযোগ লাগবে, আর তোমার প্রশ্নটা রাখা আছে।';

  @override
  String get teacherFailedTitle => 'উত্তর পাওয়া গেল না';

  @override
  String get teacherBackToReading => 'পড়ায় ফেরো';
}
