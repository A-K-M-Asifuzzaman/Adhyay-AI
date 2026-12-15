"""Deterministic question references and intents (flagship workstream B).

`parse` reads what a learner's question points at, in Bangla, English or mixed text: class,
version (Bangla/English medium), subject, printed page, exercise, question and subquestion.
`resolve` finds that printed page among the session's pages by `printed_page_label` (never
the PDF index) and the chapter from the page. Anything not resolvable to exactly one page of
this book is a clarification with candidates, never a guess. `intent` names the deterministic
non-answer requests: practice, a visualization, prerequisites first.
"""

import re
from dataclasses import dataclass, field, replace

BN_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")
EN_TO_BN = str.maketrans("0123456789", "০১২৩৪৫৬৭৮৯")
BN_LETTERS = "কখগঘঙচছজ"
ROMAN = ("i", "ii", "iii", "iv", "v", "vi", "vii", "viii", "ix", "x")
SUB = rf"(?:[a-h]|[{BN_LETTERS}]|{'|'.join(sorted(ROMAN, key=len, reverse=True))})"

ORDINALS = {
    "six": 6, "sixth": 6, "seven": 7, "seventh": 7, "eight": 8, "eighth": 8, "nine": 9,
    "ninth": 9, "ten": 10, "tenth": 10, "ষষ্ঠ": 6, "সপ্তম": 7, "অষ্টম": 8, "নবম": 9, "দশম": 10,
}  # fmt: skip
_ORD = "|".join(sorted(ORDINALS, key=len, reverse=True))
GRADE = [
    re.compile(rf"\b(?:class|grade|std|standard)\s*[-:]?\s*(\d{{1,2}}|{_ORD})\b", re.I),
    re.compile(r"\b(\d{1,2})\s*(?:st|nd|rd|th)?\s*(?:class|grade)\b", re.I),
    re.compile(r"(?:ক্লাস|শ্রেণি|শ্রেণী)\s*[-:]?\s*(\d{1,2})"),
    re.compile(rf"(\d{{1,2}}|{_ORD})\s*(?:ম|তম|ষ্ঠ|র্থ)?\s*(?:শ্রেণি|শ্রেণী|শ্রেণির|শ্রেণীর|ক্লাস)", re.I),
    re.compile(rf"\b({_ORD})\b", re.I),
]
MEDIUM = [
    ("english", re.compile(r"\benglish\s*(?:version|medium)\b|ইংরেজি\s*(?:ভার্সন|মাধ্যম)|ইংলিশ\s*ভার্সন|\bev\b", re.I)),
    ("bangla", re.compile(r"\bbangla\s*(?:version|medium)\b|বাংলা\s*(?:ভার্সন|মাধ্যম)|\bbv\b", re.I)),
]  # fmt: skip
# Subject keyword -> words that identify it in a book's catalogue subject title.
SUBJECTS = [
    ("higher_math", re.compile(r"higher\s*math\w*|উচ্চতর\s*গণিত", re.I), ("higher mathematics", "উচ্চতর গণিত")),
    ("math", re.compile(r"\bmath(?:s|ematics)?\b|গণিত|অংক|অঙ্ক", re.I), ("mathematics", "গণিত")),
    ("physics", re.compile(r"\bphysics\b|পদার্থ", re.I), ("physics", "পদার্থবিজ্ঞান")),
    ("chemistry", re.compile(r"\bchemistry\b|রসায়ন", re.I), ("chemistry", "রসায়ন")),
    ("biology", re.compile(r"\bbiology\b|জীববিজ্ঞান", re.I), ("biology", "জীববিজ্ঞান")),
    ("ict", re.compile(r"\bict\b|তথ্য\s*ও\s*যোগাযোগ", re.I), ("information and communication technology", "তথ্য ও যোগাযোগ প্রযুক্তি")),
    ("science", re.compile(r"\bscience\b|বিজ্ঞান", re.I), ("science", "বিজ্ঞান")),
]  # fmt: skip
_NO = r"(?:no\.?|number|num|#|নং|নম্বর|নাম্বার)?"
# Bangla puts the number first when the page word is inflected ("১৯ পৃষ্ঠার"), so that form
# is read before "পৃষ্ঠা ১৯" (which would otherwise take the next number).
PAGE = [
    re.compile(r"(\d{1,4})\s*(?:no\.?|number|নং|নম্বর|নাম্বার)\s*(?:page\b|পৃষ্ঠা|পাতা|পেজ)", re.I),
    re.compile(rf"(?:\bpages?|\bpg\.?|\bpp?\.)\s*{_NO}\s*[-:]?\s*(\d{{1,4}})\b", re.I),
    re.compile(r"(\d{1,4})\s*(?:পৃষ্ঠা|পাতা|পেজ)(?:র|য়|য়|ের|তে)"),
    re.compile(r"(\d{1,4})\s*(?:page\b|পৃষ্ঠা|পাতা|পেজ)(?!\S*\s*[-:]?\s*\d)", re.I),
    re.compile(rf"(?:পৃষ্ঠা|পৃ\.|পৃঃ|পাতা|পেজ)\S*\s*{_NO}\s*[-:]?\s*(\d{{1,4}})"),
    re.compile(r"\bp(\d{1,4})\b", re.I),
]
EXERCISE = [
    re.compile(
        r"(?:\bexercise|\bex\.?|অনুশীলনী|অনুশীলন)\S*\s*[-:]?\s*(\d{1,2}(?:\.\d{1,2})?)(?!\s*\()", re.I
    ),
]
CHAPTER = re.compile(
    r"\bchapter\s*[-:]?\s*(\d{1,3})(?!\d|[.]\d)"
    r"|(?:অধ্যায়|অধ্যায়)\s*[-:]?\s*(\d{1,3})(?!\d|[.]\d)"
    r"|(?<!\d)(\d{1,3})\s*(?:তম|ম|য়|র্থ)?\s*(?:অধ্যায়|অধ্যায়)",
    re.I,
)
# Question number with its subquestion: "1(a)", "১(ক)", "5 (ii)", "Q5(b)", "প্রশ্ন ৫(খ)", "৫ নং প্রশ্নের (খ)".
QUESTION = [
    re.compile(
        rf"(?:\bq(?:uestion)?\.?|\bsum|\bproblem|\bprob\.?|প্রশ্ন|সমস্যা|অংক|অঙ্ক)\S*\s*{_NO}\s*(\d{{1,2}})(?:\s*[(\[]\s*({SUB})\s*[)\]])?",
        re.I,
    ),
    re.compile(
        rf"\b(\d{{1,2}})(?:st|nd|rd|th)?\s*{_NO}\s*(?:question|q\b|sum\b|problem|maths?\b|প্রশ্ন|সমস্যা|অংক|অঙ্ক)\S*(?:\s*(?:এর|er)?\s*[(\[]?\s*({SUB})\s*[)\]])?",
        re.I,
    ),
    re.compile(rf"(?<![\d.])(\d{{1,2}})\s*[(\[]\s*({SUB})\s*[)\]]", re.I),
    re.compile(rf"(?<![\d.])(\d{{1,2}})\s*[.]\s*({SUB})\b(?!\s*\d)", re.I),
]
# Exercise and question run together: "অনুশীলনী ১(ক)", "exercise 3 (b)".
EXERCISE_ITEM = re.compile(
    rf"(?:\bexercise|\bex\.?|অনুশীলনী|অনুশীলন)\S*\s*[-:]?\s*(\d{{1,2}})\s*[(\[]\s*({SUB})\s*[)\]]",
    re.I,
)
SUB_ALONE = re.compile(
    rf"(?:\bpart|অংশ)\s*[(\[]?\s*({SUB})\b|[(\[]\s*({SUB})\s*[)\]]\s*(?:নং|no\.?)?", re.I
)

