"""웹 내보내기 후처리: index.pck 를 내용 해시가 붙은 이름으로 바꾼다.

vercel.json 이 .pck 를 1년 immutable 로 캐시하므로, 파일 이름이 같으면
재방문자가 옛 게임 데이터를 계속 쓰게 된다. 내용이 바뀔 때마다 이름도 바뀌게 해 이를 막는다.

사용: Godot --headless --path . --export-release "Web" build/web/index.html
      python tools/postexport_web.py [build/web]
"""
import hashlib
import json
import re
import sys
from pathlib import Path

web = Path(sys.argv[1] if len(sys.argv) > 1 else "build/web")
html_path = web / "index.html"
src = web / "index.pck"
if not src.exists():
    sys.exit("index.pck 가 없습니다. 먼저 Web 내보내기를 실행하세요. (이미 처리한 빌드일 수 있습니다)")

digest = hashlib.sha256(src.read_bytes()).hexdigest()[:10]
name = f"index-{digest}.pck"
for old in web.glob("index-*.pck"):
    old.unlink()
dst = web / name
src.rename(dst)

text = html_path.read_text(encoding="utf-8")
m = re.search(r"const GODOT_CONFIG = (\{.*?\});", text)
if not m:
    sys.exit("index.html 에서 GODOT_CONFIG 를 찾지 못했습니다.")
cfg = json.loads(m.group(1))
sizes = {k: v for k, v in cfg.get("fileSizes", {}).items() if not k.endswith(".pck")}
sizes[name] = dst.stat().st_size
cfg["fileSizes"] = sizes
cfg["mainPack"] = name
text = text[: m.start(1)] + json.dumps(cfg, separators=(",", ":"), ensure_ascii=False) + text[m.end(1):]
with open(html_path, "w", encoding="utf-8", newline="") as f:
    f.write(text)
print(f"{src.name} -> {name} ({dst.stat().st_size:,} bytes)")
