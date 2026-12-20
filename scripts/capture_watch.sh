#!/bin/sh
# 워치 스크린샷: 46mm 시뮬레이터(416x496)에서 손잡이가 도는 화면을 언어마다 찍는다.
# 짝지은 아이폰 시뮬레이터도 켠다. 꺼져 있으면 위에 빨간 "연결 끊김" 표시가 찍힌다.
# 사용법: sh scripts/capture_watch.sh <워치 시뮬레이터 UDID> <EgingLabWatch.app 경로> <짝지은 아이폰 UDID>
U="$1"; APP="$2"; PHONE="$3"; ROOT="$(cd "$(dirname "$0")/.." && pwd)"
xcrun simctl boot "$U" 2>/dev/null; xcrun simctl bootstatus "$U" >/dev/null 2>&1
xcrun simctl boot "$PHONE" 2>/dev/null; xcrun simctl bootstatus "$PHONE" >/dev/null 2>&1; sleep 20
for L in ko:ko_KR:ko en:en_US:en-US; do
  LANG_CODE="${L%%:*}"; REST="${L#*:}"; OUT="$ROOT/docs/screenshots/watch/${REST#*:}"; mkdir -p "$OUT"
  # 언어마다 새로 깐다. 먼저 띄운 앱이 덜 꺼지면 앞 언어가 찍힌다.
  xcrun simctl uninstall "$U" com.leeo.EgingLab.watchkitapp 2>/dev/null
  xcrun simctl install "$U" "$APP" || exit 1
  xcrun simctl launch "$U" com.leeo.EgingLab.watchkitapp -wind 0.05 -AppleLanguages "($LANG_CODE)" -AppleLocale "${REST%%:*}" >/dev/null || exit 1
  sleep 8
  xcrun simctl io "$U" screenshot "$OUT/01-reel.png" >/dev/null 2>&1 || exit 1
done
xcrun simctl terminate "$U" com.leeo.EgingLab.watchkitapp 2>/dev/null
echo "✅ 워치 찍음"
