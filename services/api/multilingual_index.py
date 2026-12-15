"""Versioned offline Qdrant index. The caller supplies current, authorized source spans."""

import asyncio
import collections
import hashlib
import json
import math
import re
import threading
from collections.abc import Sequence
from contextlib import nullcontext
from dataclasses import asdict, dataclass
from pathlib import Path

from qdrant_client import QdrantClient, models

from services.api.retrieval import Doc, point_id

# One Apple GPU command queue per process: two models encoding on it from different threads
# abort the process (Metal: "a command encoder is already encoding"). Every local model takes
# this lock while it runs on a GPU; CPU work does not.
GPU = threading.Lock()


def on_gpu(device: str):
    return GPU if device != "cpu" else nullcontext()


def resolve_device(requested: str) -> str:
    """The device to load a local model on, decided once at start-up and never changed while
    running. "auto" takes the Apple GPU when there is one; an explicit "mps" without one stops
    the start-up, so a wrong setting is seen at once (restart with "cpu")."""
    if requested == "cpu":
        return "cpu"
    if requested not in ("mps", "auto"):
        raise ValueError(f"Unknown device {requested!r}: use cpu, mps or auto")
    import torch

    if torch.backends.mps.is_available():
        return "mps"
    if requested == "mps":
        raise ValueError("No Apple GPU here: set ADHYAY_LOCAL_EMBEDDING_DEVICE=cpu")
    return "cpu"


class PassBatcher:
    """One model, many concurrent callers. Calls that arrive while a pass runs wait and share
    the next pass, up to `cap` items; an idle model starts at once, so a lone caller never
    waits. Each caller gets exactly its own results, in order. A caller cancelled while
    waiting (an abandoned request) is dropped before its pass and costs nothing; one cancelled
    during its pass still runs with it (the model is never left mid-batch) and only the result
    is dropped. A failed pass fails only its own callers. `run` maps a list of items to one
    result per item, in a worker thread. Callers are served first come, first served."""

    def __init__(self, run, cap: int):
        self.run, self.cap = run, cap
        self.waiting: collections.deque = collections.deque()
        self.worker: asyncio.Task | None = None

    async def __call__(self, items: list):
        done = asyncio.get_running_loop().create_future()
        self.waiting.append((items, done))
        if self.worker is None or self.worker.done():
            self.worker = asyncio.create_task(self._drain())
        return await done

    async def _drain(self) -> None:
        while self.waiting:
            batch, size = [], 0
            while self.waiting and (not batch or size + len(self.waiting[0][0]) <= self.cap):
                items, done = self.waiting.popleft()
                if done.done():  # cancelled while queued: nobody wants these results
                    continue
                batch.append((items, done))
                size += len(items)
            if not batch:
                continue
            try:
                results = await asyncio.to_thread(
                    self.run, [x for items, _ in batch for x in items]
                )
            except Exception as exc:  # noqa: BLE001  (each caller of this pass gets it)
                for _, done in batch:
                    if not done.done():
                        done.set_exception(exc)
                continue
            start = 0
            for items, done in batch:
                if not done.done():
                    done.set_result(results[start : start + len(items)])
                start += len(items)


@dataclass(frozen=True)
class EmbeddingSpec:
    model: str
    revision: str
    dimensions: int
    input_policy: str

    def __post_init__(self):
        if not self.model or not self.revision or not 1 <= self.dimensions <= 8192:
            raise ValueError("Incomplete embedding identity")

    @property
    def collection(self) -> str:
        key = json.dumps(asdict(self), sort_keys=True).encode()
        return "f02-" + hashlib.sha256(key).hexdigest()[:32]


@dataclass(frozen=True)
class SourceDocument:
    doc: Doc
    metadata: dict
    shared_corpus: bool = True

    @property
    def id(self):
        return point_id(self.doc)

    @property
    def payload(self):
        return self.metadata | {
            "doc_id": self.doc.id,
            "revision_id": self.doc.revision_id,
            "content_sha256": hashlib.sha256(self.doc.text.encode()).hexdigest(),
        }


