"""A form-bearing official PDF is stored under its OFFICIAL hash with a sanitized sibling."""

import io

import pytest
from pypdf import PdfWriter
from pypdf.generic import DictionaryObject, NameObject

from services.api import sources


def _pdf(form: bool) -> bytes:
    w = PdfWriter()
    w.add_blank_page(100, 100)
    if form:
        w._root_object[NameObject("/AcroForm")] = DictionaryObject(
            {NameObject("/XFA"): DictionaryObject()}  # an active form; inert ones are allowed
        )
    b = io.BytesIO()
    w.write(b)
    return b.getvalue()


def test_official_hash_binds_and_safe_copy_is_checked(tmp_path, monkeypatch):
    monkeypatch.setattr(sources, "BLOB_DIR", tmp_path)
    official, safe = _pdf(True), _pdf(False)
    with pytest.raises(ValueError):
        sources.store_blob(official)
    sha = sources.store_blob(official, safe)
    assert sha == sources.digest(official) != sources.digest(safe)
    assert sources.verified_blob(sha) == 1
    sources.safe_path(sha).write_bytes(official)  # a safe copy that is not safe is refused
    sources._verified_blob.cache_clear()
    with pytest.raises(ValueError):
        sources.verified_blob(sha)