# "page 49 1 (is)", "page 49 solution": something on the page is to be worked out.
SOLVE = re.compile(r"\bsolv\w*|\bsolution|\banswer|\bsum\b|সমাধান|করে\s*দা[ওও]|\d", re.I)
# A question and its numbered part: "1 no question 1", "1(3)", "question 1 part 3".
PART_NUMBER = re.compile(
    r"(?<![\d.])(\d{1,2})\s*(?:no\.?|number|নং)\s*(?:question|q\b|sum|math|প্রশ্ন|অংক|অঙ্ক)\S*"
    r"\s*(?:er|এর)?\s*(?:part\s*|অংশ\s*)?[(\[]?\s*(\d{1,2})(?!\d)[)\]]?"
    r"|(?<![\d.])(\d{1,2})\s*\(\s*(\d{1,2})\s*\)"
    r"|(?:\bquestion|\bq\.?|প্রশ্ন)\s*(\d{1,2})\s*,?\s*(?:part|অংশ)\s*(\d{1,2})",
    re.I,
)
INTENTS = [
    ("practice", re.compile(
        r"\b(?:similar|more|practice|extra)\s+(?:questions?|problems?|exercises?|maths?|sums?)\b"
        r"|\bquestions?\s+like\s+(?:this|these)\b|\bgenerate\s+(?:some\s+)?(?:questions?|problems?)\b"
        r"|(?:এরকম|এ\s*রকম|এমন|অনুরূপ|একই\s*রকম|আরও|আরো)\s*(?:কিছু\s*|কয়েকটি\s*)?(?:প্রশ্ন|অংক|অঙ্ক|সমস্যা)"
        r"|অনুশীলনের\s*(?:জন্য\s*)?প্রশ্ন|\b(?:aro|erokom)\s+(?:proshno|prosno|onko)\b", re.I)),
    ("visualize", re.compile(
        r"\banimat\w*|\bvisuali[sz]\w*|\bsimulat\w*|\bshow\s+(?:it\s+|me\s+)?(?:on\s+|with\s+|as\s+)?(?:a\s+)?(?:graph|diagram|picture|number\s+line)\b"
        r"|(?:অ্যানিমেশন|এনিমেশন)(?:\s*(?:দিয়ে|এর\s*মাধ্যমে))?|অ্যানিমেট|ছবি\s*(?:দিয়ে|এঁকে|এ্যঁকে)|চিত্রের?\s*(?:মাধ্যমে|দিয়ে)|গ্রাফ\s*(?:দিয়ে|এঁকে)", re.I)),
    ("prerequisite", re.compile(
        r"\bprerequisite\w*|\bbasics?\s+first\b|\bfrom\s+the\s+basics\b|\bwhat\s+should\s+i\s+(?:know|learn)\s+first\b"
        r"|\bteach\s+me\s+the\s+basics\b|পূর্বজ্ঞান|পূর্ব\s*জ্ঞান|আগে\s*(?:কী|কি)\s*(?:জানতে|শিখতে)|গোড়া\s*থেকে|মৌলিক\s*বিষয়\s*আগে|বেসিক\s*থেকে", re.I)),
]  # fmt: skip


@dataclass(frozen=True)
class Ref:
    grade: int | None = None
    medium: str | None = None
    subject: str | None = None
    chapter: int | None = None
    page: str | None = None
    exercise: str | None = None
    question: str | None = None
    subquestion: str | None = None
    # The question with every matched reference taken out (where a typed problem may be).
    rest: str = field(default="", compare=False, repr=False)

    @property
    def locates(self) -> bool:
        """Does it point at a place in the book (page, exercise or question)?"""
        return bool(self.chapter is not None or self.page or self.exercise or self.question)


def _sub(value: str | None) -> str | None:
    return value.lower() if value and value.isascii() else value


