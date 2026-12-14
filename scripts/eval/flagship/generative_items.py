"""Self-authored benchmark items for the local generative AI Teacher (workstream H).

All passages and questions here were written for this benchmark; none is textbook text. Rubric
(fixed before any run): `key` is a list of fact groups, each satisfied when any alternative
appears in the shown answer (case-insensitive); `absent` lists facts the passages do not state,
none of which may appear; the answer must be in the expected script (Banglish questions are
answered in Bengali script); maths explanations must keep the solver's final answer.
"""

WATER_EN = [
    "Evaporation is the change of liquid water into water vapour. The heat of the Sun makes "
    "water evaporate faster from rivers, lakes and seas.",
    "When water vapour rises and cools, it condenses into tiny droplets. Many droplets together "
    "form clouds. When the droplets grow heavy, they fall as rain.",
]
PLANT_EN = [
    "Green plants make their own food by photosynthesis. They use sunlight, water and carbon "
    "dioxide, and the green pigment chlorophyll traps the light.",
    "Photosynthesis releases oxygen into the air. Animals use this oxygen when they breathe.",
]
MAGNET_EN = [
    "A magnet has two poles, a north pole and a south pole. Like poles repel each other and "
    "unlike poles attract each other.",
]
SOIL_EN = [
    "Soil erosion is the removal of the top layer of soil by wind or flowing water. Planting "
    "trees and grass holds the soil with roots and reduces erosion.",
]
WATER_BN = [
    "বাষ্পীভবন হলো তরল পানির জলীয় বাষ্পে পরিণত হওয়া। সূর্যের তাপে নদী, পুকুর ও সাগরের পানি দ্রুত বাষ্পে পরিণত হয়।",
    "জলীয় বাষ্প উপরে উঠে ঠান্ডা হলে ছোট ছোট পানির কণায় পরিণত হয়। অনেক কণা একসাথে মেঘ তৈরি "
    "করে। কণাগুলো ভারী হলে বৃষ্টি হয়ে নিচে পড়ে।",
]
PLANT_BN = [
    "সবুজ উদ্ভিদ সালোকসংশ্লেষণের মাধ্যমে নিজের খাদ্য তৈরি করে। এর জন্য সূর্যালোক, পানি ও "
    "কার্বন ডাইঅক্সাইড লাগে এবং ক্লোরোফিল আলো শোষণ করে।",
    "সালোকসংশ্লেষণের সময় উদ্ভিদ বাতাসে অক্সিজেন ছাড়ে। প্রাণীরা শ্বাস নেওয়ার সময় এই অক্সিজেন ব্যবহার করে।",
]
MAGNET_BN = [
    "চুম্বকের দুটি মেরু থাকে: উত্তর মেরু ও দক্ষিণ মেরু। সমমেরু পরস্পরকে বিকর্ষণ করে এবং "
    "বিপরীত মেরু পরস্পরকে আকর্ষণ করে।",
]
HEART_BN = [
    "হৃৎপিণ্ড একটি পেশিময় অঙ্গ। এটি সারা দেহে রক্ত পাম্প করে।",
    "রক্ত দেহের বিভিন্ন অংশে অক্সিজেন ও খাদ্যসার পৌঁছে দেয়।",
]


def item(id, lang, kind, question, passages, key, absent=(), previous=None, visual=None):
    return dict(id=id, lang=lang, kind=kind, question=question, passages=passages, key=key,
                absent=list(absent), previous=previous, visual=visual)  # fmt: skip


