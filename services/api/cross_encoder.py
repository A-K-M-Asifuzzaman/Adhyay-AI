"""Optional local multilingual cross-encoder for reranking and answerability (F-02).

Scores (question, passage) pairs with a pinned, locally installed `BAAI/bge-reranker-v2-m3`
snapshot. No download, no remote code, no external transmission: the passages are authorized
source spans already in this process.
"""

import asyncio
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

    def __init__(self, path: Path, device: str = "auto"):
        if (
            not re.fullmatch(r"[a-f0-9]{40}", path.name)
            or not (path / "model.safetensors").is_file()
        ):
            raise ValueError("Use a pinned, locally installed reranker safetensors snapshot")
        self.path, self.device = path, device  # "auto": Apple GPU when present, else CPU
        self.spec = RerankerSpec(self.model, path.name, self.max_length)
        self._model = self._tokenizer = None
        self._lock = asyncio.Lock()

    def _load(self):
        import torch

        if self.device == "auto":
            # Same weights and float32 scores as on CPU (measured identical), about 3x faster.
            self.device = "mps" if torch.backends.mps.is_available() else "cpu"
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
                dtype=torch.float32,
            )
            .eval()
            .to(self.device)
        )

    def _run(self, query: str, passages: Sequence[str]) -> list[float]:
        import torch

        if self._model is None:
            self._load()
        with torch.inference_mode():
            batch = self._tokenizer(
                [query] * len(passages),
                list(passages),
                padding=True,
                truncation=True,
                max_length=self.max_length,
                return_tensors="pt",
            ).to(self.device)
            return torch.sigmoid(self._model(**batch).logits.view(-1).float()).tolist()

    async def score(self, query: str, passages: Sequence[str]) -> list[float]:
        if not passages:
            return []
        # One model instance per process: serialize inference, and let a cancelled caller's
        # work finish instead of leaving the model mid-batch.
        async with self._lock:
            work = asyncio.create_task(asyncio.to_thread(self._run, query, passages))
            try:
                return await asyncio.shield(work)
            except asyncio.CancelledError:
                await work
                raise
