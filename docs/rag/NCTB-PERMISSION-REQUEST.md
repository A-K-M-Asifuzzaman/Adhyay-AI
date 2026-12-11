# Permission request to NCTB: draft

> **DRAFT. NOT SENT.** It goes out only after the owner approves it and fills in the placeholders in `[brackets]`. Instructor consent does not replace NCTB's copyright authorization; this letter asks the rights holder directly.

## Who to address

These contacts come from NCTB's official officers directory, https://nctb.gov.bd/pages/officers. They were read on 2026-11-28 and re-read on 2026-11-28 for this final version, with the same names, emails and phones both times. Confirm them again on the day of sending.

| Role | Name | Official email | Office phone |
|---|---|---|---|
| **To:** Chairman (চেয়ারম্যান), Chairman's office | Professor Mohammad Fakhrul Mawla | chairman@nctb.gov.bd | 2233-85432 (room 501) |
| **Cc:** Member (Textbook) wing (সদস্য, পাঠ্যপুস্তক) | Professor Mohammad Abu Naser Tuku | membertext@nctb.gov.bd | 2233-80805 (room 301) |
| Possible Cc: Chief Editor, Education and Editing Branch (প্রধান সম্পাদক, acting / অ.দা.) | Professor Md. Riazul Islam | chiefeditor@nctb.gov.bd | 2233-81874 (room 401) |

The directory page does not show a postal address. A printed copy can go to the Chairman, National Curriculum and Textbook Board, Dhaka, once the address has been confirmed from an official NCTB source.

## Letter

**Subject: Request for permission to use the 2026 NCTB secondary textbooks in a university AI tutoring project (CSE 464)**

Respected Chairman,

I am `[name]`, a student of `[department]`, `[university]`, writing on behalf of a team project for the course CSE 464 (Mobile App Development), supervised by `[supervisor name, designation]`. We are building **Adhyay**, an educational mobile application that helps students in Classes 6–10 understand their NCTB textbooks. Every answer it gives is quoted from, and linked to, the exact textbook page.

We respectfully request NCTB's permission for the specific uses described below. The books state "All rights reserved by the Publisher" and "For free distribution by the Government of the People's Republic of Bangladesh". We understand that free distribution is not a licence to reuse the text, so we are asking before doing any of the following.

**1. Material concerned**

- The 2026 general-secondary textbooks for Classes 6, 7, 8 and 9–10, Bangla and English versions, exactly as published on nctb.gov.bd: 162 PDF files.
- We record each file's official download link and checksum, so its source stays traceable and unaltered.

**2. What we would like to do**

We ask about four uses separately, because each is a different kind of use. NCTB may allow some and not others, and the app enforces each one separately: a book is shown, sent for AI processing or offered for download only when the matching permission is recorded for it.

| | Use | Details |
|---|---|---|
| A | **Local processing** | Convert the scanned pages to text with offline character recognition on our project computer, check that text for recognition errors, and index it locally so the app can find the relevant page for a student's question. Nothing leaves our computer. |
| B | **Processing by a third-party AI service (OpenAI)** | Send the recognised text, in passages of about 400 words, to OpenAI's API, once to build the search index (embeddings) and then, for each question, a few passages to write an explanation grounded in them. No page images are sent. Requests come only from our server with storage switched off (`store: false`), and no student's personal data is sent. Before any use we will confirm OpenAI's current API terms on training and data retention, and we will follow any stricter condition NCTB sets. |
| C | **Display to students** | Show the cited excerpt with its page number, and the original page image from the official PDF, so students can check every answer against the book. We will not alter the text, and every quotation will name the book, class and page and credit NCTB. |
| D | **Redistribution** | Let a student download the official PDF of a book they open, or keep it on their own phone for offline reading. We would not offer the files anywhere else. |

**A pilot first.** If NCTB prefers to start small, we propose a pilot: up to three books (for example Class 8 Science, Class 6 Mathematics and Class 9–10 Chemistry, Bangla version), our team and instructor plus at most 20 test users, for the rest of the course term, followed by a short report to NCTB on how the text was used and what errors we found.

**3. Scope and access**

