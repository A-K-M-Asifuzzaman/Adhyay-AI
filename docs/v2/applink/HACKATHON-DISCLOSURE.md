# AppQuest 2.0 disclosure (draft for the team to confirm)

**The rules this answers** ([AppQuest 2.0 page](https://dev.applink.com.bd/appquest2.0), read 10 December 2026):
- "Build during the hackathon. Declare any code, ideas or assets created earlier."
- Open-source libraries, third-party services and AI tools are allowed if licences are respected and their use is disclosed.
- The entry must have a working integration with at least one AppLink API.
- Test data only.

## Work created before the hackathon (declared)

Adhyay AI began as a university course project (CSE 464, East Delta University). Its repository history starts on **14 October 2026**. The build phase opened on 19 November, and **42 commits** predate it.

| Created before 19 Nov 2026 |
|---|
| The textbook reader with verified original pages, a deterministic tutor that answers with exact book citations, server-graded practice and learning progress, offline reading, on-device question photos, Firebase sign-in, the FastAPI/PostgreSQL backend and its API contract, and the Flutter app shell and design system. An earlier prototype codebase, kept as a separate backup repository, also predates the hackathon. |

| Created during the hackathon period (19 Nov – 14 Dec 2026) |
|---|
| The OpenAI-backed AI Teacher with claim verification; independent QA and academic release engineering (RC1 to RC3); V2 multilingual retrieval and evaluation; the maths solver; photo OCR; voice; the assessment engine; the learner model, adaptive practice and planner; notes and flashcards; official-NCTB links |
| **All AppLink work (H-01, from 10 Dec 2026):** the SMS/USSD learning engine, callbacks, provider client, phone linking, the Adhyay Connect screen, deployment configuration and these documents |

The exact boundary is in the Git history (`git log --since=2026-11-19`).

## AI-assisted development (declared)

- Code, tests and documents in this repository were written with AI coding assistants: **Claude Code** (Anthropic) and **Codex** (OpenAI). The project owner directed, reviewed and committed the work.
- AppLink's official coding-agent skill was **read as reference** for the provider contract. It is not included in the repository, because its licence forbids redistribution.
- The product calls the OpenAI API only in owner-approved, bounded evaluation experiments. The AppLink service uses **no paid AI**: SMS and USSD answers come from the question bank, the safe maths solver and the book's own sentences.

## Open-source and third-party components

- **Backend:** FastAPI, SQLAlchemy, Alembic, Pydantic, httpx, PostgreSQL, Tesseract, SymPy.
- **Local AI models:** Qwen3-Embedding, bge-reranker, mDeBERTa NLI.
- **App:** Flutter with Riverpod, go_router, dio, speech_to_text, flutter_tts, url_launcher and Firebase Auth.

Each is used under its own licence. Pinned versions are in `uv.lock` and `pubspec.lock`.

## Content and data

- **Content:** SMS and USSD send only Adhyay's **self-authored demonstration books** and their question bank. No NCTB text is sent to AppLink.
- **Testing:** only the team's whitelisted numbers and documentation example numbers. No real subscriber data.

## Open eligibility points for the team

- **Team composition:** 2–4 members, and the track's eligibility (same university for Track A) must match the registered team.
- **AppLink integration:** the integration must be **working with a live AppLink API** to be eligible for prizes. As of 10 December the integration is built and tested locally, but the AppLink application is not yet created or approved (see [PROVIDER-TEST-EVIDENCE.md](PROVIDER-TEST-EVIDENCE.md)).
- **Pre-existing work:** whether the judges accept substantial pre-existing work, once declared, is their decision. This document declares it fully.
