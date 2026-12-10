"""Optional local multilingual cross-encoder for reranking and answerability (F-02).

Scores (question, passage) pairs with a pinned, locally installed `BAAI/bge-reranker-v2-m3`
snapshot. No download, no remote code, no external transmission: the passages are authorized
source spans already in this process.
"""

import re
from collections.abc import Sequence
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class RerankerSpec:
    model: str
    revision: str
    max_length: int


class LocalCrossEncoder:
    model = "BAAI/bge-reranker-v2-m3"
    max_length = 384  # a textbook page block fits; longer pairs are truncated, never split
    # Requests that arrive while the model is busy are scored together in the next pass, up
    # to this many pairs. An idle model starts at once, so a lone learner never waits.
    max_batch_pairs = 48
    # Padding, not pass size, sets the cost: every pair in a forward pass is padded to the
    # longest. Library pairs run 37 to 384 tokens (median 104), so a pass is sorted by length
    # and run in sub-passes of this many: 21 ms a pair against 44-70 ms unsorted at 6-96
    # (R-02, Apple GPU, real textbook passages). Scores are unchanged: padding is masked.
    sub_pass = 12

    def __init__(self, path: Path, device: str = "auto"):
        if (
            not re.fullmatch(r"[a-f0-9]{40}", path.name)
            or not (path / "model.safetensors").is_file()
        ):
            raise ValueError("Use a pinned, locally installed reranker safetensors snapshot")
        self.path, self.device = path, device  # "auto": Apple GPU when present, else CPU
        self.spec = RerankerSpec(self.model, path.name, self.max_length)
        self._model = self._tokenizer = None
        from services.api.multilingual_index import PassBatcher

        self._batch = PassBatcher(
            lambda pairs: self._run_pairs([q for q, _ in pairs], [p for _, p in pairs]),
            cap=self.max_batch_pairs,
        )

    def _load(self):
        import torch

        if self.device == "auto":
            self.device = "mps" if torch.backends.mps.is_available() else "cpu"
        # Apple GPU: float16 (N-01B: scores within 2.9e-4 of float32 over 240 pairs, no pair
        # crossing the 0.3 floor, development R@1 unchanged; about 13% faster). CPU: float32.
        dtype = torch.float16 if self.device == "mps" else torch.float32
        from transformers import AutoModelForSequenceClassification, AutoTokenizer

        self._tokenizer = AutoTokenizer.from_pretrained(
            self.path, local_files_only=True, trust_remote_code=False
        )
        self._model = (
            AutoModelForSequenceClassification.from_pretrained(
                self.path,
                local_files_only=True,
                trust_remote_code=False,
                use_safetensors=True,
                dtype=dtype,
            )
            .eval()
            .to(self.device)
        )

    def _run(self, query: str, passages: Sequence[str]) -> list[float]:
        return self._run_pairs([query] * len(passages), list(passages))

    def _run_pairs(self, queries: list[str], passages: list[str]) -> list[float]:
        import torch

        from services.api.multilingual_index import GPU, on_gpu

        if self._model is None:
            with GPU:
                self._load()
        encoded = self._tokenizer(
            queries, passages, truncation=True, max_length=self.max_length
        )  # unpadded
        rows = [dict(zip(encoded, values)) for values in zip(*encoded.values())]
        order = sorted(range(len(rows)), key=lambda i: len(rows[i]["input_ids"]))
        scores = [0.0] * len(rows)
        with on_gpu(self.device), torch.inference_mode():
            for start in range(0, len(order), self.sub_pass):
                chunk = order[start : start + self.sub_pass]
                batch = self._tokenizer.pad([rows[i] for i in chunk], return_tensors="pt")
                logits = self._model(**batch.to(self.device)).logits.view(-1).float()
                for i, s in zip(chunk, torch.sigmoid(logits).tolist()):
                    scores[i] = s
        return scores

    async def score(self, query: str, passages: Sequence[str]) -> list[float]:
        if not passages:
            return []
        return await self._batch([(query, p) for p in passages])
