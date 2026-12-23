# 00 Executive vision

## The problem

Students in Classes 6 to 10 in Bangladesh study from National Curriculum and Textbook Board (NCTB) books, and their examinations follow those books. When a page does not make sense, many students have nobody at home who can help. General chatbots answer from everything they were trained on. They can contradict the book, invent a page number or state a wrong fact confidently, and a thirteen-year-old cannot tell. Students also write the way they speak: Bangla, English, and Bangla typed in Latin letters (Banglish), often mixed in one sentence.

Teachers have the opposite problem. They see a class of fifty and cannot tell which concept each student is stuck on until the examination.

## The product

Adhyay AI 3.0 is a web platform in which:

- a **student** reads their own textbook, asks a question in Bangla, English or Banglish, and gets an explanation that shows the exact printed page and sentence it came from, or an honest "your book does not cover this";
- the student **practises** with questions graded on the server, sees which concepts need work, and follows a study plan built from their own answers;
- a **teacher** sees, for the students they are authorised to see, which concepts the class has and has not mastered, which misconceptions recur, and what to assign next;
- an **administrator** manages curricula, textbook editions, content review, users and the health and quality of the AI.

It runs in the browser on a desktop, a tablet or an inexpensive Android phone, in Bangla and English.

## What makes it different

The differentiator is **evidence**, not the model. Three properties hold in the current code ([audit](01-EXISTING-SYSTEM-AUDIT.md)) and must hold in every later phase:

1. **Every textbook claim is traceable.** An answer cites an exact revision, printed page and quoted span. The quote is checked character for character against the stored page before it is shown. In the last recorded evaluation every displayed citation passed that check (132 of 132 held-out, 52 of 52 unseen [R]).
2. **The system says when it does not know.** When retrieval finds no adequate passage the model is not called and the student is told what was searched. Abstention recall was 14 of 15 held-out and 10 of 10 unseen [R].
3. **Rights are enforced in code.** A book is used only for what a recorded grant allows, per exact file hash. No NCTB book holds a grant today, and the software refuses accordingly.

These are also the limits of the current system. Correct answers were 168 of 230 held-out and 113 of 150 unseen items [R]. Answers from official books take 20 to 38 seconds on the test phone [R]. Scanned maths pages are rarely read correctly. The roadmap treats these as the problems to solve, not as footnotes. Sources: [`docs/v2/flagship/FINAL-EVAL.md`](../v2/flagship/FINAL-EVAL.md), [`docs/v2/flagship/ANDROID-ACCEPTANCE.md`](../v2/flagship/ANDROID-ACCEPTANCE.md).

## Principles

| Principle | What it rules out |
|---|---|
| The textbook is the authority | Unsourced claims presented as the book's; fabricated citations or page numbers |
| Verified before shown | Streaming raw model text that has not passed claim checks |
| Honest uncertainty | Mastery percentages that look precise but come from uncalibrated models; accuracy claims without denominators |
| Least data | Collecting a learner's data that no feature uses; sending book text or student text to a provider without a recorded basis |
| Reuse before rebuild | Replacing working, tested backend components to make the stack look newer |
| Boring infrastructure | Microservices, Kubernetes, message brokers or new languages without a measured need |
| Accessible by default | Interfaces that need a mouse, perfect vision or fast internet |

## What success looks like

Success is defined by the acceptance criteria in [18](18-ACCEPTANCE-CRITERIA.md). At product level, Adhyay AI 3.0 is ready for a supervised school pilot when:

- a student can sign in on a mid-range Android phone browser, open an authorised book, ask a question in any of the three language forms and receive a verified, cited answer within the agreed latency budget;
- a teacher can see only their own consented cohort and act on concept-level evidence;
- independent reviewers have checked answer quality on a frozen, teacher-reviewed evaluation set that the team never tuned on;
- the content permissions for every served book are recorded, and the privacy and safeguarding requirements in [11](11-SECURITY-PRIVACY-THREAT-MODEL.md) have been reviewed by qualified people.

## What this is not

- It is not a replacement for teachers or for the textbook. It sends students back to the page.
- It is not a general chatbot. Off-book questions get general guidance at most, labelled as such, or a refusal.
- It is not ready for public launch at the end of the roadmap's engineering phases. Public launch also needs content rights, legal and safeguarding review, and a funded operating model. Those are owner decisions listed in the [closure document](PHASE-W00-CLOSURE.md).
