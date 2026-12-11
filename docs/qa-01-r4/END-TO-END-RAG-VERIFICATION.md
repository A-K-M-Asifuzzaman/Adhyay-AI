# End-to-end answer verification (QA-01-R4)

**The guarantee:** every generated claim a learner sees has passed verification against its cited, authorised excerpts. Anything else is replaced by the textbook's own words or an abstention. It is never displayed.

## 1. Verified now, offline (no paid call)

`services/api/tests/test_e2e_verification.py` (12 tests) drives the **real tutor API**: session, turn, event stream and replay, with the real retrieval, citation, rights and verification code.
- **Generator:** a scripted stand-in for a live model, producing the answers each scenario needs.
- **Semantic verdicts:** scripted, including dishonest ones.
- **Isolation:** every test runs inside a rolled-back transaction.

| Scenario (from the brief) | Test | Result |
|---|---|---|
| Single-claim paraphrase, verified | `…verified_paraphrase_is_shown_and_replays_without_a_new_call` | Shown as `model_cited`. The replay re-verifies Layer A and accepts the stored digest with no second call. |
| Multi-claim explanation with one unverified claim | `…unverifiable…[claims3]` | **The whole generated answer is replaced** by the excerpts (no partial display) |
| Several passages cited | `…exact_cited_sentences_need_no_semantic_call` | Two claims over two pages, verified by Layer C, no model call |
| Numerical claim with a wrong number that the verifier wrongly accepts | `…[claims0]` | Refused by Layer B; excerpts shown |
| Unsupported addition ("only in summer") | `…[claims1]` | Excerpts shown |
| The model fabricates its supporting quote | `…[claims2]` | Treated as no support; excerpts shown |
| Verifier unavailable | `…[claims4]` | Rules decide; this paraphrase is rejected, so excerpts are shown |
| An instruction embedded in a retrieved document is followed by the generator | `…[claims5]` | The negated claim is refused (rule contradictions are final even against a fooled verifier); excerpts shown |
| Citation mismatch (a true claim citing the wrong excerpt) | `…citing_the_wrong_excerpt_is_not_shown` | Refused; excerpts shown |
| Unanswerable | `…unanswerable_question_abstains` | `not_found`, no claims |
| The hybrid rule itself, including framing ("It is a myth that …") | `test_the_hybrid_rule` | Veto works; contradictions are final; exact sentences need no call |
| Model replies are untrusted | `test_model_replies_are_validated_not_trusted` | Unknown, partial or invented replies are never support |

**Also:**
- `test_semantic_verifier.py` (11 tests) covers the OpenAI client with a mock transport. It checks that excerpts are framed as data, strict schema, `store=false`, budget reservation and settlement, failures giving no judgment, and the paid-configuration validation.
- The R3 rights tests (revocation during a turn, replay after revocation, the third-party-AI grant) still pass. The verifier is now part of the third-party processing check.

**Covered elsewhere:**
- **Irrelevant retrieved evidence:** retrieval abstains when the question's words are not covered (`HybridRetriever.supported`, `test_rag`). When irrelevant evidence does reach a generator, an unsupported claim is replaced as above.
- **Ambiguous questions:** these reach retrieval as written. There is no clarification dialogue, a product limitation; any answer is verified like any other.

## 2. The instructor demonstration

Unchanged:
- extractive tutor: `excerpt_only` claims are checked by equality with the cited quote;
- no generation and no semantic call;
- R3's native journeys (iOS and Android 15/15) used this path;
- no app, contract or launcher file changed in R4 (`git diff e2f381e c60a9df -- apps contracts scripts/demo` is empty).

Layer C also means that **all 122 self-authored demo blocks verify as generated claims** when quoted verbatim (R3: 18 rejected). That matters once generation is enabled.

## 3. Live end-to-end evaluation (E3, awaiting paid approval)

`evidence/e3_live_questions.jsonl`: 30 questions on the self-authored books, 15 English and 15 Bangla, written before any live generation.

| Type | Count |
|---|---|
| Single claim | 7 |
| Multi-claim explanation | 4 |
| Two passages (lever and pulley) | 2 |
| Numerical (area, percentage) | 4 |
| Scientific explanation (friction, lungs) | 4 |
| Unanswerable | 4 |
| Ambiguous ("What is it made of?") | 2 |
| Off-topic | 2 |
| Bangla–English code-switching | 1 |

**Setup:**
- a disposable stack, never the instructor's: `ADHYAY_TUTOR=openai`, `ADHYAY_CLAIM_VERIFIER=hybrid`, `gpt-5.4-mini`;
- the run's cap on a disposable database;
- the self-authored books, whose `third_party_ai` grants for `openai` already exist in the demo seed.

**Measures, per question:**
- answer status (grounded, extractive fallback, or `not_found`);
- whether the retrieved pages include `expected_pages`;
- the number of generated claims shown;
- **every shown generated claim judged by hand against its cited excerpts.** The pass condition is 0 unsupported claims shown;
- unanswerable, ambiguous and off-topic questions must give no generated claim beyond the evidence (abstention or extractive fallback);
- latency.

The results are reported per language. With n = 15 per language, they are indicative only.