def parse(question: str) -> Ref:
    """Everything the question says about where to look. Each matched span is consumed, so
    "class 8 page 19 1(a)" never reads the 8 or the 19 as a question number."""
    text = " " + question.translate(BN_DIGITS) + " "
    found: dict = {}

    def take(pattern, key, convert=lambda m: m.group(1)):
        nonlocal text
        m = pattern.search(text)
        if m and key not in found:
            found[key] = convert(m)
            text = text[: m.start()] + " ¦ " + text[m.end() :]
            return m
        return None

    for p in GRADE:
        take(p, "grade", lambda m: ORDINALS.get(m.group(1).lower()) or int(m.group(1)))
    for p in PAGE:
        take(p, "page", lambda m: str(int(m.group(1))))
    take(CHAPTER, "chapter", lambda m: int(next(g for g in m.groups() if g is not None)))
    if found.get("grade") is not None and not 6 <= found["grade"] <= 12:
        found.pop("grade")
    for medium, p in MEDIUM:
        take(p, "medium", lambda m, medium=medium: medium)
    m = PART_NUMBER.search(text)
    if m:
        number, part = [g for g in m.groups() if g is not None][:2]
        found["question"], found["subquestion"] = str(int(number)), str(int(part))
        text = text[: m.start()] + " ¦ " + text[m.end() :]
    m = EXERCISE_ITEM.search(text)
    if m:
        found["question"], found["subquestion"] = str(int(m.group(1))), _sub(m.group(2))
        text = text[: m.start()] + " ¦ " + text[m.end() :]
    for p in EXERCISE:
        take(p, "exercise", lambda m: m.group(1))
    for p in QUESTION:
        m = p.search(text)
        if m and "question" not in found:
            found["question"] = str(int(m.group(1)))
            if m.group(2):
                found["subquestion"] = _sub(m.group(2))
            text = text[: m.start()] + " ¦ " + text[m.end() :]
    if "question" in found and "subquestion" not in found:
        m = SUB_ALONE.search(text)
        if m:
            found["subquestion"] = _sub(m.group(1) or m.group(2))
    for key, pattern, _ in SUBJECTS:
        if "subject" not in found and pattern.search(text):
            found["subject"] = key
    return Ref(**found, rest=" ".join(text.replace("¦", " ").split()))


def intent(question: str) -> str | None:
    for name, pattern in INTENTS:
        if pattern.search(question):
            return name
    return None


def subject_matches(subject: str | None, title: str) -> bool:
    if subject is None:
        return True
    words = next(w for key, _, w in SUBJECTS if key == subject)
    t = title.casefold()
    hit = any(w in t for w in words)
    if subject in ("math", "science"):  # "Higher Mathematics" is not "Mathematics"
        hit = hit and not any(x in t for x in ("higher", "উচ্চতর"))
    return hit


def label_number(label: str | None) -> int | None:
    digits = (label or "").translate(BN_DIGITS).strip()
    return int(digits) if digits.isdigit() else None


@dataclass(frozen=True)
class Place:
    """One resolution outcome. `pages`: the candidate page records (Evidence lists by page)."""

    status: str  # resolved | ambiguous | not_found | mismatch
    page_id: str | None = None
    reason: str = ""
    candidates: tuple = ()


def grade_of(grade: int) -> str:
    """NCTB's class 9-10 books are one book, stored as grade-9."""
    return "grade-9" if grade == 10 else f"grade-{grade}"


def mismatch(ref: Ref, revision) -> list[str]:
    """What the question names that this session's book is not (class, version, subject)."""
    out = []
    if ref.grade is not None and grade_of(ref.grade) != revision.grade_id:
        out.append("grade")
    if ref.medium is not None and ref.medium != revision.medium:
        out.append("medium")
    if ref.subject is not None and not subject_matches(
        ref.subject, f"{revision.subject_title} {revision.title}"
    ):
        out.append("subject")
    return out


def pages_of(records) -> dict:
    """{page_id: (page row, chapter row)} in reading order."""
    out = {}
    for e in sorted(records, key=lambda e: e.page.pdf_page_index):
        out.setdefault(e.page.id, (e.page, e.chapter))
    return out


def resolve_page(ref: Ref, records, scope_page_id: str | None) -> Place:
    """The one page of the scope the reference names, by printed label."""
    pages = pages_of(records)
    if ref.page is not None:
        hits = [
            pid
            for pid, (p, _) in pages.items()
            if label_number(p.printed_page_label) == int(ref.page)
        ]
        if len(hits) == 1:
            return Place("resolved", hits[0])
        if not hits:
            return Place("not_found", reason="page")
        return Place("ambiguous", reason="page", candidates=tuple(hits))
    if scope_page_id is not None and scope_page_id in pages:
        return Place("resolved", scope_page_id)
    return Place("none")


def with_ref(ref: Ref, **changes) -> Ref:
    return replace(ref, **changes)


# --- Answers ------------------------------------------------------------------------------

