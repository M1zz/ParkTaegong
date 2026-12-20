#!/usr/bin/env python3
"""마케팅 스크린샷 생성: HTML → 헤드리스 Chrome. 언어마다 docs/screenshots/marketing/<스토어 로케일>/ 에 1242x2688 로 낸다.

사용법: python3 scripts/make_marketing_screenshots.py [언어 ...]     (없으면 전부)
원본은 scripts/capture_screenshots.sh 가 docs/screenshots/raw/<언어>/ 에 찍어 둔 것을 쓴다.

슬라이드마다 layout 이 다르다:
  hero-bleed  : 헤드라인 상단 중앙 + 정면 대형 폰, 하단 블리드
  left-text   : 좌측 정렬 텍스트 + 오른쪽으로 기운 폰
  text-bottom : 폰 상단 + 텍스트 하단
  flat-rotate : 평면 회전(-6°) 폰, 하단 블리드
  dark        : 더 어두운 바탕 + 정면 폰
"""
import subprocess, sys, pathlib, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
RAW = ROOT / "docs" / "screenshots" / "raw"
OUT = ROOT / "docs" / "screenshots" / "marketing"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
W, H = 1242, 2688            # 제출 규격
DW, DH = 1284, 2778          # 배치를 잡은 크기. 비율이 같아 통째로 줄여 그린다.
STORE = {"en": "en-US"}      # 앱 언어 → 스토어 로케일

# (원본, 배치, 헤드라인, 보조 문장) — 헤드라인은 그 장의 화면에 실제로 보이는 것만 말한다.
SHOTS = {
    "ko": [
        ("01-ready.png",      "hero-bleed",  "아이폰이<br>낚싯대가 됩니다", "손목을 휙 던지면 캐스팅"),
        ("02-fight.png",      "left-text",   "차고 나가면 버티고<br>잦아들면 감기", "릴은 손가락으로 돌려 감습니다"),
        ("03-landed.png",     "text-bottom", "묵직한 한 마리", "올라온 오징어를 돌려 볼 수 있어요"),
        ("06-sea.png",        "hero-bleed",  "오늘 바다를 읽고<br>채비 고르기", "열여섯 어종이 저마다 다른 채비에 물어요"),
        ("05-shop.png",       "flat-rotate", "잡은 것을 팔아<br>새 채비로", "상점에 62가지가 기다립니다"),
        ("07-log.png",        "dark",        "이달의 박태공에<br>도전하세요", "그달 가장 무거운 다섯 마리로 겨룹니다"),
        ("04-underwater.png", "flat-rotate", "물속이 보이는<br>연습 모드", "에기와 오징어의 움직임을 눈으로 익히세요"),
    ],
    "en": [
        ("01-ready.png",      "hero-bleed",  "Your iPhone<br>is the rod", "Flick your wrist to cast"),
        ("02-fight.png",      "left-text",   "Hold when it runs,<br>wind when it eases", "Turn the reel with your finger"),
        ("03-landed.png",     "text-bottom", "Land a heavy one", "Turn your catch around and take a look"),
        ("06-sea.png",        "hero-bleed",  "Read the sea,<br>pick your rig", "Sixteen species, each with its own taste"),
        ("05-shop.png",       "flat-rotate", "Sell your catch,<br>buy new tackle", "62 pieces are waiting in the shop"),
        ("07-log.png",        "dark",        "Be the Angler<br>of the Month", "Your five heaviest catches, weighed together"),
        ("04-underwater.png", "flat-rotate", "Look under<br>the water", "Practice mode shows the lure and the squid"),
    ],
}

BASE_CSS = f"""
* {{ margin:0; padding:0; box-sizing:border-box; }}
html,body {{ width:{W}px; height:{H}px; overflow:hidden; background:#06202c; }}
.page {{ width:{DW}px; height:{DH}px; zoom:{W / DW}; position:relative; overflow:hidden;
  background:radial-gradient(1400px 1100px at 30% 12%, #1c6f86 0%, rgba(28,111,134,0) 70%), linear-gradient(#0d4154, #06202c);
  font-family:-apple-system, "SF Pro Display", "Apple SD Gothic Neo", sans-serif; }}
.headline {{ font-size:104px; font-weight:800; color:#f4fbfd; letter-spacing:-2px; line-height:1.22; word-break:keep-all; }}
.sub {{ font-size:50px; font-weight:500; color:#9cc6d1; letter-spacing:-1px; line-height:1.35; word-break:keep-all; }}
.phone {{ background:#101417; border-radius:116px; border:3px solid #3a4348; padding:25px;
  box-shadow: 60px 90px 120px rgba(0,0,0,.45), 20px 30px 50px rgba(0,0,0,.3); }}
.phone img {{ width:100%; display:block; border-radius:92px; }}
"""

