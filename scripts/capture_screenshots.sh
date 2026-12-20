#!/bin/sh
# App Store 원본 캡처: 앱의 DEBUG 장면 인자(-scene)로 장면을 띄워 언어마다 찍는다.
# 사용법: sh scripts/capture_screenshots.sh <시뮬레이터 UDID> <.app 경로> [언어 ...]   (기본 ko en)
# 못 찍은 그림이 있으면 끝에 모아 알리고 끝 코드 1 로 끝난다.
U="$1"; APP="$2"; shift 2
[ $# -eq 0 ] && set -- ko en
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAILED=""
xcrun simctl boot "$U" 2>/dev/null
xcrun simctl bootstatus "$U" >/dev/null 2>&1
xcrun simctl status_bar "$U" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 2>/dev/null
xcrun simctl install "$U" "$APP"
for LANG_CODE in "$@"; do
  OUT="$ROOT/docs/screenshots/raw/$LANG_CODE"
  mkdir -p "$OUT"
  # 이름 : 장면 : 게임 속 시간 : 띄운 뒤 기다릴 초
  for SHOT in "01-ready:ready:dusk:20" "02-fight:fight:dusk:9" "03-landed:landed:dusk:18" "04-underwater:underwater:day:10" \
              "05-shop:shop:dusk:12" "06-sea:sea:dusk:10" "07-log:log:night:9"; do
    NAME="${SHOT%%:*}"; REST="${SHOT#*:}"; SCENE="${REST%%:*}"; REST="${REST#*:}"; HOUR="${REST%%:*}"; WAIT="${REST#*:}"
    [ -n "$ONLY" ] && [ "$NAME" != "$ONLY" ] && continue    # ONLY=03-landed 로 한 장만 다시 찍는다
    xcrun simctl terminate "$U" com.leeo.EgingLab 2>/dev/null
    rm -f "$OUT/$NAME.png"
    xcrun simctl launch "$U" com.leeo.EgingLab -scene "$SCENE" -hour "$HOUR" -sky fair -viewTilt 0.15 \
      -hasPumped YES -hasWound YES -hasSnapped YES -money 84000 \
      -AppleLanguages "($LANG_CODE)" -AppleLocale "$([ "$LANG_CODE" = ko ] && echo ko_KR || echo en_US)" >/dev/null
    sleep "$WAIT"
    xcrun simctl io "$U" screenshot "$OUT/$NAME.png" >/dev/null 2>&1
    # 흰 화면(앱이 아직 안 뜸)은 200KB 에 못 미친다 — 찍은 것으로 치지 않는다.
    [ "$(stat -f%z "$OUT/$NAME.png" 2>/dev/null || echo 0)" -gt 200000 ] || FAILED="$FAILED $LANG_CODE/$NAME"
  done
done
xcrun simctl terminate "$U" com.leeo.EgingLab 2>/dev/null
if [ -n "$FAILED" ]; then echo "❌ 못 찍은 그림:$FAILED"; exit 1; fi
echo "✅ 모두 찍음"
