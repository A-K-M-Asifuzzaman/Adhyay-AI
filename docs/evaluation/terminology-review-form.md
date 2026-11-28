# Instructor terminology review form

Phase B4 · self-authored demo books only. **Nothing below is teacher-verified yet.** The pairs were learned automatically from the parallel English and Bangla demo books (`services/ingestion/terminology.py`).

Each pair you approve is copied, with your name and the date, into `teacher_approved` in `services/api/fixtures/terminology-audit.json`. Only then may retrieval use it. Unapproved rows stay disabled.

Reviewer name: ____________________ Date: ____________

## Part A · Ambiguous terms (the source could not decide)

For each English term, circle the correct Bangla equivalent, or write "none" or a better word.

| English | Candidate Bangla words found in the aligned sentence | Correct choice |
|---|---|---|
| stomach | অন্ননালি / অম্ল / কাজটি / চালিয়ে / পাকস্থলীতে / পাচক | |
| cloud | আকাশের / কণায় / মেঘ | |
| chamber | অলিন্দ / চারটি / নিলয় / প্রকোষ্ঠ | |
| planet | গ্রহ / বৃহস্পতি | |
| consumer | খাদক / ঘাসফড়িং | |
| loamy | কাদা / দোআঁশ / বালি / যথেষ্ট | |
| tide | জোয়ার / ভাটা | |
| glucose | গ্লুকোজ / মিলিয়ে / শর্করা / শোষিত | |
| mangrove | ঝড় / ম্যানগ্রোভ / রক্ষা / সুন্দরবন | |
| pipe | অন্ননালি / অম্ল / কাজটি / চালিয়ে / পাকস্থলীতে / পাচক | |
| producer | উৎপাদক | |
| evaporation | বাষ্পীভবন | |
| acid (digestion page) | অম্ল (the acid-base page uses এসিড, already accepted) | |

## Part B · Machine pairs from co-occurrence statistics only (disabled by default)

The author's audit judged these correct. Six other statistical pairs were wrong or partial and are permanently disabled (`build=চাপ`, `bulge=সমুদ্রের`, `machine=সরল`, `current=প্রবাহিত`, `effort=প্রয়োগ`, `vapour=জলীয়`). Mark each row ✓ (correct) or ✗.

| English | Bangla | ✓ / ✗ |
|---|---|---|
| absorb | শোষণ | |
| air | বাতাস | |
| animal | প্রাণী | |
| bar | দণ্ড | |
| begin | শুরু | |
| blood | রক্ত | |
| body | দেহ | |
| bulb | বাল্ব | |
| change | পরিবর্তন | |
| circuit | বর্তনী | |
| complete | সম্পূর্ণ | |
| damage | ক্ষতি | |
| denominator | হর | |
| different | ভিন্ন | |
| distance | দূরত্ব | |
| earth | পৃথিবী | |
| eat | খায় | |
| energy | শক্তি | |
| example | যেমন | |
| far | দূর | |
| fertile | উর্বর | |
| food | খাদ্য | |
| green | সবুজ | |
| healthy | সুস্থ | |
| heavy | ভারী | |
| hold | ধরে | |
| humus | হিউমাস | |
| juice | রস | |
| lemon | লেবু | |
| liquid | তরল | |
| metre | মিটার | |
| mixture | মিশ্রণ | |
| moon | চাঁদ | |
| north | উত্তর | |
| number | সংখ্যা | |
| numerator | লব | |
| orange | কমলা | |
| particle | কণা | |
| plant | উদ্ভিদ | |
| plate | প্লেট | |
| pole | মেরু | |
| rain | বৃষ্টি | |
| river | নদী | |
| rock | শিলা | |
| root | মূল | |
| rope | দড়ি | |
| sac | বায়ুথলি | |
| seed | বীজ | |
| soap | সাবান | |
| solid | কঠিন | |
| switch | সুইচ | |
| temperature | তাপমাত্রা | |
| test | পরীক্ষা | |
| tree | গাছ | |
| vibration | কম্পন | |
| water | পানি | |

Part A: 13 terms. Part B: 56 pairs. The full candidate list (1,360 pairs) stays in `docs/rag/phase-b3-r2/teacher-review-terminology.csv` for later review.