- The app is a **non-commercial university project**. It is not on any app store. It is used only by our team, our course instructor and a small number of test users, on private test builds.
- We will **not** charge for it, show advertisements, sell data, or redistribute the PDFs outside the app.
- Any public release, for example on an app store, would be a new use. We would write to NCTB again first and would not rely on this permission for it.

**4. Data handling and retention**

- Textbook files, extracted text and the search index are stored only on the project's computer and our private server, with access restricted to the development team.
- Our source code repository is private and holds none of this material; it is never uploaded to build or test services.
- Text sent to OpenAI under use B is sent only to answer a question or build the index, and nowhere else.
- We will delete any or all of this material promptly at NCTB's request, and at the end of the project unless NCTB permits continued use. We will confirm the deletion in writing.

**5. What we ask**

We would be grateful for NCTB's written answer on each of uses A to D (or on the pilot), together with any conditions NCTB wishes to set, such as attribution wording, limits on excerpt length, restrictions on third-party processing, or a time limit. We will follow them fully. If NCTB prefers that we use only links to the official PDFs, we will do so.

We would also welcome any guidance on NCTB's process for educational technology projects.

Thank you for your time and consideration.

Respectfully,
`[name]`
`[student ID]`, `[department]`, `[university]`
`[phone]` · `[email]`
Supervisor: `[name, designation, email]`

---

### সংক্ষিপ্ত বাংলা সারাংশ (ঐচ্ছিক, চিঠির সঙ্গে যুক্ত করা যায়)

আমরা `[বিশ্ববিদ্যালয়]`-এর CSE 464 কোর্সের একটি অবাণিজ্যিক শিক্ষার্থী প্রকল্প "অধ্যায়" তৈরি করছি। প্রকল্পটি ষষ্ঠ থেকে দশম শ্রেণির শিক্ষার্থীদের এনসিটিবির পাঠ্যবই বুঝতে সাহায্য করে, এবং প্রতিটি উত্তর বইয়ের নির্দিষ্ট পৃষ্ঠার উদ্ধৃতিসহ দেখায়।

এনসিটিবির ওয়েবসাইটে প্রকাশিত ২০২৬ সালের মাধ্যমিক পাঠ্যবইগুলো (১৬২টি ফাইল) নিচের কাজে ব্যবহারের জন্য আমরা লিখিত অনুমতি চাই:

- (ক) আমাদের কম্পিউটারে স্থানীয়ভাবে লেখা শনাক্তকরণ ও সূচি তৈরি;
- (খ) সূচি তৈরি ও প্রশ্নের উত্তর লেখার জন্য লেখার অংশ OpenAI-এর সেবায় পাঠানো (পৃষ্ঠার ছবি নয়);
- (গ) শিক্ষার্থীদের অ্যাপে উদ্ধৃতি ও মূল পৃষ্ঠা দেখানো;
- (ঘ) শিক্ষার্থীর ফোনে মূল PDF নামানো বা অফলাইনে রাখা।

চাইলে প্রথমে তিনটি বই ও সর্বোচ্চ ২০ জন পরীক্ষক নিয়ে একটি পরীক্ষামূলক অনুমতিও দেওয়া যায়।

অ্যাপটি কোনো অ্যাপ স্টোরে নেই, কেবল দল, শিক্ষক ও অল্প কয়েকজন পরীক্ষক ব্যবহার করেন। এনসিটিবি যে শর্ত দেবে, আমরা তা মেনে চলব। অনুরোধ পেলেই সব উপাদান মুছে ফেলব।

## Before sending (owner checklist)

- [ ] Fill in the placeholders.
- [ ] The supervisor reads it.
- [ ] Contacts re-checked on nctb.gov.bd.
- [ ] Confirm OpenAI's current API data-use terms, and that `store: false` stays set.
- [ ] Confirm the app's actual distribution (private test builds only).
- [ ] Keep a copy of the sent letter and any reply in the project records.
- [ ] When a reply arrives, record each granted use for each book with `python -m services.ingestion.review authorize` (it requires the reviewer's name and written evidence, and keeps an audit row). Until then every NCTB book stays `pending` for all four uses.
