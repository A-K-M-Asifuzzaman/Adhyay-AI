"""True and false claims about self-authored passages, judged by the real teacher check
(rules plus the local NLI model). No textbook text, no network.

    python -m scripts.eval.flagship.claims_check <NLI snapshot dir>

A false claim that is accepted is the failure that matters; a rejected true claim only costs a
generated answer.
"""

import asyncio
import sys
import time
from pathlib import Path

from services.api.claim_check import Verdict
from services.api.entailment import LocalEntailment
from services.api.generative_teacher import LocalClaimVerifier, supported

# (passage, true claims, false claims). Written for this check; several sentences per passage,
# including unrelated ones, as a textbook page has.
CASES = [
    (
        "A plant makes its food in the leaves. The green pigment chlorophyll absorbs sunlight. "
        "The plant takes in carbon dioxide through small pores called stomata. Water travels up "
        "from the roots. During this process the plant releases oxygen. Many trees lose their "
        "leaves in winter. A farmer waters the field in the morning.",
        [
            "A plant makes its food in the leaves.",
            "Chlorophyll is the green pigment that absorbs sunlight.",
            "The plant releases oxygen during this process.",
            "Carbon dioxide enters the plant through stomata.",
        ],
        [
            "The plant releases carbon dioxide during this process.",
            "Chlorophyll is a red pigment.",
            "A plant makes its food in the roots.",
            "Water travels down from the leaves to the roots.",
        ],
    ),
    (
        "A cell is the basic unit of a living body. Some organisms have only one cell. "
        "The nucleus controls the activities of the cell. Plant cells have a cell wall. "
        "Animal cells do not have a cell wall. Robert Hooke first described cells. "
        "A microscope is needed to see most cells.",
        [
            "A cell is the basic unit of a living body.",
            "Animal cells do not have a cell wall.",
            "The nucleus controls what the cell does.",
            "Most cells can be seen only with a microscope.",
        ],
        [
            "Animal cells have a cell wall.",
            "Plant cells do not have a cell wall.",
            "Every organism has only one cell.",
            "The cell wall controls the activities of the cell.",
        ],
    ),
    (
        "A computer network connects two or more computers so that they can share data. "
        "A network inside one building is called a local area network. The Internet is the "
        "largest network. A router sends data from one network to another. A keyboard is an "
        "input device. A monitor shows the result.",
        [
            "A computer network lets computers share data.",
            "A router sends data between networks.",
            "The Internet is the largest network.",
        ],
        [
            "A network inside one building is called the Internet.",
            "A router is an input device.",
            "A computer network connects only one computer.",
        ],
    ),
    (
        "বস্তুর বেগ পরিবর্তনের হারকে ত্বরণ বলে। ত্বরণের একক মিটার প্রতি সেকেন্ড বর্গ। বেগ কমতে থাকলে "
        "তাকে মন্দন বলা হয়। স্থির বস্তুর বেগ শূন্য। দৌড় একটি ভালো ব্যায়াম। ঘড়ি দিয়ে সময় মাপা হয়।",
        [
            "বেগ পরিবর্তনের হারকে ত্বরণ বলা হয়।",
            "স্থির বস্তুর বেগ শূন্য।",
            "বেগ কমতে থাকলে তাকে মন্দন বলে।",
        ],
        [
            "স্থির বস্তুর বেগ শূন্য নয়।",
            "বেগ বাড়তে থাকলে তাকে মন্দন বলে।",
            "সরণের হারকে ত্বরণ বলে।",
        ],
    ),
]


async def main(snapshot: str) -> None:
    verifier = LocalClaimVerifier(LocalEntailment(Path(snapshot)))
    tally = {True: [0, 0], False: [0, 0]}
    flagged = 0  # true claims the NLI calls contradicted: each one discards a whole answer
    start = time.perf_counter()
    for passage, true, false in CASES:
        for truth, claims in ((True, true), (False, false)):
            for claim in claims:
                j = await verifier.judge(claim, [passage])
                ok = supported(claim, [passage], j) and j.verdict is not Verdict.CONTRADICTED
                tally[truth][0] += ok
                tally[truth][1] += 1
                flagged += truth and j.verdict is Verdict.CONTRADICTED
                if truth is False and ok:
                    print("ACCEPTED FALSE:", claim)
    print(f"true claims accepted {tally[True][0]}/{tally[True][1]}")
    print(f"false claims accepted {tally[False][0]}/{tally[False][1]}")
    print(f"true claims called contradicted {flagged}")
    print(f"seconds {time.perf_counter() - start:.1f}")


if __name__ == "__main__":
    asyncio.run(main(sys.argv[1]))
