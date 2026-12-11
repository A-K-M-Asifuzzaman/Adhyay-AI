# Local contract transcript (not provider evidence)

## SMS (English)

- **Learner SMS:** `HELP`
  - **Adhyay SMS:** Adhyay: free textbook practice. LANG EN/BN, SUBJECT, QUIZ, NEXT, ASK <question>, SCORE, DAILY ON/OFF, LINK <code>, STOP. Questions are from Adhyay's own demonstration books, not NCTB.
- **Learner SMS:** `SUBJECT`
  - **Adhyay SMS:** Choose a subject: 1 Science, 2 Mathematics. Reply e.g. SUBJECT 1.
- **Learner SMS:** `SUBJECT 1`
  - **Adhyay SMS:** Subject: Science. Reply QUIZ for a question.
- **Learner SMS:** `QUIZ`
  - **Adhyay SMS:** In the food chain on the page, what kind of consumer is the snake that eats the frog? A) Producer B) Primary consumer C) Secondary consumer D) Tertiary consumer. Reply A-D
- **Learner SMS:** `B`
  - **Adhyay SMS:** Not quite. Answer: Tertiary consumer. A snake that eats the frog is a tertiary consumer. (Book p.6) Reply NEXT for another, SCORE for progress.
- **Learner SMS:** `NEXT`
  - **Adhyay SMS:** For at least how many seconds should we wash our hands with soap? Reply with a number (seconds)
- **Learner SMS:** `A`
  - **Adhyay SMS:** Not quite. Answer: 20 seconds. Washing hands with soap for at least twenty seconds helps stop germs from spreading. (Book p.24) Reply NEXT for another, SCORE for progress.
- **Learner SMS:** `SCORE`
  - **Adhyay SMS:** 0 of 2 right. Practise next: Germs.
- **Learner SMS:** `ASK What is condensation?`
  - **Adhyay SMS:** High in the sky the vapour cools and turns back into tiny drops of water, which gather as clouds. This change is condensation. (p.1)
- **Learner SMS:** `ASK 2/3 + 1/6`
  - **Adhyay SMS:** 5/6. Common denominator 6: 2/3 = 4/6; 1/6 = 1/6; 2/3 + 1/6 = 5/6; As a decimal: 0.833333

## SMS (Bangla)

- **Learner SMS:** `LANG BN`
  - **Adhyay SMS:** ভাষা: বাংলা।
- **Learner SMS:** `SUBJECT`
  - **Adhyay SMS:** বিষয় বেছে নাও: 1 বিজ্ঞান, 2 গণিত। যেমন লেখো SUBJECT 1।
- **Learner SMS:** `SUBJECT 1`
  - **Adhyay SMS:** বিষয়: বিজ্ঞান। প্রশ্নের জন্য QUIZ লেখো।
- **Learner SMS:** `QUIZ`
  - **Adhyay SMS:** সৌরজগতের সবচেয়ে বড় গ্রহ ____। উত্তরটি লেখো।
- **Learner SMS:** `A`
  - **Adhyay SMS:** হয়নি। উত্তর: বৃহস্পতি। বৃহস্পতি সবচেয়ে বড় গ্রহ। (বই পৃ. 9) আরেকটির জন্য NEXT, অগ্রগতির জন্য SCORE।
- **Learner SMS:** `STOP`
  - **Adhyay SMS:** অধ্যায়ের আর কোনো বার্তা পাবে না। ফিরতে START লেখো।
- **Learner SMS:** `QUIZ`
- **Learner SMS:** `START`
  - **Adhyay SMS:** অধ্যায়ে স্বাগতম। বিষয় বাছতে SUBJECT, তারপর QUIZ লেখো। বন্ধ করতে STOP, সাহায্যে HELP।

## USSD (plain ASCII, English edition)

- **USSD mo-init `*000#`** -> mt-cont: Adhyay learning / 1 Daily quiz / 2 Choose subject / 3 My score / 0 Exit
- **USSD mo-cont `1`** -> mt-cont: Choose subject / 1 Science / 2 Mathematics / 9 Back
- **USSD mo-cont `1`** -> mt-cont: What colour does an acid turn blue litmus paper? / 1 Green / 2 Red / 3 Yellow / 4 It stays blue
- **USSD mo-cont `2`** -> mt-cont: Correct! An acid turns blue litmus red. (Book p.18) / 1 Next / 0 Exit
- **USSD mo-cont `1`** -> mt-cont: Through which does sound travel fastest, according to the page? / 1 Air / 2 Empty space / 3 Solids / 4 It travels equally fast in all
- **USSD mo-cont `3`** -> mt-cont: Correct! Sound travels faster in solids than in air, and it cannot travel through empty space. (Book p.15) / 1 Next / 0 Exit
- **USSD mo-cont `0`** -> mt-fin: Thank you for learning with Adhyay.

Outbound requests recorded: 24 (password field removed). Every inbound payload was acknowledged with S1000.
