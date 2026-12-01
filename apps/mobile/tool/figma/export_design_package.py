"""Export a Figma-ready design package from the Jamdani source of truth (the Flutter code).

    python3 apps/mobile/tool/figma/export_design_package.py

Writes docs/design/figma/:
  tokens/jamdani.day.tokens.json, jamdani.night.tokens.json   W3C design-token (DTCG) files,
      one per mode: colour, spacing, radius, border and typography, parsed from
      lib/app/theme/palette.dart and theme.dart, never typed by hand
  vectors/*.svg                                               editable motif vectors
  screens/<flow>/<screen>__<variant>.png                      reviewed golden renders
  screens/index.json                                          what each image is
This is an import package, not a Figma file. See MANUAL-TRANSFER-GUIDE.md.
"""

import json
import re
import shutil
from pathlib import Path

APP = Path(__file__).parents[2]
ROOT = APP.parents[1]
OUT = ROOT / "docs/design/figma"
THEME = APP / "lib/app/theme"


def palette(mode: str) -> dict[str, str]:
    text = (THEME / "palette.dart").read_text()
    block = re.search(rf"static const {mode} = AdhyayPalette\((.*?)\n  \);", text, re.S)[1]
    out = {}
    for name, argb in re.findall(r"(\w+): Color\(0x([0-9A-Fa-f]{8})\)", block):
        out[name] = "#" + argb[2:].upper()
    regions = re.search(r"regions: \[(.*?)\]", block, re.S)[1]
    for i, argb in enumerate(re.findall(r"0x([0-9A-Fa-f]{8})", regions), 1):
        out[f"region{i}"] = "#" + argb[2:].upper()
    return out


def constants(cls: str) -> dict[str, float]:
    text = (THEME / "theme.dart").read_text()
    body = re.search(rf"abstract final class {cls} \{{(.*?)\n\}}", text, re.S)[1]
    return {k: float(v) for k, v in re.findall(r"static const (\w+) = ([\d.]+);", body)}


def typography() -> dict[str, dict]:
    text = (THEME / "theme.dart").read_text()
    styles = {}
    for name, fn, size, height, rest in re.findall(
        r"(\w+): (_display|_style)\(([\d.]+), ([\d.]+),([^)]*)\)", text
    ):
        weight = re.search(r"FontWeight\.w(\d+)", rest)
        styles[name] = {
            "fontFamily": "Anek Bangla"
            if fn == "_display"
            else "Inter (Noto Sans Bengali for Bangla)",
            "fontSize": float(size),
            "lineHeight": float(height),
            "fontWeight": int(weight[1]) if weight else 800,
        }
    styles["reading"] = {
        "fontFamily": "Tiro Bangla",
        "fontSize": 19.0,
        "lineHeight": 1.75,
        "fontWeight": 400,
    }
    return styles


def tokens(mode: str) -> dict:
    colours = palette("light" if mode == "day" else "dark")
    return {
        "$description": f"Jamdani {mode.title()} — generated from apps/mobile/lib/app/theme",
        "color": {k: {"$type": "color", "$value": v} for k, v in colours.items()},
        "space": {
            k: {"$type": "dimension", "$value": f"{v:g}px"} for k, v in constants("Space").items()
        },
        "radius": {
            k: {"$type": "dimension", "$value": f"{v:g}px"} for k, v in constants("Radii").items()
        },
        "border": {
            "signature": {"$type": "dimension", "$value": "1.5px", "$description": "ink outline"},
            "inkShadowDepth": {
                "$type": "dimension",
                "$value": "4px",
                "$description": "hard, unblurred shadow in color.ink, y offset only",
            },
        },
        "control": {
            "buttonMinHeight": {"$type": "dimension", "$value": "52px"},
            "tapTargetMin": {"$type": "dimension", "$value": "48px"},
            "navigationBarHeight": {"$type": "dimension", "$value": "72px"},
        },
        "typography": {
            k: {
                "$type": "typography",
                "$value": {
                    "fontFamily": v["fontFamily"],
                    "fontSize": f"{v['fontSize']:g}px",
                    "lineHeight": v["lineHeight"],
                    "fontWeight": v["fontWeight"],
                },
            }
            for k, v in typography().items()
        },
    }


SVG = {
    "diamond-knot.svg": '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="M12 2 22 12 12 22 2 12Z" fill="#FFB81C" stroke="#16113A" stroke-width="1.5"/></svg>',
    "diamond-knot-open.svg": '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="M12 3 21 12 12 21 3 12Z" fill="none" stroke="#FFB81C" stroke-width="2"/></svg>',
    "woven-band.svg": '<svg xmlns="http://www.w3.org/2000/svg" width="160" height="16" viewBox="0 0 160 16"><line x1="0" y1="8" x2="160" y2="8" stroke="#FFB81C" stroke-width="1.5"/>'
    + "".join(
        f'<path d="M{8 + i * 20} 2 {14 + i * 20} 8 {8 + i * 20} 14 {2 + i * 20} 8Z" fill="{"#FFB81C" if i % 2 == 0 else "#F6F1E6"}" stroke="#FFB81C" stroke-width="1.5"/>'
        for i in range(8)
    )
    + "</svg>",
    "hero-diamond-field.svg": '<svg xmlns="http://www.w3.org/2000/svg" width="360" height="200" viewBox="0 0 360 200"><rect width="360" height="200" rx="22" fill="#1E1758"/>'
    + "".join(
        f'<path d="M{x} {y - r} {x + r} {y} {x} {y + r} {x - r} {y}Z" fill="none" stroke="#3A2F86" stroke-width="1.2"/>'
        for row, y in enumerate(range(10, 200, 20))
        for x in range(10 + (row % 2) * 10, 360, 20)
        if (r := max(0, round(6 * min(1, (x / 360 + y / 200) - 0.8)))) > 0
    )
    + "</svg>",
}


def screens() -> list[dict]:
    """Golden renders, grouped by user flow. Goldens are reviewed baselines from the tests."""
    flows = {
        "01-auth": ["b2_sign-in"],
        "02-onboarding": ["b2_choose"],
        "03-home": ["home"],
        "04-learn": ["learn"],
        "05-reader": ["reader", "reader-pdf-only"],
        "06-teacher": ["teacher-answer", "source-citation"],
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
    (OUT / "tokens").mkdir(parents=True, exist_ok=True)
    (OUT / "vectors").mkdir(parents=True, exist_ok=True)
    for mode in ("day", "night"):
        (OUT / f"tokens/jamdani.{mode}.tokens.json").write_text(
            json.dumps(tokens(mode), indent=2, ensure_ascii=False) + "\n"
        )
    for name, svg in SVG.items():
        (OUT / "vectors" / name).write_text(svg + "\n")
    if (OUT / "screens").exists():
        shutil.rmtree(OUT / "screens")
    index = screens()
    (OUT / "screens/index.json").write_text(json.dumps(index, indent=1) + "\n")
    print(f"tokens: 2 modes; vectors: {len(SVG)}; screens: {len(index)}")


if __name__ == "__main__":
    main()
