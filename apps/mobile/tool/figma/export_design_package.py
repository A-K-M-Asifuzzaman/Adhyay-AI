"""Export the Figma-ready screen renders from the reviewed golden images (Aurora Forest).

    python3 apps/mobile/tool/figma/export_design_package.py

Writes docs/design/figma/screens/<flow>/<screen>__<variant>.png and screens/index.json.
Design tokens are exported from the running theme by
test/design/figma_tokens_export_test.dart (tokens/aurora-forest.tokens.json).
This is an import package, not a Figma file. See MANUAL-TRANSFER-GUIDE.md.
"""

import json
import shutil
from pathlib import Path

APP = Path(__file__).parents[2]
ROOT = APP.parents[1]
OUT = ROOT / "docs/design/figma"
THEME = APP / "lib/app/theme"


def screens() -> list[dict]:
    """Golden renders, grouped by user flow. Goldens are reviewed baselines from the tests."""
    flows = {
        "01-auth": ["b2_sign-in"],
        "02-onboarding": ["b2_choose"],
        "03-home": ["home"],
        "04-learn": ["learn"],
        "05-reader": ["reader", "reader-pdf-only"],
        "06-teacher": ["teacher-answer", "source-citation", "teacher-checked-state", "teacher-textbook-state", "teacher-unavailable-state", "teacher-limit-state"],
        "07-practice": ["b2_practice", "b2_practice-question", "b2_practice-result"],
        "08-progress": ["b2_progress"],
        "09-photo": ["b2_photo"],
        "10-profile": ["b2_profile"],
    }
    gold = APP / "test/visual/goldens"
    index = []
    for flow, prefixes in flows.items():
        for png in sorted(gold.glob("*.png")):
            screen, _, variant = png.stem.rpartition("_") if "_" in png.stem else (png.stem, "", "")
            if not any(png.stem.startswith(p + "_") for p in prefixes):
                continue
            prefix = max((p for p in prefixes if png.stem.startswith(p + "_")), key=len)
            variant = png.stem[len(prefix) + 1 :]
            dest = OUT / "screens" / flow / f"{prefix.removeprefix('b2_')}__{variant}.png"
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(png, dest)
            index.append(
                {
                    "flow": flow,
                    "screen": prefix.removeprefix("b2_"),
                    "variant": variant,
                    "file": str(dest.relative_to(OUT)),
                    "source": str(png.relative_to(ROOT)),
                }
            )
    return index


def main() -> None:
    # Tokens come from the running theme: test/design/figma_tokens_export_test.dart.
    if (OUT / "screens").exists():
        shutil.rmtree(OUT / "screens")
    index = screens()
    (OUT / "screens/index.json").write_text(json.dumps(index, indent=1) + "\n")
    print(f"screens: {len(index)}")


if __name__ == "__main__":
    main()