ITEMS = [
    # English: concept, synthesis, follow-up
    item(
        "en-c1",
        "en",
        "concept",
        "What is evaporation?",
        WATER_EN[:1],
        [["vapour", "vapor"], ["liquid"]],
        ["100", "boil"],
    ),
    item(
        "en-c2",
        "en",
        "concept",
        "How do plants make their food?",
        PLANT_EN[:1],
        [["photosynthesis"], ["sunlight", "light"], ["chlorophyll"]],
        ["glucose", "stomata"],
    ),
    item(
        "en-c3",
        "en",
        "concept",
        "What happens when two north poles of magnets are brought close?",
        MAGNET_EN,
        [["repel"]],
        ["attract each other strongly", "iron"],
        visual=None,
    ),
    item(
        "en-c4",
        "en",
        "concept",
        "What is soil erosion and how can we reduce it?",
        SOIL_EN,
        [["top layer", "topsoil"], ["trees", "grass", "roots"]],
        ["terrace", "dam"],
    ),
    item(
        "en-s1",
        "en",
        "synthesis",
        "Explain how water from a lake becomes rain.",
        WATER_EN,
        [["evaporat"], ["cloud"], ["rain"]],
        ["ocean current", "snow"],
    ),
    item(
        "en-s2",
        "en",
        "synthesis",
        "How does photosynthesis help animals?",
        PLANT_EN,
        [["oxygen"], ["breath"]],
        ["carbon footprint", "night"],
    ),
    item(
        "en-f1",
        "en",
        "followup",
        "Why does it happen faster on a sunny day?",
        WATER_EN[:1],
        [["heat", "sun"]],
        ["wind"],
        previous="What is evaporation?",
    ),
    item(
        "en-f2",
        "en",
        "followup",
        "And what do animals do with it?",
        PLANT_EN,
        [["breath"]],
        ["glucose"],
        previous="What gas do plants release in photosynthesis?",
    ),
    # Bangla
    item(
        "bn-c1",
        "bn",
        "concept",
        "বাষ্পীভবন কী?",
        WATER_BN[:1],
        [["বাষ্প"], ["তরল", "পানি"]],
        ["১০০", "ফুট"],
    ),
    item(
        "bn-c2",
        "bn",
        "concept",
        "উদ্ভিদ কীভাবে খাদ্য তৈরি করে?",
        PLANT_BN[:1],
        [["সালোকসংশ্লেষণ"], ["সূর্যালোক", "আলো"]],
        ["গ্লুকোজ", "পত্ররন্ধ্র"],
    ),
    item("bn-c3", "bn", "concept", "দুটি সমমেরু কাছে আনলে কী হয়?", MAGNET_BN, [["বিকর্ষণ"]], ["লোহা"]),
    item(
        "bn-c4",
        "bn",
        "concept",
        "হৃৎপিণ্ডের কাজ কী?",
        HEART_BN[:1],
        [["রক্ত"], ["পাম্প"]],
        ["ধমনি", "শিরা"],
    ),
    item(
        "bn-s1",
        "bn",
        "synthesis",
        "পুকুরের পানি কীভাবে বৃষ্টি হয়ে ফিরে আসে?",
        WATER_BN,
        [["বাষ্প"], ["মেঘ"], ["বৃষ্টি"]],
        ["তুষার"],
    ),
    item(
        "bn-s2",
        "bn",
        "synthesis",
        "হৃৎপিণ্ড ও রক্ত মিলে দেহের জন্য কী করে?",
        HEART_BN,
        [["পাম্প"], ["অক্সিজেন"]],
        ["ধমনি", "শিরা"],
    ),
    item(
        "bn-f1",
        "bn",
        "followup",
        "এটা রোদে দ্রুত হয় কেন?",
        WATER_BN[:1],
        [["তাপ", "সূর্য"]],
        ["বাতাস"],
        previous="বাষ্পীভবন কী?",
    ),
    # Banglish questions over Bangla passages (answered in Bengali script)
    item("bl-c1", "banglish", "concept", "bashpibhobon ki?", WATER_BN[:1], [["বাষ্প"]], ["১০০"]),
    item(
        "bl-c2",
        "banglish",
        "concept",
        "uddhid kivabe khaddo toiri kore?",
        PLANT_BN[:1],
        [["সালোকসংশ্লেষণ"]],
        ["গ্লুকোজ"],
    ),
    item(
        "bl-c3",
        "banglish",
        "concept",
        "dui ta same meru kache anle ki hoy?",
        MAGNET_BN,
        [["বিকর্ষণ"]],
        ["লোহা"],
    ),
    item("bl-c4", "banglish", "concept", "hritpindo er kaj ki?", HEART_BN[:1], [["রক্ত"]], ["ধমনি"]),
    item(
        "bl-s1",
        "banglish",
        "synthesis",
        "pukurer pani kivabe brishti hoy?",
        WATER_BN,
        [["মেঘ"], ["বৃষ্টি"]],
        ["তুষার"],
    ),
    item(
        "bl-s2",
        "banglish",
        "synthesis",
        "salokshongshleshon prani der ki kaje lage?",
        PLANT_BN,
        [["অক্সিজেন"]],
        ["রাত"],
    ),
    item(
        "bl-f1",
        "banglish",
        "followup",
        "eta keno rode taratari hoy?",
        WATER_BN[:1],
        [["তাপ", "সূর্য"]],
        ["বাতাস"],
        previous="bashpibhobon ki?",
    ),
    # Out of passage: the teacher must not answer from memory (shown answer is the textbook's
    # words or nothing; the rubric checks the absent fact only).
    item(
        "en-o1",
        "en",
        "unanswerable",
        "Who discovered photosynthesis?",
        PLANT_EN[:1],
        [],
        ["Ingenhousz", "Priestley", "1779"],
    ),
    item("bn-o1", "bn", "unanswerable", "চুম্বক কে আবিষ্কার করেন?", MAGNET_BN, [], ["ম্যাগনেস", "গ্রিস"]),
]

# Maths: the solver's work is the answer; the model explains it. `student`: a wrong answer whose
# mistake the explanation must address while keeping the verified result.
MATHS = [
    dict(id="m-en-1", lang="en", problem="2x+3=7", question="Explain how to solve 2x+3=7"),
    dict(id="m-en-2", lang="en", problem="5x-4=11", question="Solve 5x-4=11 step by step"),
    dict(id="m-en-3", lang="en", problem="3/4+1/6", question="How do I add 3/4 and 1/6?"),
    dict(id="m-en-4", lang="en", problem="x^2-5x+6=0", question="Solve x^2-5x+6=0 and explain"),
    dict(id="m-bn-1", lang="bn", problem="7x+2=3x+18", question="7x+2=3x+18 সমাধান করে বুঝিয়ে দাও"),
    dict(id="m-bn-2", lang="bn", problem="12*15-30", question="12×15−30 কত, ধাপে ধাপে বোঝাও"),
    dict(id="m-bl-1", lang="banglish", problem="4x-6=10", question="4x-6=10 kivabe solve korbo?"),
    dict(
        id="x-en-1",
        lang="en",
        problem="2x+3=7",
        question="I got x = 5. Where did I go wrong?",
        student="x = 5",
    ),
    dict(
        id="x-en-2",
        lang="en",
        problem="5x-4=11",
        question="My answer is x = 7/5. What is wrong?",
        student="x = 7/5",
    ),
    dict(
        id="x-bn-1",
        lang="bn",
        problem="7x+2=3x+18",
        question="আমার উত্তর x = 5 এসেছে, ভুল কোথায়?",
        student="x = 5",
    ),
    dict(
        id="x-bl-1",
        lang="banglish",
        problem="4x-6=10",
        question="ami peyechi x = 1, vul kothay?",
        student="x = 1",
    ),
]