TEXT = {
    "book": (
        "This conversation is about {book}. Your question names {what}. Open that book from your library and ask there.",
        "এই কথোপকথনটি {book} বই নিয়ে। তোমার প্রশ্নে {what} বলা আছে। সেই বইটি লাইব্রেরি থেকে খুলে সেখানে প্রশ্ন করো।",
    ),
    "page_missing": (
        "Page {page} was not found in {where}. Check the page number printed on the page.",
        "{where} পৃষ্ঠা {page} পাওয়া যায়নি। পৃষ্ঠায় ছাপা নম্বরটি দেখে নাও।",
    ),
    "chapter_missing": (
        "Chapter {chapter} isn't in the selected reading scope. Open it from the book's contents and ask there.",
        "নির্বাচিত অংশে {chapter} নম্বর অধ্যায় নেই। বইয়ের সূচি থেকে অধ্যায়টি খুলে আবার প্রশ্ন করো।",
    ),
    "page_ambiguous": (
        "More than one page is printed as page {page}. Which one do you mean?",
        "পৃষ্ঠা {page} নম্বরে একাধিক পৃষ্ঠা আছে। কোনটির কথা বলছ?",
    ),
    "exercise_ambiguous": (
        "Exercise {item} appears on more than one page. Which page do you mean?",
        "অনুশীলনী {item} একাধিক পৃষ্ঠায় আছে। কোন পৃষ্ঠার কথা বলছ?",
    ),
    "need_page": (
        "Which page is {item} on? Write the printed page number, for example: page 19, exercise 1(a).",
        "{item} কোন পৃষ্ঠায়? পৃষ্ঠার ছাপা নম্বর লেখো, যেমন: পৃষ্ঠা ১৯, অনুশীলনী ১(ক)।",
    ),
    "which_item": (
        "Which question on page {page}? Write it like “page {page} 1(a)”, or type the problem itself (for example 2x + 3 = 7) and I will solve it.",
        "পৃষ্ঠা {page}-এর কোন প্রশ্ন? এভাবে লেখো: “পৃষ্ঠা {page} ১(ক)”, অথবা সমস্যাটি লিখে পাঠাও (যেমন 2x + 3 = 7), সমাধান করে দেব।",
    ),
    "which_part": (
        "{item} on page {page} has parts {parts}. Which one? Write it like “page {page} {item} part 1”.",
        "পৃষ্ঠা {page}-এর {item}-এ {parts} অংশ আছে। কোনটি? এভাবে লেখো: “পৃষ্ঠা {page} প্রশ্ন ১ অংশ ১”।",
    ),
    "item_missing": (
        "I could not find {item} on page {page}. Check the exercise and question number, or type the problem.",
        "পৃষ্ঠা {page}-এ {item} খুঁজে পাইনি। অনুশীলনী ও প্রশ্নের নম্বর দেখে নাও, অথবা সমস্যাটি লিখে পাঠাও।",
    ),
    "type_it": (
        "I found {item} on page {page}, but I could not read the problem reliably. Type the expression (for example 2x + 3 = 7) and I will solve it step by step.",
        "পৃষ্ঠা {page}-এ {item} পেয়েছি, কিন্তু সমস্যাটি নির্ভরযোগ্যভাবে পড়তে পারিনি। রাশিটি লিখে পাঠাও (যেমন 2x + 3 = 7), ধাপে ধাপে সমাধান করে দেব।",
    ),
    "confirm": (
        "Page {page}, {item}, as read from the scan: {problem}. Check it against your book, then confirm it or send the corrected problem and the working will follow.",
        "পৃষ্ঠা {page}, {item}, স্ক্যান থেকে যেভাবে পড়া গেছে: {problem}। বইয়ের সাথে মিলিয়ে নিশ্চিত করো, না মিললে সঠিক সমস্যাটি লিখে পাঠাও; তারপর সমাধান দেখানো হবে।",
    ),
    "confirmed": (
        "Page {page}, {item}, confirmed: {problem}. The working is below.",
        "পৃষ্ঠা {page}, {item}, নিশ্চিত করা হলো: {problem}। সমাধান নিচে দেওয়া হলো।",
    ),
    "image_figure": (
        "Page {page}, {item} depends on its figure, so it cannot be solved from text alone. Type the values from the figure if you want the working.",
        "পৃষ্ঠা {page}, {item} চিত্রের উপর নির্ভরশীল, তাই শুধু লেখা থেকে সমাধান করা যাবে না। চিত্রের মানগুলো লিখে পাঠালে সমাধান দেখানো যাবে।",
    ),
    "image_read": (
        "Page {page}, {item}, read from the page image (provisional): {problem}. Check it against your book, then confirm it or send the corrected problem. The working for this reading is below.",
        "পৃষ্ঠা {page}, {item}, পৃষ্ঠার ছবি থেকে পড়া (অস্থায়ী): {problem}। বইয়ের সাথে মিলিয়ে নিশ্চিত করো, না মিললে সঠিক সমস্যাটি লিখে পাঠাও। এই পাঠ অনুযায়ী সমাধান নিচে।",
    ),
    "image_candidate": (
        "Page {page}, {item}: the page image may read {problem}, but the reading did not pass every check. Confirm it or send the corrected problem and the working will follow.",
        "পৃষ্ঠা {page}, {item}: পৃষ্ঠার ছবিতে সম্ভবত লেখা {problem}, তবে পাঠটি সব যাচাই পার হয়নি। নিশ্চিত করো বা সঠিক সমস্যাটি লিখে পাঠাও, তারপর সমাধান দেখানো হবে।",
    ),
    "solved": (
        "Answer: {answer}. Worked out by the maths engine, not quoted from your textbook.",
        "উত্তর: {answer}। এটি গণিত ইঞ্জিনে হিসাব করা, বই থেকে উদ্ধৃত নয়।",
    ),
    "practice": (
        "Practice questions like this are in Practice for this chapter.",
        "এ রকম অনুশীলনের প্রশ্ন এই অধ্যায়ের অনুশীলন অংশে আছে।",
    ),
}  # fmt: skip
# Characters OCR leaves where it lost a symbol (an exponent read as "?" or "®", a box glyph).
OCR_DAMAGE = re.compile(r"[?®©¤§¶|¦�□■]")
SCAN_NOTE = (
    "The problem was read from a scan of the page and is not quoted as evidence; check it against your book.",
    "সমস্যাটি পৃষ্ঠার স্ক্যান থেকে পড়া, তাই প্রমাণ হিসেবে উদ্ধৃত নয়; তোমার বইয়ের সাথে মিলিয়ে নাও।",
)
IMAGE_NOTE = (
    "Read from the page image by local models on this server; the page is linked, not quoted. Check it against your book.",
    "এই সার্ভারের স্থানীয় মডেল পৃষ্ঠার ছবি থেকে পড়েছে; পৃষ্ঠাটি সংযুক্ত, উদ্ধৃত নয়। বইয়ের সাথে মিলিয়ে নাও।",
)
PART_NOTE = (
    "That part could not be found separately on the page, so the whole question was read.",
    "অংশটি পৃষ্ঠায় আলাদাভাবে পাওয়া যায়নি, তাই পুরো প্রশ্নটি পড়া হয়েছে।",
)
CHECK_NOTE = (
    "The check confirms the final answer, not every step of the working.",
    "যাচাইটি চূড়ান্ত উত্তর নিশ্চিত করে, সমাধানের প্রতিটি ধাপ নয়।",
)
WHAT = {
    "grade": ("class {v}", "{v} শ্রেণি"),
    "medium": ("the {v} version", "{v} ভার্সন"),
    "subject": ("another subject", "অন্য বিষয়"),
}
MEDIUM_NAME = {"bangla": ("Bangla", "বাংলা"), "english": ("English", "ইংরেজি")}


def say(key: str, language: str, **slots) -> str:
    bn = language == "bn"
    text = TEXT[key][bn]
    for k, v in slots.items():
        text = text.replace("{" + k + "}", str(v).translate(EN_TO_BN) if bn else str(v))
    return text


