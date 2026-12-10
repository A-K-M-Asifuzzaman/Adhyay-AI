"""The single place where Adhyay decides which basis covers each use of each kind of source.

| Source | Use | Basis |
|---|---|---|
| Self-authored books | every use | own work (recorded as the project's own grant rows) |
| Official NCTB PDFs | link to the official page | public link: always |
| Official NCTB PDFs | local processing, display, offline text, search, AI Teacher (local models) | **learner copy**: for a learner whose library holds that exact file (SHA-256), obtained by the app from the official NCTB distribution on the learner's device |
| Official NCTB PDFs | the PDF file itself | never from Adhyay: the device reads the official download (`OFFICIAL_PDF`), verified by hash |
| Learner-imported PDFs | every use for the learner who imported it | learner copy (their own file, processed for them only) |
| Any source | third-party AI, SMS/USSD delivery, showing it to someone who does not hold it | a recorded grant (`rights.GrantRow`: NCTB's permission or a cited statutory rule) |

"Learner copy" is processing on a learner's behalf of a copy that learner holds, shown only to
that learner, as a PDF reader or note-taking tool does. Identical files are processed once and
shared only among learners who each hold the same file. It is not a grant from NCTB and is
never recorded as one; nothing here writes a permission record. Everything not listed is
denied, and the per-book grant rules for the last row are unchanged.
"""

import re
from dataclasses import dataclass

LEARNER_COPY = "learner_copy"
GRANT = "grant"

# (source kind, use) -> basis. A missing pair falls back to GRANT (deny unless recorded).
POLICY: dict[tuple[str, str], str] = {
    ("official_pdf", "local_processing"): LEARNER_COPY,
    ("official_pdf", "student_display"): LEARNER_COPY,
    ("official_pdf", "redistribution"): LEARNER_COPY,  # offline text only; see LearnerCopy
    ("learner_import", "local_processing"): LEARNER_COPY,
    ("learner_import", "student_display"): LEARNER_COPY,
    ("learner_import", "redistribution"): LEARNER_COPY,
}

NCTB_CREDIT = "National Curriculum and Textbook Board (NCTB), Bangladesh. Official textbook, read from nctb.gov.bd."
OFFICIAL_PDF = "https://drive.egovcloud.gov.bd/index.php/s/{token}/download"
OFFICIAL_TOKEN = re.compile(r"^[A-Za-z0-9]{8,32}$")


def basis(source_kind: str, use: str) -> str:
    return POLICY.get((source_kind, use), GRANT)


@dataclass(frozen=True)
class LearnerCopy:
    """The terms a learner-copy basis gives, in the shape the rights checks read. Computed per
    request, never stored: `id` is None and `basis` says what it is."""

    use: str
    source_kind: str
    id: None = None
    basis: str = LEARNER_COPY
    audience: str = "learner"
    full_page_display: bool = True
    max_excerpt_chars: None = None
    max_total_excerpt_chars: None = None
    excerpt_allowance_hours: None = None
    processors: tuple = ()
    offline_packs: bool = True

    @property
    def attribution(self) -> str | None:
        return NCTB_CREDIT if self.source_kind == "official_pdf" else None

    @property
    def pdf_download(self) -> bool:
        # An imported file goes back to its owner; an official PDF comes from NCTB itself.
        return self.source_kind == "learner_import"


def official_pdf_url(book_id: str) -> str | None:
    """The official distribution URL of an NCTB book (`nctb-<year>-<token>`), or None."""
    token = book_id.rsplit("-", 1)[-1]
    return OFFICIAL_PDF.format(token=token) if OFFICIAL_TOKEN.match(token) else None
