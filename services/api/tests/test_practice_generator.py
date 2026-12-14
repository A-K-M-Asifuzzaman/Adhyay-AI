"""Local deterministic practice generator (flagship E) on self-written synthetic text that
imitates a textbook's format. No NCTB text."""

from services.api.practice_generator import BLANK, Block, generate, occurrences, problem, words

EN = [
    Block("en-b1", "Matter that has a fixed shape and a fixed volume is called a solid. "
          "Matter that takes the shape of its container is called a liquid.", "3"),
    Block("en-b2", "Matter that spreads out to fill any closed container is called a gas. "
          "A substance made of only one kind of atom is called an element.", "4"),
    Block("en-b3", "The change of a liquid into vapour at its surface is called evaporation. "
          "Two or more elements joined together in fixed amounts are called a compound.", "5"),
]  # fmt: skip
BN = [
    Block("bn-b1", "যে প্রক্রিয়ায় সবুজ উদ্ভিদ সূর্যের আলো ব্যবহার করে খাদ্য তৈরি করে তাকে "
          "সালোকসংশ্লেষণ বলে। যে প্রক্রিয়ায় জীবকোষে খাদ্য ভেঙে শক্তি উৎপন্ন হয় তাকে শ্বসন বলে।",
          "১২"),
    Block("bn-b2", "তরল পদার্থ তাপ পেয়ে বাষ্পে পরিণত হওয়ার প্রক্রিয়াকে বাষ্পীভবন বলে। "
          "বাষ্প ঠান্ডা হয়ে তরলে পরিণত হওয়ার প্রক্রিয়াকে ঘনীভবন বলে।", "১৩"),
    Block("bn-b3", "কঠিন পদার্থ সরাসরি বাষ্পে পরিণত হওয়ার প্রক্রিয়াকে ঊর্ধ্বপাতন বলা হয়।", "১৪"),
]  # fmt: skip


def check_items(report):
    assert report.items
    for item in report.items:
        c = item.candidate
        assert occurrences(c.sentence, c.term) == 1  # the evidence sentence proves the key
        assert BLANK in item.prompt and occurrences(c.stem.replace(BLANK, " "), c.term) == 0
        if item.kind == "mcq":
            assert len(set(item.options)) == 4 and c.term in item.options
            for d in item.options:
                if d != c.term:
                    assert occurrences(c.sentence, d) == 0


def test_english_chapter_gives_verified_mcq_and_fill_in():
    report = generate(EN)
    check_items(report)
    kinds = {(i.kind, i.candidate.term) for i in report.items}
    assert ("mcq", "solid") in kinds and ("fill_blank", "evaporation") in kinds
    assert all(i.candidate.language == "en" for i in report.items)


def test_bangla_chapter_gives_verified_mcq_and_fill_in():
    report = generate(BN)
    check_items(report)
    terms = {i.candidate.term for i in report.items if i.kind == "mcq"}
    assert {"সালোকসংশ্লেষণ", "শ্বসন", "বাষ্পীভবন", "ঘনীভবন", "ঊর্ধ্বপাতন"} <= terms
    assert all(i.prompt.startswith("বাক্যটি") for i in report.items if i.kind == "mcq")


def test_generation_is_deterministic():
    a, b = generate(BN + EN), generate(BN + EN)
    assert [(i.kind, i.prompt, i.options) for i in a.items] == [
        (i.kind, i.prompt, i.options) for i in b.items
    ]


def test_unverifiable_and_garbled_sentences_are_rejected():
    assert problem("A force of 10 N is called a large force on the cart.") == "numeric_or_formula"
    assert problem("The speed is v = s / t and is called the speed.") == "numeric_or_formula"
    assert problem("কঠিন পদার্থের ািভতর অণুগুলো খুব কাছাকাছি থাকে তাকে ঘনত্ব বলে।") == "ocr_garbled"
    assert problem("The cell কোষ is called the unit of life in biology.") == "mixed_script"
    assert problem("This is called a gas.") == "too_short"
    assert problem("What is the change of a liquid into vapour called?") == "not_statement"
    assert problem("Thrnkgs wrst the plnts is called a xkcdqz item here.") == "ocr_garbled"


def test_answer_repeated_in_the_sentence_is_rejected():
    report = generate([Block("x", "A gas that fills the room and moves freely is called a gas.")])
    assert not report.items and report.rejected["term_repeated"] == 1


def test_too_few_terms_gives_no_mcq_and_duplicates_are_dropped():
    one = Block("y", "Matter that spreads out to fill any closed container is called a gas.")
    report = generate([one, one])
    assert [i.kind for i in report.items] == ["fill_blank"]
    assert report.rejected["too_few_distractors"] == 1 and report.rejected["duplicate"] == 1


def test_a_term_used_in_the_same_frame_is_neither_distractor_nor_blank():
    """The chapter states the stem with "vaporisation" as well: that option would be correct
    too, and the blank has two answers."""
    synonym = Block(
        "s", "The change of a liquid into vapour at its surface is called vaporisation."
    )
    other = Block("t", "Matter that is made of tiny moving bits is called a particle.")
    report = generate(EN + [synonym, other])
    evaporation = [i for i in report.items if i.candidate.term == "evaporation"]
    assert all(i.kind == "mcq" for i in evaporation)
    assert all("vaporisation" not in i.options for i in evaporation)
    assert report.rejected["ambiguous_blank"] >= 1


def test_words_keep_bangla_vowel_signs():
    assert words("সালোকসংশ্লেষণ বলে।") == ["সালোকসংশ্লেষণ", "বলে"]


def test_english_article_does_not_give_the_answer_away():
    for item in generate(EN).items:
        before = item.candidate.sentence[: item.candidate.start].split()[-1:]
        if item.kind == "mcq" and before in (["a"], ["an"]):
            vowel = {o[0] in "aeiou" for o in item.options}
            assert len(vowel) == 1


def test_nli_check_drops_unclear_sentences_and_entailed_distractors():
    from services.api.practice_generator import Report, nli_check

    def entails(premise, hypothesis):
        if premise == hypothesis:
            return 0.2 if "solid" in premise else 0.95  # the "solid" sentence reads as unclear
        return 0.9 if "_____" not in hypothesis and "compound" in hypothesis else 0.1

    report = Report()
    items = generate(EN).items
    kept = nli_check(items, entails, report)
    assert all(i.candidate.term != "solid" for i in kept)
    assert all("compound" not in i.options or i.candidate.term == "compound" for i in kept)
    assert report.rejected["nli_unclear"] >= 1 and report.rejected["nli_distractor_entailed"] >= 1
    assert all("nli_self_entailed" in i.checks for i in kept)