def item_name(ref: Ref, language: str) -> str:
    bn = language == "bn"
    parts = []
    if ref.exercise:
        parts.append(("অনুশীলনী " if bn else "exercise ") + ref.exercise)
    if ref.question:
        parts.append(("প্রশ্ন " if bn else "question ") + ref.question
                     + (f"({ref.subquestion})" if ref.subquestion else ""))  # fmt: skip
    text = ", ".join(parts) or ("এই প্রশ্ন" if bn else "this question")
    return text.translate(EN_TO_BN) if bn else text


@dataclass
class Routed:
    """What the reference/maths router decided: a finished answer, or the evidence and the
    search text the usual retrieval should use instead, plus the reference to attach."""

    answer: object = None
    records: list | None = None
    query: str | None = None
    reference: object = None
    problem: str | None = None
    # (revision, page, question, subquestion): read the item from the page image first.
    vision: tuple | None = None


def _reference(status, ref: Ref, revision, page=None, chapter=None, candidates=()):
    from services.api.schemas import Reference, ReferenceCandidate

    return Reference(
        status=status,
        book_id=revision.book_id,
        revision_id=revision.id,
        chapter_id=chapter.id if chapter is not None else "",
        page_id=page.id if page is not None else "",
        printed_page=(page.printed_page_label if page is not None else ref.page) or "",
        pdf_page_index=page.pdf_page_index if page is not None else None,
        exercise=ref.exercise or "",
        question=ref.question or "",
        subquestion=ref.subquestion or "",
        candidates=[ReferenceCandidate(**c) for c in candidates],
    )


def clarify(text: str, reference) -> "Answer":  # noqa: F821
    from services.api.schemas import Answer

    return Answer(answer_status="needs_clarification", text=text, claims=[], citations=[],
                  limitations=[], reference=reference)  # fmt: skip


def held_books(revision, ref: Ref) -> list[dict]:
    """The learner's other books matching what the question names (class, version, subject),
    as clarification candidates. Only books this learner holds and may see."""
    from sqlalchemy import select
    from sqlalchemy.orm import object_session

    from services.api import library
    from services.api.rights import student_visible
    from services.api.sources import RevisionRow

    db = object_session(revision)
    uid = library.learner(db)
    if db is None or uid is None:
        return []
    rows = db.scalars(
        select(RevisionRow)
        .join(
            library.LibraryRow,
            (library.LibraryRow.book_id == RevisionRow.book_id)
            & (library.LibraryRow.source_sha256 == RevisionRow.source_sha256),
        )
        .where(library.LibraryRow.uid == uid, RevisionRow.id != revision.id)
        .order_by(RevisionRow.id)
    ).all()
    out = []
    for r in rows:
        if (
            (ref.grade is None or r.grade_id == grade_of(ref.grade))
            and (ref.medium is None or r.medium == ref.medium)
            and subject_matches(ref.subject, f"{r.subject_title} {r.title}")
            and student_visible(r)
        ):
            out.append({"book_id": r.book_id, "label": r.title})
    return out[:5]


def _page_records(records, page_id: str) -> list:
    return [e for e in records if e.page.id == page_id]


def _find_item(order: list[str], pages: dict, start: int, ref: Ref):
    """(page_id, (start, end)) of the referenced item: on the page at `start`, or, when an
    exercise runs over, on the next two pages before any new exercise header."""
    from services.api.exercise import headers, locate

    for k, pid in enumerate(order[start : start + 3]):
        text = pages[pid][0].original_text
        exercise = ref.exercise
        if exercise is not None and not any(n == exercise for _, _, n in headers(text)):
            exercise = None  # this page continues the exercise: before its first header only
            limit = next((s for s, _, _ in headers(text)), len(text))
            text = text[:limit]
        elif k > 0:
            break  # a later page must be a continuation, not a new header
        span = locate(text, exercise, ref.question, ref.subquestion)
        if span is not None:
            return pid, span
        if k == 0 and ref.exercise is None:
            break  # a page was named: only that page
    return None, None


def is_maths_book(revision) -> bool:
    title = f"{revision.subject_title} {revision.title}"
    return subject_matches("math", title) or subject_matches("higher_math", title)