LAYOUTS = {
    "hero-bleed": """
.headline { text-align:center; margin-top:250px; padding:0 70px; }
.sub { text-align:center; margin-top:48px; padding:0 70px; }
.wrap { display:flex; justify-content:center; margin-top:130px; }
.phone { width:1000px; }
""",
    "left-text": """
.headline { text-align:left; margin:250px 0 0 100px; font-size:96px; }
.sub { text-align:left; margin:44px 0 0 104px; }
.wrap { perspective:2600px; perspective-origin:30% 30%; position:absolute; left:300px; top:1010px; }
.phone { width:840px; transform:rotateY(16deg) rotateX(2deg); }
""",
    "text-bottom": """
.wrap { perspective:2800px; perspective-origin:50% 40%; display:flex; justify-content:center; margin-top:170px; }
.phone { width:880px; transform:rotateY(-10deg) rotateX(2deg); }
.headline { text-align:center; margin-top:120px; padding:0 70px; }
.sub { text-align:center; margin-top:44px; padding:0 70px; }
""",
    "flat-rotate": """
.headline { text-align:center; margin-top:250px; padding:0 70px; }
.sub { text-align:center; margin-top:48px; padding:0 70px; }
.wrap { position:absolute; left:120px; top:1010px; }
.phone { width:1010px; transform:rotate(-6deg); }
""",
    "dark": """
.page { background:radial-gradient(1200px 900px at 50% 40%, #12394a 0%, rgba(18,57,74,0) 70%), #050d12; }
.headline { text-align:center; margin-top:250px; padding:0 70px; }
.sub { text-align:center; margin-top:48px; padding:0 70px; }
.wrap { display:flex; justify-content:center; margin-top:130px; }
.phone { width:930px; border-color:#48545a; box-shadow: 0 0 160px rgba(80,200,230,.22), 40px 70px 110px rgba(0,0,0,.55); }
""",
}

TEXT_FIRST = '<div class="headline">{headline}</div><div class="sub">{sub}</div><div class="wrap"><div class="phone"><img src="{img}"></div></div>'
PHONE_FIRST = '<div class="wrap"><div class="phone"><img src="{img}"></div></div><div class="headline">{headline}</div><div class="sub">{sub}</div>'


def main(langs):
    missing = []
    for lang in langs:
        out = OUT / STORE.get(lang, lang)
        out.mkdir(parents=True, exist_ok=True)
        for old in out.glob("*.png"):
            old.unlink()        # 옛 그림이 남아 "있으니 됐다" 로 보이지 않게
        for number, (name, layout, headline, sub) in enumerate(SHOTS[lang], start=1):
            raw = RAW / lang / name
            if not raw.exists() or raw.stat().st_size < 200_000:    # 못 찍은 원본(흰 화면)은 쓰지 않는다
                missing.append(f"{lang}/{name}")
                continue
            body = (PHONE_FIRST if layout == "text-bottom" else TEXT_FIRST).format(headline=headline, sub=sub, img=raw.as_uri())
            page = (f'<!doctype html><html lang="{lang}"><head><meta charset="utf-8"><style>{BASE_CSS}{LAYOUTS[layout]}'
                    f'</style></head><body><div class="page">{body}</div></body></html>')
            html = pathlib.Path(tempfile.gettempdir()) / f"parktaegong-{lang}-{name}.html"
            html.write_text(page, encoding="utf-8")
            png = out / f"{number:02d}-{name[3:]}"
            # Chrome 은 가끔 아무것도 안 그리고 끝나거나 멈춘다. 세 번까지 한다.
            for _ in range(3):
                try:
                    done = subprocess.run([CHROME, "--headless=new", f"--screenshot={png}", f"--window-size={W},{H}",
                                           "--force-device-scale-factor=1", "--hide-scrollbars", "--disable-gpu",
                                           "--allow-file-access-from-files", html.as_uri()], capture_output=True, timeout=120)
                except subprocess.TimeoutExpired:
                    continue
                if done.returncode == 0 and png.exists():
                    break
            else:
                raise SystemExit(f"❌ Chrome 이 그리지 못했다: {png}")
            print(f"rendered {png}")
    if missing:
        raise SystemExit("❌ 원본이 없어 만들지 못한 그림: " + ", ".join(missing))


if __name__ == "__main__":
    main(sys.argv[1:] or list(SHOTS))
