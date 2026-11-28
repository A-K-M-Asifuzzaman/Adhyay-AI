# NCTB permission letter: version for supervisor review and signature

> **NOT SENT.** It goes out only after the owner approves it, the placeholders are filled in, and the supervisor has reviewed and signed it. The working draft with its evidence is `docs/rag/NCTB-PERMISSION-REQUEST.md`; this is the same request, laid out for signature, with a reply form so NCTB can answer each use separately.

## Before it is sent

**Placeholders to fill in** (each appears in brackets in the letter):

| Placeholder | Where | Filled by |
|---|---|---|
| `[date]` | top of the letter | owner, on the day of sending |
| `[student name]` | opening and signature | owner |
| `[student ID]` | signature | owner |
| `[department]` | opening and signature | owner |
| `[university]` | opening, signature, endorsement | owner |
| `[student phone]`, `[student email]` | signature | owner |
| `[supervisor name]`, `[supervisor designation]`, `[supervisor email]` | opening and endorsement | supervisor |
| `[team members]` | opening (optional) | owner |

**Addresses.** Read from NCTB's official officers directory, https://nctb.gov.bd/pages/officers, on 2026-11-28. Confirm them again on the day of sending.

| | Name and post | Email | Office phone |
|---|---|---|---|
| **To** | Professor Mohammad Fakhrul Mawla, Chairman | chairman@nctb.gov.bd | 2233-85432 (room 501) |
| **Cc** | Professor Mohammad Abu Naser Tuku, Member (Textbook) | membertext@nctb.gov.bd | 2233-80805 (room 301) |
| **Cc (optional)** | Professor Md. Riazul Islam, Chief Editor (acting) | chiefeditor@nctb.gov.bd | 2233-81874 (room 401) |

The directory does not show a postal address. For a printed copy, take the address from an official NCTB source.

**Checklist**

- [ ] Owner approves sending.
- [ ] Placeholders filled in.
- [ ] Supervisor has read it and signed the endorsement.
- [ ] Contacts re-checked on nctb.gov.bd on the day of sending.
- [ ] OpenAI's current API data-use and retention terms re-read, and the letter still describes them correctly.
- [ ] A copy of what was sent, and every reply, kept in the project records (outside Git if it contains personal data).

---

[date]

To
The Chairman
National Curriculum and Textbook Board (NCTB)
Dhaka

Cc: Member (Textbook), NCTB

**Subject: Request for permission to use the 2026 NCTB secondary textbooks in a university AI tutoring project**

Respected Chairman,

I am [student name], a student of [department], [university]. I am writing on behalf of a team project for the course CSE 464 (Mobile App Development), supervised by [supervisor name], [supervisor designation]. [team members]

We are building **Adhyay**, a non-commercial educational mobile application that helps students in Classes 6–10 understand their NCTB textbooks. Every answer it gives quotes, and links to, the exact page of the textbook it comes from.

The books state "All rights reserved by the Publisher" and "For free distribution by the Government of the People's Republic of Bangladesh". We understand that free distribution is not a licence to reuse the text, so we are asking before any of the uses below.

**1. Material**

The 2026 general-secondary textbooks for Classes 6, 7, 8 and 9–10, Bangla and English versions, exactly as published on nctb.gov.bd: 162 PDF files. We record each file's official link and checksum, so its source stays traceable and unaltered.

**2. Four uses, asked about separately**

NCTB may allow some uses and not others. Our app enforces each one separately for each book: a book is processed, sent for AI processing, shown or offered for download only when the matching permission is recorded for it.

| | Use | What it involves |
|---|---|---|
| A | **Local processing** | Converting the scanned pages to text with offline character recognition on our project computer, checking that text for errors with human reviewers, and indexing it locally so the app can find the right page for a question. Nothing leaves our computer. |
| B | **Processing by a third-party AI service (OpenAI)** | Sending the recognised text, in passages of about 400 words, to OpenAI's API, once to build a search index and then a few passages per question to write an explanation based only on them. No page images and no personal data of students are sent. Requests are made only from our server, with storage switched off. Before any use we will confirm OpenAI's current terms on training and data retention, and we will follow any stricter condition NCTB sets. |
| C | **Display to students** | Showing the cited passage with its page number, and the original page image, so that students can check every answer against the book. We will not alter the text, and every quotation will name the book, class and page and credit NCTB. |
| D | **Redistribution** | Letting a student download the official PDF of a book they open, or keep it on their own phone for offline reading. We would not offer the files anywhere else. |

**3. A pilot first, if NCTB prefers**

We would be equally grateful for permission for a limited pilot: three books (Class 8 Science, Class 6 Mathematics and Class 9–10 Chemistry, Bangla version), used only by our team, our supervisor and at most 20 test users, until the end of the course term. Afterwards we would send NCTB a short report on how the text was used and what recognition errors our reviewers found and corrected.