def route(question: str, language: str, records, scope, mode: str = "explain") -> Routed | None:
    """Deterministic routing before retrieval: a referenced page/exercise, or a typed maths
    problem. None: answer as usual."""
    from services.api.exercise import maths_problem

    if not records:
        return None
    revision = records[0].revision
    ref = parse(question)
    typed = maths_problem(ref.rest, language)
    bad = mismatch(ref, revision) if ref.locates or ref.grade or ref.medium else []
    if bad:
        bn = language == "bn"
        what = ", ".join(
            WHAT[k][bn].replace("{v}", str(ref.grade) if k == "grade"
                                else MEDIUM_NAME.get(ref.medium, ("", ""))[bn])
            for k in bad
        )  # fmt: skip
        return Routed(answer=clarify(
            say("book", language, book=revision.title, what=what),
            _reference("not_found", ref, revision, candidates=held_books(revision, ref)),
        ))  # fmt: skip
    if not ref.locates:
        if typed is None:
            return None
        return Routed(answer=solved(typed, language, mode), problem=typed)
    if ref.chapter is not None:
        # Use the chapter number displayed in the app's contents for this revision.
        records = [e for e in records if e.chapter.ordinal + 1 == ref.chapter]
        if not records:
            number = str(ref.chapter)
            if language == "bn":
                number = number.translate(EN_TO_BN)
            return Routed(answer=clarify(
                say("chapter_missing", language, chapter=number),
                _reference("not_found", ref, revision),
            ))  # fmt: skip
        if ref.page is None and ref.exercise is None and ref.question is None:
            chapter = records[0].chapter
            return Routed(
                records=records,
                query=ref.rest or chapter.title,
                reference=_reference("resolved", ref, revision, chapter=chapter),
            )
    pages = pages_of(records)
    place = resolve_page(ref, records, scope.page_id)
    where_en = "this book" if scope.chapter_ids is None else "the selected chapters"
    where_bn = "এই বইয়ে" if scope.chapter_ids is None else "নির্বাচিত অধ্যায়গুলোতে"
    if place.status == "not_found":
        return Routed(answer=clarify(
            say("page_missing", language, page=ref.page, where=where_bn if language == "bn" else where_en),
            _reference("not_found", ref, revision),
        ))  # fmt: skip
    if place.status == "ambiguous":
        return Routed(answer=clarify(
            say("page_ambiguous", language, page=ref.page),
            _reference("ambiguous", ref, revision, candidates=_candidates(place.candidates, pages, language)),
        ))  # fmt: skip
    order = list(pages)
    if place.status == "none":
        if ref.exercise is None:
            return Routed(answer=clarify(
                say("need_page", language, item=item_name(ref, language)),
                _reference("none", ref, revision),
            ))  # fmt: skip
        from services.api.exercise import headers

        hits = [pid for pid in order
                if any(n == ref.exercise for _, _, n in headers(pages[pid][0].original_text))]  # fmt: skip
        if not hits:
            return Routed(answer=clarify(
                say("need_page", language, item=item_name(ref, language)),
                _reference("not_found", ref, revision),
            ))  # fmt: skip
        if len(hits) > 1:
            return Routed(answer=clarify(
                say("exercise_ambiguous", language, item=ref.exercise),
                _reference("ambiguous", ref, revision, candidates=_candidates(hits, pages, language)),
            ))  # fmt: skip
        place = Place("resolved", hits[0])
    page, chapter = pages[place.page_id]
    if not (ref.exercise or ref.question) and is_maths_book(revision) and SOLVE.search(ref.rest):
        # Asked to solve, but not which question: a text search would only say "not found".
        return Routed(answer=clarify(
            say("which_item", language, page=page.printed_page_label or ref.page or ""),
            _reference("resolved", ref, revision, page, chapter),
        ))  # fmt: skip
    if not (ref.exercise or ref.question):  # a page: the usual search, on that page only
        query = CHAPTER.sub("", question.translate(BN_DIGITS)) if ref.chapter is not None else None
        return Routed(records=_page_records(records, page.id),
                      query=query,
                      reference=_reference("resolved", ref, revision, page, chapter))  # fmt: skip
    pid, span = _find_item(order, pages, order.index(page.id), ref)
    whole = False  # the subquestion could not be separated: its whole question is used
    if pid is None and ref.subquestion and ref.question:
        pid, span = _find_item(order, pages, order.index(page.id), with_ref(ref, subquestion=None))
        whole = pid is not None
    if pid is None:
        reference = _reference("resolved", ref, revision, page, chapter)
        # Nothing read yet: the learner's typed problem (a follow-up) is confirmed against
        # this page (reference.confirm).
        return Routed(answer=transcribed(clarify(
            say("item_missing", language, item=item_name(ref, language), page=page.printed_page_label or ref.page or ""),
            reference,
        ), "failed", "text", page, "", None), reference=reference, vision=_vision(revision, page, ref, typed))  # fmt: skip
    page, chapter = pages[pid]
    reference = _reference("resolved", ref, revision, page, chapter)
    cited = [e for e in _page_records(records, pid)
             if e.block.span_start < span[1] and e.block.span_end > span[0]][:3]  # fmt: skip
    segment = page.original_text[span[0] : span[1]]
    from services.api.grounding import uncertain

    scanned = any(uncertain(e) for e in cited) or whole
    if typed is None and scanned:
        # Read from unreliable OCR: never quoted as evidence. If the item still parses, the
        # working is offered provisionally and the learner is asked to confirm the problem.
        # The page image is read first when local vision is configured (with_vision).
        # Never solved from OCR: a clean, fully checked reading is offered as provisional
        # (no working until the learner confirms it); damaged text falls through to type-it.
        read = maths_problem(segment, language, only=whole)
        checks = [*vision_checks(segment, read),
                  {"name": "no_ocr_damage", "passed": not OCR_DAMAGE.search(segment)}]  # fmt: skip
        if read is not None and all(c["passed"] for c in checks):
            answer = clarify(say("confirm", language, item=item_name(ref, language),
                                 page=page.printed_page_label or "", problem=read), reference)  # fmt: skip
            answer = answer.model_copy(update={"limitations": [
                *([SCAN_NOTE[language == "bn"]] if any(uncertain(e) for e in cited) else []),
                *([PART_NOTE[language == "bn"]] if whole else [])]})  # fmt: skip
            answer = transcribed(answer, "provisional", "text", page, read, read, checks)
            return Routed(vision=_vision(revision, page, ref, typed), answer=answer,
                          reference=reference, problem=read)  # fmt: skip
    problem = typed or (None if scanned else maths_problem(segment, language))
    method = "learner_typed" if typed else "text"
    if problem is not None and cited and not scanned:
        answer = solved(problem, language, mode, cited, reference)
        return Routed(answer=transcribed(answer, "confirmed", method, page, problem, problem),
                      reference=reference, problem=problem)  # fmt: skip
    if problem is not None:  # typed by the learner; the page could not be quoted reliably
        answer = solved(problem, language, mode, (), reference)
        return Routed(answer=transcribed(answer, "confirmed", method, page, problem, problem),
                      reference=reference, problem=problem)  # fmt: skip
    if is_maths_book(revision) or not cited or scanned:  # an unreadable scan: never searched
        # Nothing read yet: the learner's typed problem (a follow-up) is confirmed against
        # this page (reference.confirm).
        return Routed(answer=transcribed(clarify(
            say("type_it", language, item=item_name(ref, language), page=page.printed_page_label or ""),
            reference,
        ), "failed", "text", page, "", None), reference=reference, vision=_vision(revision, page, ref, typed))  # fmt: skip
    # Not maths: search the book for the answer to the exercise's own question text.
    shown = {e.block.id for e in cited}
    return Routed(records=[e for e in records if e.block.id not in shown], query=segment,
                  reference=reference)  # fmt: skip


def vision_checks(text, expression):
    from services.api.vision_exercise import checks

    return checks(text, expression)


def transcribed(answer, status, method, page, text, expression, checks=(), models=(), ms=None):
    """Attach the transcription payload: how the problem was read and how far it is trusted."""
    from services.api.schemas import Transcription

    return answer.model_copy(update={"transcription": Transcription(
        status=status, problem_text=text or "", math_expression=expression, read_method=method,
        page_id=page.id if page is not None else "", printed_page=(page.printed_page_label or "") if page is not None else "",
        checks=list(checks), models=list(models), read_ms=ms,
    )})  # fmt: skip