class VersionedIndex:
    def __init__(self, embedder, spec: EmbeddingSpec, client: QdrantClient | None = None):
        if getattr(embedder, "external", False) or embedder.model != spec.model:
            raise ValueError("F-02 serving index requires the configured offline embedder")
        self.embedder, self.spec = embedder, spec
        self.client = QdrantClient(":memory:") if client is None else client
        self.collection = spec.collection
        self._write_lock = asyncio.Lock()

    def _validate(self, vectors, count):
        if len(vectors) != count or any(
            len(v) != self.spec.dimensions or not all(math.isfinite(x) for x in v) for v in vectors
        ):
            raise ValueError("Embedding shape or value does not match the configured index")

    async def ensure(self, docs: Sequence[SourceDocument]):
        if not docs:
            return
        async with self._write_lock:
            metadata = {"embedding": asdict(self.spec)}
            if not self.client.collection_exists(self.collection):
                self.client.create_collection(
                    self.collection,
                    vectors_config=models.VectorParams(
                        size=self.spec.dimensions, distance=models.Distance.COSINE
                    ),
                    metadata=metadata,
                )
            config = self.client.get_collection(self.collection).config
            actual = config.params.vectors
            if (
                config.metadata != metadata
                or not isinstance(actual, models.VectorParams)
                or actual.size != self.spec.dimensions
                or actual.distance != models.Distance.COSINE
            ):
                raise ValueError("On-disk embedding index is incompatible; rebuild separately")
            for start in range(0, len(docs), 32):
                batch = {d.id: d for d in docs[start : start + 32]}
                existing = self.client.retrieve(self.collection, list(batch), with_vectors=False)
                found = {str(p.id): p.payload for p in existing}
                pending = [d for key, d in batch.items() if found.get(key) != d.payload]
                if pending:
                    vectors = await self.embedder.embed([d.doc.text for d in pending])
                    self._validate(vectors, len(pending))
                    self.client.upsert(
                        self.collection,
                        [
                            models.PointStruct(id=d.id, vector=v, payload=d.payload)
                            for d, v in zip(pending, vectors, strict=True)
                        ],
                        wait=True,
                    )

    async def embed_query(self, question) -> list[float]:
        encode = getattr(self.embedder, "embed_queries", self.embedder.embed)
        vectors = await encode([question])
        self._validate(vectors, 1)
        return vectors[0]

    async def search(self, question, docs: Sequence[SourceDocument], limit: int, *, vector=None):
        """`vector`: this index's own `embed_query(question)`, when the caller already has it."""
        if not docs:
            return []
        if vector is None:
            vector = await self.embed_query(question)
        else:
            self._validate([vector], 1)
        allowed = {d.id: d for d in docs}
        hits = self.client.query_points(
            self.collection,
            query=vector,
            query_filter=models.Filter(must=[models.HasIdCondition(has_id=list(allowed))]),
            limit=limit,
            with_payload=True,
        ).points
        return [
            (d.doc.id, h.score)
            for h in hits
            if (d := allowed.get(str(h.id))) is not None and h.payload == d.payload
        ]


class LocalQwenEmbedder:
    """Optional local safetensors runner. No download or remote model code."""

    model = "Qwen/Qwen3-Embedding-0.6B"
    dimensions = 1024
    query_prefix = "Instruct: Retrieve textbook passages that answer the student question.\nQuery: "

    def __init__(self, path: Path, device: str = "cpu"):
        # "mps" (Apple GPU) gives the same float32 vectors (cosine >= 0.9999998 vs CPU,
        # measured N-01) about twice as fast; batch indexing uses it, serving stays on CPU unless
        # ADHYAY_LOCAL_EMBEDDING_DEVICE says otherwise (see `resolve_device`).
        self.path, self.device = path, device
        if (
            not re.fullmatch(r"[a-f0-9]{40}", path.name)
            or not (path / "model.safetensors").is_file()
        ):
            raise ValueError("Use a pinned, locally installed Qwen safetensors snapshot")
        self.spec = EmbeddingSpec(self.model, path.name, self.dimensions, "last-token-512-edu-v1")
        self._model = self._tokenizer = None
        # Concurrent learners' questions are embedded together (about 16 ms a question in a
        # pass of 20 against 31 ms alone, Apple GPU, N-01B).
        self._batch = PassBatcher(lambda texts: self._run(texts), cap=32)

    def _run(self, texts):
        with on_gpu(self.device):
            return self._run_on_device(texts)

    def _run_on_device(self, texts):
        import torch
        from transformers import AutoModel, AutoTokenizer

        if self._model is None:
            self._tokenizer = AutoTokenizer.from_pretrained(
                self.path, padding_side="left", local_files_only=True, trust_remote_code=False
            )
            self._model = (
                AutoModel.from_pretrained(
                    self.path,
                    local_files_only=True,
                    trust_remote_code=False,
                    use_safetensors=True,
                    dtype=torch.float32,
                )
                .eval()
                .to(self.device)
            )
        out = []
        with torch.inference_mode():
            for offset in range(0, len(texts), 8):
                batch = self._tokenizer(
                    list(texts[offset : offset + 8]),
                    padding=True,
                    truncation=True,
                    max_length=512,
                    return_tensors="pt",
                ).to(self.device)
                hidden = self._model(**batch).last_hidden_state[:, -1, :]
                out.extend(torch.nn.functional.normalize(hidden.float(), dim=1).cpu().tolist())
        return out

    async def embed(self, texts):
        return await self._batch(list(texts)) if texts else []

    async def embed_queries(self, texts):
        return await self.embed([self.query_prefix + text for text in texts])
