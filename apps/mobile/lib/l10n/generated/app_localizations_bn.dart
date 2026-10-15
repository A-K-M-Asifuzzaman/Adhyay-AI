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
}