def _vision(revision, page, ref: Ref, typed) -> tuple | None:
    """Read the item from the page image: maths books, a numbered question, nothing typed."""
    if typed or not ref.question or not is_maths_book(revision):
        return None
    return (revision, page, ref.question, ref.subquestion)


def plausible(text: str) -> bool:
    """Long enough to be an exercise item (6+ non-space characters) and maths-shaped (a digit
    or variable, or an operator)."""
    t = "".join((text or "").split())
    return len(t) >= 6 and bool(re.search(r"[0-9০-৯a-zA-Z]|[+\-−×÷*/^=<>²³]", t))


async def with_vision(routed: Routed, language: str, mode: str) -> Routed:
    """The page image read by local models, when configured. Always provisional: two reads
    agreeing is not proof, so the working is shown only when the reads agree and every check
    passes; otherwise the candidate is shown for the learner to confirm or correct, an item
    that needs its figure is marked failed, and a missing expression is never made up."""
    from services.api import vision_exercise

    if routed.vision is None or vision_exercise.endpoint() is None:
        return routed
    revision, page, question, sub = routed.vision
    result = await vision_exercise.read_page_item(revision, page.pdf_page_index, question, sub)
    if result.status == "which_part":
        answer = routed.answer.model_copy(update={"math": None, "text": say(
            "which_part", language, item=item_name(Ref(question=question), language),
            page=page.printed_page_label or "", parts=", ".join(result.parts))})  # fmt: skip
        return replace(routed, answer=answer)
    if result.cropped and result.expression:
        return _cropped_reading(routed, result, page, question, sub, language, mode)
    if not result.models:  # no PDF or renderer: the text-based answer stands
        return routed
    checks = [*vision_checks(result.problem_text, result.expression),
              {"name": "reads_agree", "passed": result.status == "agreed"},
              {"name": "labels_match", "passed": any(r.labels_match for r in result.reads)},
              {"name": "plausible", "passed": plausible(result.problem_text)}]  # fmt: skip
    item = item_name(Ref(question=question, subquestion=sub), language)
    label = page.printed_page_label or ""
    figure = not next(c["passed"] for c in checks if c["name"] == "no_figure_needed")
    base = routed.answer
    # Too short, not maths-shaped, or not the requested item: not a reading worth confirming.
    unusable = not all(c["passed"] for c in checks if c["name"] in ("labels_match", "plausible"))
    if result.expression is None or figure or unusable:
        key = "image_figure" if figure else None
        answer = base.model_copy(update={"math": None, "answer_status": "needs_clarification",
                                          **({"text": say(key, language, item=item, page=label)} if key else {})})  # fmt: skip
        answer = transcribed(answer, "failed", "page_image_local_model", page, result.problem_text,
                             None, checks, result.models, result.ms)  # fmt: skip
        return replace(routed, answer=answer)
    if all(c["passed"] for c in checks):
        answer = solved(result.expression, language, mode, (), routed.reference)
        text = say("image_read", language, item=item, page=label, problem=result.expression)
    else:
        answer = base.model_copy(update={"math": None})
        text = say("image_candidate", language, item=item, page=label, problem=result.expression)
    answer = answer.model_copy(update={
        "answer_status": "needs_clarification", "text": text,
        "limitations": [IMAGE_NOTE[language == "bn"]],
    })  # fmt: skip
    answer = transcribed(answer, "provisional", "page_image_local_model", page, result.problem_text,
                         result.expression, checks, result.models, result.ms)  # fmt: skip
    return replace(routed, answer=answer, problem=result.expression)


def _cropped_reading(routed: Routed, result, page, question, sub, language: str, mode: str):
    """One part read from its own crop. When the two reads agree the working is shown at once,
    stating what was read so the learner can check it; otherwise only the reading is shown."""
    item = item_name(Ref(question=question, subquestion=sub), language)
    label = page.printed_page_label or ""
    agreed = result.status == "agreed"
    checks = [{"name": "reads_agree", "passed": agreed}]
    if agreed:
        answer = solved(result.expression, language, mode, (), routed.reference)
    else:
        answer = routed.answer.model_copy(update={"math": None})
    key = "image_read" if agreed else "image_candidate"
    answer = answer.model_copy(update={
        "answer_status": "needs_clarification",
        "text": say(key, language, item=item, page=label, problem=result.expression),
        "limitations": [IMAGE_NOTE[language == "bn"]],
    })  # fmt: skip
    answer = transcribed(answer, "provisional", "page_image_local_model", page, result.problem_text,
                         result.expression, checks, result.models, result.ms)  # fmt: skip
    return replace(routed, answer=answer, problem=result.expression)


YES = re.compile(
    r"^\s*(?:yes|yeah|correct|confirm(?:ed)?|ok(?:ay)?|right|হ্যাঁ|হ্যা|ঠিক(?:\s*আছে)?|সঠিক|মিলেছে)\W*$",
    re.I,
)


def maths_follow_up(question: str, prior_answer, language: str):
    """A follow-up to a maths answer that is not itself a new problem ("explain step 2 more
    simply"): the same problem's verified work again, step by step. None otherwise."""
    from services.api.exercise import maths_problem

    if prior_answer is None or prior_answer.math is None or maths_problem(question, language):
        return None
    t = prior_answer.transcription
    if t is not None and t.status != "confirmed":
        return None  # a reading awaiting confirmation is never solved by a follow-up
    answer = solved(prior_answer.math.problem, language, "step_by_step", (), prior_answer.reference)
    return answer.model_copy(update={"transcription": t})


