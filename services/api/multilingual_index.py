"""Versioned offline Qdrant index. The caller supplies current, authorized source spans."""

import asyncio
import hashlib
import json
import math
import re
from collections.abc import Sequence
from dataclasses import asdict, dataclass
from pathlib import Path

from qdrant_client import QdrantClient, models

from services.api.retrieval import Doc, point_id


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

    async def search(self, question, docs: Sequence[SourceDocument], limit: int):
        if not docs:
            return []
        encode = getattr(self.embedder, "embed_queries", self.embedder.embed)
        vectors = await encode([question])
        self._validate(vectors, 1)
        allowed = {d.id: d for d in docs}
        hits = self.client.query_points(
            self.collection,
            query=vectors[0],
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
        # measured N-01) about twice as fast; it is for batch indexing, serving stays on CPU.
        self.path, self.device = path, device
        if (
            not re.fullmatch(r"[a-f0-9]{40}", path.name)
            or not (path / "model.safetensors").is_file()
        ):
            raise ValueError("Use a pinned, locally installed Qwen safetensors snapshot")
        self.spec = EmbeddingSpec(self.model, path.name, self.dimensions, "last-token-512-edu-v1")
        self._model = self._tokenizer = None
        self._lock = asyncio.Lock()

    def _run(self, texts):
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
        # Serialize the model even if the calling coroutine is cancelled during inference.
        async with self._lock:
            work = asyncio.create_task(asyncio.to_thread(self._run, texts))
            try:
                return await asyncio.shield(work)
            except asyncio.CancelledError:
                await work
                raise

    async def embed_queries(self, texts):
        return await self.embed([self.query_prefix + text for text in texts])
