"""Optional local multilingual entailment (NLI) check for question premises (F-02).

A pinned, locally installed `MoritzLaurer/mDeBERTa-v3-base-xnli-multilingual-nli-2mil7`
snapshot (MIT; trained on 26 languages including Bangla) judges whether an authorized
textbook passage contradicts the statement a question takes for granted. Safetensors only,
no remote code, nothing leaves the process.
"""

import asyncio
import re
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Judgement:
    entailment: float
    neutral: float
    contradiction: float


class LocalEntailment:
    model = "MoritzLaurer/mDeBERTa-v3-base-xnli-multilingual-nli-2mil7"
    max_length = 384

    def __init__(self, path: Path, device: str = "auto"):
        if (
            not re.fullmatch(r"[a-f0-9]{40}", path.name)
            or not (path / "model.safetensors").is_file()
        ):
            raise ValueError("Use a pinned, locally installed NLI safetensors snapshot")
        self.path, self.device = path, device
        self.revision = path.name
        self._model = self._tokenizer = self._labels = None
        self._lock = asyncio.Lock()

    def _load(self):
        import torch
        from transformers import AutoModelForSequenceClassification, AutoTokenizer

        if self.device == "auto":
            self.device = "mps" if torch.backends.mps.is_available() else "cpu"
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
        names = {v.lower(): int(k) for k, v in self._model.config.id2label.items()}
        if set(names) != {"entailment", "neutral", "contradiction"}:
            raise ValueError("Unexpected NLI label set")
        self._labels = names

    def _run(self, passage: str, statement: str) -> Judgement:
        import torch

        from services.api.multilingual_index import GPU, on_gpu

        if self._model is None:
            with GPU:
                self._load()
        with on_gpu(self.device), torch.inference_mode():
            batch = self._tokenizer(
                passage,
                statement,
                truncation="only_first",
                max_length=self.max_length,
                return_tensors="pt",
            ).to(self.device)
            probs = torch.softmax(self._model(**batch).logits[0].float(), dim=-1).tolist()
        return Judgement(
            *(probs[self._labels[k]] for k in ("entailment", "neutral", "contradiction"))
        )

    async def judge(self, passage: str, statement: str) -> Judgement:
        async with self._lock:
            work = asyncio.create_task(asyncio.to_thread(self._run, passage, statement))
            try:
                return await asyncio.shield(work)
            except asyncio.CancelledError:
                await work
                raise