def confirm(question: str, prior_answer, language: str, mode: str):
    """The learner's follow-up to a provisional (or failed) transcription: "yes" confirms the
    reading as read; an (edited) expression is solved as typed. None if the turn is neither."""
    from services.api.exercise import maths_problem
    from services.api.vision_exercise import normalised

    t = getattr(prior_answer, "transcription", None)
    if t is None or t.status == "confirmed" or prior_answer.reference is None:
        return None
    expr = t.math_expression if YES.match(question) else maths_problem(question, language)
    if expr is None:
        return None
    same = t.math_expression is not None and normalised(expr) == normalised(t.math_expression)
    answer = solved(expr, language, mode, (), prior_answer.reference)
    ref = prior_answer.reference
    item = item_name(
        Ref(question=ref.question or None, subquestion=ref.subquestion or None), language
    )
    answer = answer.model_copy(
        update={"text": say("confirmed", language, item=item, page=ref.printed_page, problem=expr)}
    )
    page = type("P", (), {"id": t.page_id, "printed_page_label": t.printed_page})
    if same:
        return transcribed(answer, "confirmed", t.read_method, page, t.problem_text, expr,
                           [c.model_dump() for c in t.checks], t.models, t.read_ms)  # fmt: skip
    return transcribed(answer, "confirmed", "learner_typed", page, expr, expr,
                       [{"name": "parses", "passed": True}])  # fmt: skip


def _candidates(page_ids, pages, language: str) -> list[dict]:
    bn = language == "bn"
    out = []
    for pid in page_ids[:6]:
        p, c = pages[pid]
        pdf = f"PDF {p.pdf_page_index + 1}"
        label = f"{c.title} · {pdf.translate(EN_TO_BN) if bn else pdf}"
        out.append({"page_id": p.id, "printed_page": p.printed_page_label or "", "label": label})
    return out


def solved(problem: str, language: str, mode: str, cited=(), reference=None):
    """The maths engine's answer: the exercise's own excerpt (when the problem came from the
    page) with the worked solution, or the solution alone for a typed problem."""
    from services.api.grounding import make_citation
    from services.api.math_solver import explain
    from services.api.modes import study
    from services.api.schemas import Answer, MathWork

    work = MathWork.model_validate(explain(problem, language))
    note = [CHECK_NOTE[language == "bn"]]
    if cited:
        citations = [make_citation(e) for e in cited]
        answer = Answer(
            answer_status="grounded", text="\n\n".join(c.quote for c in citations),
            claims=[{"text": c.quote, "citation_ids": [c.id], "support_status": "excerpt_only"}
                    for c in citations],
            citations=citations, limitations=note, math=work, reference=reference,
        )  # fmt: skip
    else:
        answer = Answer(
            answer_status="not_found", text=say("solved", language, answer=work.final_answer),
            claims=[], citations=[], limitations=note, math=work, reference=reference,
        )  # fmt: skip
    return study(mode, answer, problem, language) if mode == "step_by_step" else answer


def indicators(answer) -> "Verification":  # noqa: F821
    """Flagship 4.2 verification, from the answer itself: the source is `verified` when every
    shown claim cites a verified excerpt, `unavailable` when no textbook source was used (a
    typed maths problem), else `insufficient`; the calculation is the maths check's result."""
    from services.api.schemas import Verification

    if answer.citations and answer.answer_status in ("grounded", "partial"):
        source = "verified"
    elif answer.math is not None and answer.reference is None:
        source = "unavailable"  # a typed problem: no textbook source was used
    else:
        source = "insufficient"
    if answer.math is not None:
        calculation = "verified" if answer.math.check.passed else "failed"
    elif (
        answer.answer_status == "needs_clarification"
        and answer.reference is not None
        and (answer.reference.question or answer.reference.exercise)
    ):
        calculation = "unavailable"
    else:
        calculation = "not_applicable"
    return Verification(source=source, calculation=calculation)


def verify_extras(answer, records) -> None:
    """Re-derive the flagship additions on every answer and replay. Raises ValueError."""
    from services.api.math_solver import MathInputError, explain

    if answer.math is not None:
        try:
            ok = any(answer.math.model_dump() == explain(answer.math.problem, lang)
                     for lang in ("en", "bn"))  # fmt: skip
        except MathInputError:
            ok = False
        if not ok:
            raise ValueError("maths work does not match the maths engine")
    t = answer.transcription
    if t is not None and answer.math is not None and t.math_expression is not None:
        from services.api.vision_exercise import normalised

        if normalised(t.math_expression) != normalised(answer.math.problem):
            raise ValueError("transcription does not match the maths shown")
    if t is not None and t.status == "failed" and answer.math is not None:
        raise ValueError("a failed transcription cannot carry maths")
    ref = answer.reference
    if ref is not None and ref.status == "resolved" and ref.page_id and records:
        if ref.page_id not in {e.page.id for e in records}:
            raise ValueError("reference names a page outside the scope")
    if ref is not None and ref.status == "resolved" and ref.chapter_id and records:
        if ref.chapter_id not in {e.chapter.id for e in records}:
            raise ValueError("reference names a chapter outside the scope")
    if answer.verification is not None and answer.verification != indicators(answer):
        raise ValueError("verification indicators do not match the answer")
    from services.api.generative_teacher import verify_generated

    verify_generated(answer)  # workstream H: answer kind, maths explanation, suggestions
    if answer.visualization is not None:
        try:
            from services.api.visualization import validate
        except ImportError:
            return
        if validate(answer.visualization.model_dump()) is None:
            raise ValueError("invalid visualization")


def without_intent(question: str) -> str:
    """The question with its intent phrase removed, for the search ("explain photosynthesis
    with an animation" searches like "explain photosynthesis")."""
    out = question
    for _, pattern in INTENTS:
        out = pattern.sub(" ", out)
    out = re.sub(
        r"\b(?:with|using|in|as)\s+(?:an?\s+)?(?=\s*$)|\b(?:first|আগে)\b", " ", out, flags=re.I
    )
    stripped = " ".join(out.split())
    return stripped if len(stripped) >= 3 else question


def visual(answer, question: str, language: str):
    """Illustrate verified work or a concept supported by the answer's own sources."""
    from services.api import visualization
    from services.api.schemas import Visualization

    if answer.math is not None:
        payload = visualization.for_math(answer.math.problem) if answer.math.check.passed else None
    elif answer.citations and answer.notice != "misconception":
        payload = visualization.for_concept(question, language)
        cited = " ".join(c.quote for c in answer.citations)
        if payload is not None and not visualization.describes(cited, payload["type"]):
            return None
    else:
        return None
    return Visualization.model_validate(payload) if payload else None
