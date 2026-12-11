import 'package:flutter/material.dart';

/// Design preview data for the UI-01 showcase. Self-authored and fictional: no learner, no
/// real progress and no textbook content. Every screen says so in its footer.
abstract final class DesignFixtures {
  static const notice = 'Design preview data — not learner data';

  static const learner = 'Nadia';
  static const learnerBn = 'নাদিয়া';

  static const continueTitle = 'Evaporation and condensation';
  static const continueMeta = 'Science · Chapter 3 · page 12 of 40';
  static const continueProgress = 0.30;

  static const subjects = <Subject>[
    Subject('Science', 'বিজ্ঞান', Icons.science_outlined, 0.62),
    Subject('Mathematics', 'গণিত', Icons.functions_rounded, 0.41),
    Subject('Bangla', 'বাংলা', Icons.translate_rounded, 0.78),
    Subject('English', 'ইংরেজি', Icons.menu_book_outlined, 0.35),
    Subject('ICT', 'তথ্য ও যোগাযোগ প্রযুক্তি', Icons.memory_rounded, 0.22),
  ];

  static const books = <Book>[
    Book(
      'Changes of State: A Demonstration Text',
      'Science · Class 6',
      0.30,
      3,
    ),
    Book('পদার্থের অবস্থা ও রূপান্তর', 'বিজ্ঞান · ষষ্ঠ শ্রেণি', 0.55, 1),
    Book('Numbers, Patterns and Proof', 'Mathematics · Class 7', 0.12, 4),
    Book('আলো ও শব্দের গল্প', 'বিজ্ঞান · সপ্তম শ্রেণি', 0.80, 2),
    Book('The Water Cycle Workbook', 'Science · Class 6', 0.05, 5),
    Book('ব্যাকরণের সহজ পাঠ', 'বাংলা · অষ্টম শ্রেণি', 0.40, 0),
  ];

  static const path = <PathStep>[
    PathStep('Read: evaporation', '8 min', true),
    PathStep('Ask: why does sweat cool us?', '3 min', true),
    PathStep('Practice: 5 questions', '10 min', false),
    PathStep('Review: condensation', '6 min', false),
  ];

  static const question = 'বাষ্পীভবন আর ঘনীভবনের পার্থক্য কী? Explain simply.';
  static const answer =
      'Evaporation turns liquid water into vapour when it gains heat; condensation is the '
      'reverse, as vapour loses heat and becomes liquid. বাষ্পীভবনে পানি তাপ গ্রহণ করে, '
      'আর ঘনীভবনে তাপ ত্যাগ করে।';
  static const answerClaims = <String>[
    'Evaporation needs heat: a puddle dries faster in the sun.',
    'Condensation releases heat: droplets form on a cold glass.',
  ];
  static const citations = <String>['p. 12', 'p. 14'];

  static const weekLabels = ['Sa', 'Su', 'Mo', 'Tu', 'We', 'Th', 'Fr'];
  static const weekMinutes = <double>[24, 38, 30, 46, 52, 41, 60];
  static const accuracy = <double>[52, 58, 55, 63, 61, 68, 72];
  static const streak = '12 days';
  static const streakBn = '১২ দিন';
  static const mastery = 0.68;
  static const answered = '146';

  static const topics = <Topic>[
    Topic('States of matter', 0.82),
    Topic('Heat and temperature', 0.64),
    Topic('The water cycle', 0.47),
    Topic('ঘনীভবন ও শিশির', 0.39),
  ];

  /// Rendering checks: conjuncts, Bengali numerals, mixed scripts, mathematics.
  static const conjuncts = 'ক্ষ ঙ্গ ন্ত্র স্ত্র জ্ঞ হ্ম ক্ত্র ষ্ণ';
  static const numerals = '০ ১ ২ ৩ ৪ ৫ ৬ ৭ ৮ ৯ — ৮৫°C, ১২/৪০';
  static const mixed = 'অধ্যায় ৩: Evaporation (বাষ্পীভবন) — page ১২';
  static const maths = 'x² + ২x − ৮ = ০   √৪৯ = ৭   π ≈ ৩.১৪১৬   Q = m × L';
}

@immutable
class Subject {
  const Subject(this.title, this.titleBn, this.icon, this.progress);
  final String title, titleBn;
  final IconData icon;
  final double progress;
}

@immutable
class Book {
  const Book(this.title, this.meta, this.progress, this.seed);
  final String title, meta;
  final double progress;
  final int seed;
}

@immutable
class PathStep {
  const PathStep(this.title, this.duration, this.done);
  final String title, duration;
  final bool done;
}

@immutable
class Topic {
  const Topic(this.title, this.mastery);
  final String title;
  final double mastery;
}
