"""NotoSansKR 가변 폰트를 웹용으로 줄인다.

- wght 축을 고정 굵기(기본 500 Medium)로 고정해 가변 테이블을 제거한다.
- KS X 1001 한글 2,350자 + 스크립트에 쓰인 모든 글자 + 영문·숫자·기본 기호만 남긴다.
- 원본은 tools/backup_fonts/ 에 한 번만 보관한다 (tools/ 는 .gdignore 로 내보내기 제외).

사용: python tools/subset_font.py [굵기]
필요: fonttools (pip install fonttools)
"""
import pathlib
import shutil
import sys

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = pathlib.Path(__file__).resolve().parent.parent
FONT = ROOT / "assets" / "fonts" / "NotoSansKR.ttf"
BACKUP = ROOT / "tools" / "backup_fonts" / "NotoSansKR-VF-original.ttf"
WEIGHT = int(sys.argv[1]) if len(sys.argv) > 1 else 500


def ksx1001_hangul() -> set[str]:
    chars = set()
    for hi in range(0xB0, 0xC9):
        for lo in range(0xA1, 0xFF):
            try:
                chars.add(bytes([hi, lo]).decode("euc-kr"))
            except UnicodeDecodeError:
                pass
    return chars


def script_chars() -> set[str]:
    chars = set()
    for p in list((ROOT / "scripts").rglob("*.gd")) + [ROOT / "project.godot"]:
        chars.update(p.read_text(encoding="utf-8"))
    return chars


def main() -> None:
    BACKUP.parent.mkdir(parents=True, exist_ok=True)
    if not BACKUP.exists():
        shutil.copy2(FONT, BACKUP)
    src = TTFont(str(BACKUP))
    if "fvar" in src:
        src = instancer.instantiateVariableFont(src, {"wght": WEIGHT})

    keep = ksx1001_hangul() | script_chars()
    keep |= {chr(c) for c in range(0x20, 0x7F)}          # ASCII
    keep |= {chr(c) for c in range(0xA0, 0x100)}         # Latin-1
    keep |= {chr(c) for c in range(0x3131, 0x318F)}      # 호환 자모 (ㅋㅋ, ㅠㅠ)
    keep |= {chr(c) for c in range(0x2000, 0x2070)}      # 일반 구두점
    keep |= {chr(c) for c in range(0x2190, 0x2200)}      # 화살표
    keep |= {chr(c) for c in range(0x2460, 0x24FF)}      # 원문자
    keep |= {chr(c) for c in range(0x25A0, 0x2700)}      # 도형·기호 (★ ♪ ● ▶)
    keep |= {chr(c) for c in range(0x3000, 0x3040)}      # CJK 구두점
    keep |= {chr(c) for c in range(0xFF01, 0xFF5F)}      # 전각 영숫자
    unicodes = sorted(ord(c) for c in keep if not c.isspace() or c == " ")

    opts = subset.Options()
    opts.layout_features = ["kern", "liga", "ccmp", "locl", "mark", "mkmk"]
    opts.name_IDs = ["*"]
    opts.notdef_outline = True
    opts.hinting = False
    sub = subset.Subsetter(opts)
    sub.populate(unicodes=unicodes)
    sub.subset(src)
    src.save(str(FONT))
    print(f"glyph codepoints: {len(unicodes)}  weight: {WEIGHT}")
    print(f"size: {BACKUP.stat().st_size:,} -> {FONT.stat().st_size:,} bytes")


if __name__ == "__main__":
    main()