**4. Scope, data handling and deletion**

- The app is not commercial, not on any app store, and used only on private test builds.
- We will not charge for it, show advertisements, sell data or redistribute the PDFs outside the app.
- Textbook files, recognised text and the search index stay on the project computer and our private server, accessible only to the development team. Our source code repository is private and contains none of this material.
- On NCTB's request, and at the end of the project unless NCTB permits continued use, we will delete all of this material, including the search index, and confirm the deletion in writing.
- Any public release, for example on an app store, would be a new use. We would write to NCTB again first.

**5. Our request**

We would be grateful for NCTB's written answer on each of uses A to D, or on the pilot, with any conditions NCTB wishes to set: for example attribution wording, limits on excerpt length, restrictions on third-party processing, or a time limit. We will follow them fully. If NCTB prefers that we only link to the official PDFs, we will do so. A one-page reply form is attached for convenience.

Thank you for your time and consideration.

Respectfully,

&nbsp;

______________________________
[student name]
[student ID], [department], [university]
[student phone] · [student email]

**Endorsement by the supervisor**

I have read this request and confirm that it describes the project and its intended use accurately.

&nbsp;

______________________________
[supervisor name], [supervisor designation]
[department], [university] · [supervisor email]
Date: ______________

---

### Reply form (optional)

**Adhyay project: NCTB 2026 secondary textbooks**

Please mark each use separately. A use left blank will be treated as not permitted.

| Use | Permitted | Not permitted | From (date) | Until (date) |
|---|---|---|---|---|
| A. Local processing on the project computer | ☐ | ☐ | | |
| B. Processing by OpenAI's API (text only) | ☐ | ☐ | | |
| C. Showing excerpts to students in the app | ☐ | ☐ | | |
| D. PDF download or offline copies on students' phones | ☐ | ☐ | | |

**Books covered:** ☐ all 162 files  ☐ only the three pilot books  ☐ these books: ______________

**Who may use the app with this material (for C and D):** ☐ the project team only  ☐ the team and at most 20 test users  ☐ any student

**Conditions for C (excerpts):**
- Longest excerpt shown at a time, in characters or words (blank = no limit): ________
- May whole pages (text and page image) be shown? ☐ yes  ☐ no, excerpts only
- Attribution wording to show with every excerpt: ______________________________

**Conditions for B (AI processing):** services permitted: ☐ OpenAI only  ☐ other: ______________

**Conditions for D (redistribution):** ☐ offline reading inside the app only  ☐ full PDF download also permitted

**Other conditions or restrictions:** ______________________________

Name, post and signature: ______________________________   Date: ____________

---

### সংক্ষিপ্ত বাংলা সারাংশ

আমরা [বিশ্ববিদ্যালয়]-এর CSE 464 কোর্সের একটি অবাণিজ্যিক শিক্ষার্থী প্রকল্প "অধ্যায়" তৈরি করছি। প্রকল্পটি ষষ্ঠ থেকে দশম শ্রেণির শিক্ষার্থীদের এনসিটিবির পাঠ্যবই বুঝতে সাহায্য করে, এবং প্রতিটি উত্তর বইয়ের নির্দিষ্ট পৃষ্ঠার উদ্ধৃতিসহ দেখায়।

এনসিটিবির ওয়েবসাইটে প্রকাশিত ২০২৬ সালের মাধ্যমিক পাঠ্যবইগুলো (১৬২টি ফাইল) নিচের চারটি কাজের প্রতিটির জন্য আলাদাভাবে লিখিত অনুমতি চাই:

- (ক) আমাদের কম্পিউটারে স্থানীয়ভাবে লেখা শনাক্তকরণ, মানুষের মাধ্যমে যাচাই ও সূচি তৈরি;
- (খ) সূচি তৈরি ও প্রশ্নের উত্তর লেখার জন্য লেখার অংশ OpenAI-এর সেবায় পাঠানো (পৃষ্ঠার ছবি বা শিক্ষার্থীর ব্যক্তিগত তথ্য নয়);
- (গ) শিক্ষার্থীদের অ্যাপে উদ্ধৃতি ও মূল পৃষ্ঠা দেখানো;
- (ঘ) শিক্ষার্থীর ফোনে মূল PDF নামানো বা অফলাইনে রাখা।

চাইলে প্রথমে তিনটি বই ও সর্বোচ্চ ২০ জন পরীক্ষক নিয়ে একটি পরীক্ষামূলক অনুমতিও দেওয়া যায়। অ্যাপটি কোনো অ্যাপ স্টোরে নেই। এনসিটিবি যে শর্ত দেবে, আমরা তা মেনে চলব, এবং অনুরোধ পেলে সব উপাদান মুছে লিখিতভাবে নিশ্চিত করব।
