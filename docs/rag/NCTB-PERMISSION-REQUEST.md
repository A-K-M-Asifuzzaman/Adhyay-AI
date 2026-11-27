# Permission request to NCTB: draft

> **DRAFT. NOT SENT.** It goes out only after the owner approves it and fills in the placeholders in `[brackets]`. Instructor consent does not replace NCTB's copyright authorization; this letter asks the rights holder directly.

## Who to address

These contacts were taken from NCTB's official officers directory, https://nctb.gov.bd/pages/officers, retrieved 2026-11-28. Confirm them again before sending.

| Role | Name | Official email | Office phone |
|---|---|---|---|
| **To:** Chairman (চেয়ারম্যান) | Professor Mohammad Fakhrul Mawla | chairman@nctb.gov.bd | 2233-85432 (room 501) |
| **Cc:** Member (Textbook) wing (সদস্য, পাঠ্যপুস্তক) | Professor Mohammad Abu Naser Tuku | membertext@nctb.gov.bd | 2233-80805 (room 301) |
| Possible Cc: Chief Editor, Education and Editing Branch (acting) | Professor Md. Riazul Islam | chiefeditor@nctb.gov.bd | 2233-81874 |

A printed copy can also go by post to the Chairman, National Curriculum and Textbook Board, Dhaka. Confirm the postal address on nctb.gov.bd before sending.

## Letter

**Subject: Request for permission to use the 2026 NCTB secondary textbooks in a university AI tutoring project (CSE 464)**

Respected Chairman,

I am `[name]`, a student of `[department]`, `[university]`, writing on behalf of a team project for the course CSE 464 (Mobile App Development), supervised by `[supervisor name, designation]`. We are building **Adhyay**, an educational mobile application that helps students in Classes 6–10 understand their NCTB textbooks. Every answer it gives is quoted from, and linked to, the exact textbook page.

We respectfully request NCTB's permission for the specific uses described below. The books state "All rights reserved by the Publisher" and "For free distribution by the Government of the People's Republic of Bangladesh". We understand that free distribution is not a licence to reuse the text, so we are asking before doing any of the following.

**1. Material concerned**

- The 2026 general-secondary textbooks for Classes 6, 7, 8 and 9–10, Bangla and English versions, exactly as published on nctb.gov.bd: 162 PDF files.
- We record each file's official download link and checksum, so its source stays traceable and unaltered.

**2. What we would like to do**

| | Use | Details |
|---|---|---|
| a | **Local processing** | Convert the scanned pages to text with offline character recognition on our project computer, and index that text so the app can find the relevant page for a student's question. |
| b | **AI processing by a third party** | Send short excerpts (a few paragraphs per question, never whole books) to OpenAI's API to produce the search index and to write an explanation grounded in those excerpts. Each request is made from our server with data storage switched off (`store: false`); OpenAI's API terms say it does not train on such data by default, which we will confirm before any use. No student's personal data is sent. |
| c | **Display in the app** | Show the cited excerpt with the page number, and the original page image from the official PDF, so students can check every answer against the book. We will not alter the text, and every quotation will name the book, class and page and credit NCTB. |
| d | **Offline reading** | Let a student who opens a book keep a copy of that official PDF on their own phone for offline reading. |

**3. Scope and access**

- The app is a **non-commercial university project**. It is not on any app store. It is used only by our team, our course instructor and a small number of test users, on private test builds.
- We will **not** charge for it, show advertisements, sell data, or redistribute the PDFs outside the app.
- If NCTB later permits wider public use, we will ask again before any public release.

**4. Data handling and retention**

- Textbook files, extracted text and the search index are stored only on the project's computer and our private server, with access restricted to the development team.
- We will delete any or all of this material promptly at NCTB's request, and at the end of the project unless NCTB permits continued use.

**5. What we ask**

We would be grateful for NCTB's written answer on each of uses (a) to (d), together with any conditions NCTB wishes to set, such as attribution wording, limits on excerpt length, restrictions on third-party processing, or a time limit. We will follow them fully. If NCTB prefers that we use only links to the official PDFs, we will do so.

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

- স্থানীয়ভাবে লেখা শনাক্তকরণ ও সূচি তৈরি;
- প্রশ্নের উত্তর তৈরির জন্য ছোট অংশ OpenAI-এর সেবায় পাঠানো;
- অ্যাপে উদ্ধৃতি ও মূল পৃষ্ঠা দেখানো;
- অফলাইনে পড়ার সুবিধা।

অ্যাপটি কোনো অ্যাপ স্টোরে নেই, কেবল দল, শিক্ষক ও অল্প কয়েকজন পরীক্ষক ব্যবহার করেন। এনসিটিবি যে শর্ত দেবে, আমরা তা মেনে চলব। অনুরোধ পেলেই সব উপাদান মুছে ফেলব।

## Before sending (owner checklist)

- [ ] Fill in the placeholders.
- [ ] The supervisor reads it.
- [ ] Contacts re-checked on nctb.gov.bd.
- [ ] Confirm OpenAI's current API data-use terms, and that `store: false` stays set.
- [ ] Confirm the app's actual distribution (private test builds only).
- [ ] Keep a copy of the sent letter and any reply in the project records.
