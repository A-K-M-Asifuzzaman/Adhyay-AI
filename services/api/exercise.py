"""Find an exercise, question and subquestion in a page's text, and the maths problem in it.

Pure text functions: the server runs them locally over the learner's own copy. NCTB layout:
an exercise header ("অনুশীলনী ২.১" / "Exercise 2.1"), numbered questions ("১।", "2.", "(3)")
and lettered or roman subquestions ("(ক)", "(b)", "(ii)"). Bangla digits map one-to-one to
ASCII, so offsets found in the translated text are offsets in the original.
"""

import re

from services.api.reference import BN_DIGITS, SUB

HEADER = re.compile(r"(?:অনুশীলনী|exercise)\s*[-:]?\s*(\d{1,2}(?:\.\d{1,2})?)?", re.I)
QUESTION_START = r"(?:^|\n|(?<=[।:?;.])\s)\s*(?:প্রশ্ন\s*|q\.?\s*)?\(?{n}\s*[.।):](?!\d)"
SUB_MARK = r"(?:[(\[]\s*{s}\s*[)\]]|(?:^|(?<=\s)){s}\))"
ANY_QUESTION = re.compile(QUESTION_START.format(n=r"\d{1,2}"), re.I | re.M)
ANY_SUB = re.compile(SUB_MARK.format(s=SUB), re.I | re.M)
EN_TO_BN = str.maketrans("0123456789", "০১২৩৪৫৬৭৮৯")


def _bn(s: str) -> str:
    return s.translate(EN_TO_BN)


def headers(text: str) -> list[tuple[int, int, str]]:
    """(start, end, number or "") of each exercise header."""
    t = text.translate(BN_DIGITS)
    return [(m.start(), m.end(), m.group(1) or "") for m in HEADER.finditer(t)]


def locate(
    text: str,
    exercise: str | None = None,
    question: str | None = None,
    sub: str | None = None,
) -> tuple[int, int] | None:
    """The (start, end) span of the exercise / question / subquestion, or None if any named
    part is not on this page. An exercise alone is its whole section."""
    t = text.translate(BN_DIGITS)
    start, end = 0, len(t)
    marks = headers(text)
    if exercise is not None:
        hit = [(s, e) for s, e, n in marks if n == exercise]
        if not hit:
            return None
        start = hit[0][1]
        end = next((s for s, _, _ in marks if s > start), len(t))
    if question is not None:
        m = re.compile(QUESTION_START.format(n=re.escape(question)), re.I | re.M).search(
            t, start, end
        )
        if m is None:
            return None
        nxt = ANY_QUESTION.search(t, m.end(), end)
        start, end = m.start(), nxt.start() if nxt else end
    if sub is not None:
        variants = {sub, sub.lower()}
        pattern = re.compile(
            "|".join(SUB_MARK.format(s=re.escape(v)) for v in variants), re.I | re.M
        )
        m = pattern.search(t, start, end)
        if m is None:
            return None
        nxt = ANY_SUB.search(t, m.end(), end)
        start, end = m.start(), nxt.start() if nxt else end
    if exercise is None and question is None and sub is None:
        return None
    return start, end


# A run that could be maths: digits, single letters, operators, brackets, relations.
RUN = re.compile(r"[0-9a-z+\-*/÷×^()=<>≤≥%.,;:\s²³−–·⁄]+")
# Two-letter words a school expression never uses as a product of variables.
WORDS = re.compile(r"\b(?:[a-z]*[^\W\d²³abcmnpqrstuvwxyz][a-z]*|by|an|am|at|as|to|pm|[a-z]{4,})\b")
# The item's own number or letter at its start: "১।", "2.", "(ক)", "b)".
MARKER = re.compile(
    rf"^\s*(?:(?:প্রশ্ন\s*|q\.?\s*)?\(?\d{{1,2}}\s*[.।):](?!\d)\s*)?(?:[(\[]\s*{SUB}\s*[)\]]|{SUB}\))?\s*",
    re.I,
)
VERBS = (("factorise ", re.compile(r"উৎপাদক|factori[sz]|\bfactor\b", re.I)),
         ("expand ", re.compile(r"বিস্তৃত|\bexpand", re.I)))  # fmt: skip
OPERATOR = re.compile(r"[+\-*/÷×^=<>≤≥%−–·⁄]")


def problems(text: str) -> list[str]:
    """Candidate maths problems in free text, longest first: the runs of maths characters
    once words are taken out. A run needs an explicit operator or relation."""
    from services.api.math_solver import DIGITS

    t = MARKER.sub("", text.translate(DIGITS).lower())
    t = re.sub(r"%\s*(?:of|এর)\s+", "% * ", t)  # "20% of 150"
    t = re.sub(r"\s(?:and|এবং|ও)\s", ", ", t)  # two equations
    t = WORDS.sub("|", t)
    t = re.sub(r"[^\x00-\x7f²³−–·⁄÷×≤≥]+", "|", t)  # Bangla words and other scripts
    t = re.sub(r"[:;]\s", "|", t)  # "solve: 2x + 3 = 7" (a ratio "3:4" has no space)
    runs = {" ".join(MARKER.sub("", r).strip(" .,;:\n").split()) for r in RUN.findall(t)}
    runs = [r for r in runs if OPERATOR.search(r) and re.search(r"[0-9a-z]", r)]
    return sorted(runs, key=len, reverse=True)


def maths_problem(text: str, language: str = "en", only: bool = False) -> str | None:
    """The problem the maths engine can solve in this text: a school formula stated in words,
    else the longest solvable run. None if nothing parses."""
    from services.api.math_solver import MathInputError, MAX_INPUT, formula, solve

    stated = " ".join(MARKER.sub("", text).split())
    if len(stated) <= MAX_INPUT:
        try:
            if formula(stated, language) is not None:
                return stated
        except MathInputError:
            pass
    verbs = [v for v, pattern in VERBS if pattern.search(text)]
    if only:  # several solvable problems (a question's parts): none is chosen
        found = [p for run in problems(text) if (p := maths_problem(run, language)) is not None]
        return found[0] if len(found) == 1 else None
    for run in problems(text):
        for candidate in [v + run for v in verbs] + [run]:
            if len(candidate) > MAX_INPUT:
                continue
            try:
                solve(candidate, language)
            except (MathInputError, ZeroDivisionError, ValueError, TypeError, AttributeError):
                continue
            return candidate
    return None
