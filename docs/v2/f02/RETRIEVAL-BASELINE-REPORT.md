# F-02 retrieval baseline

The unchanged F-01 retriever from `5b8cc6ca65aaae26434edfe075b603ebcc611516` ran before any F-02 retrieval changes. PostgreSQL held only the two authorized self-authored 29-page books. Qdrant used a disposable in-memory collection. The current hash/BM25/RRF retriever and a BM25-only control saw the same 120 development and calibration queries. The frozen 60 were reserved for the final paired comparison.

| Method | R@1 | R@5 | R@10 | P@5 | MRR | nDCG@10 | Negative rejection | Useful excerpts | False refusal | p95 retrieval |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| F-01 hybrid | 96.2% | 100% | 100% | 21.5% | 1.000 | 1.000 | 61.9% | 7.7% | 42.3% | 18.04 ms |
| BM25 only, raw tokens | 62.8% | 66.7% | 66.7% | 14.4% | 0.658 | 0.660 | 42.9% | 3.8% | 33.3% | 3.47 ms |

Both produced exact verified citations on the excerpts they returned. A high recall result means the reference pages were present in the ranked shortlist. The learner-visible proxy requires all expected pages and no unrelated page. It keeps over-retrieval and false refusals visible. BM25 alone applies no separate admission check. The evaluation compares locally generated exact excerpts, with no live answer-model or semantic-judge calls.

| Diagnostic | Baseline observation |
| --- | --- |
| Sky color | English served pages 1, 12, 18 and 9. Bangla served 18, 1, 12 and 24. Both included the unrelated water-cycle page 1. Banglish routed candidates but correctly withheld excerpts. |
| Paraphrases | Grounded evidence was ranked in the top five for all 15 positive paraphrases. 8 were refused and none returned an exact, complete set with no unrelated excerpt. |
| Bangla synonym/word forms | Bangla declined 9 of 26 answerable queries despite top-five completeness. For example, the rectangle perimeter paraphrase ranked page 28 first and was refused. |
| Banglish spelling and topic | The transliterated lever question ranked page 4 first but abstained. Banglish refused 22/26 answerable examples overall. |
| Scope and chapter | All six wrong-chapter and six wrong-page negatives abstained. Cross-topic false positives are a within-scope relevance problem too. |
| Incorrect premises and overlapping words | Eight of 12 false-premise questions received excerpts. This is different from the verifier asserting a false proposition. |
| Multi-passage reasoning | All six queries found their relevant pages in the shortlist. Three were refused, and none satisfied the complete-unmixed excerpt proxy. |
| Scientific and mathematical wording | R@5 was 100% on the 18 numeric examples, but seven were refused. Terminology questions had three refusals in 12. |

Splits and expected pages were authored for F-02. The high recall ceiling reflects the small and curated corpus. These measurements establish retrieval, admission and excerpt-selection failures. They cannot identify live generation or semantic-verification errors. The historic R5 case results remain distinct.
