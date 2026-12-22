# 게임센터 뱃지

App Store Connect ▸ 앱 ▸ Game Center ▸ 목표 달성에 아래 12개를 등록한다. 코드(`EgingLab/Badge.swift`)는 이 ID 로 진행도를 보낸다.
등록 전에는 보내도 아무 일도 일어나지 않는다. 점수 합계 900 (한도 1000). 모두 '숨김 아님', '여러 번 달성 아님'.
그림은 `docs/achievements/<이름>.png` (1024 px), `swift tools/badges/main.swift docs/achievements` 로 다시 그린다.

| ID | 점수 | 그림 | 이름 (한국어) | 달성 전 | 달성 후 | Name (English) | Before | After |
|---|---|---|---|---|---|---|---|---|
| com.leeo.EgingLab.badge.first | 20 | first.png | 첫 손맛 | 처음으로 한 마리를 낚아 올리세요 | 처음으로 한 마리를 낚아 올렸습니다 | First Bite | Land your first catch | Landed your first catch |
| com.leeo.EgingLab.badge.ten | 40 | ten.png | 열 마리 | 모두 열 마리를 낚으세요 | 모두 열 마리를 낚았습니다 | Ten Down | Land ten catches in all | Landed ten catches in all |
| com.leeo.EgingLab.badge.hundred | 100 | hundred.png | 백 마리 | 모두 백 마리를 낚으세요 | 모두 백 마리를 낚았습니다 | The Hundred | Land a hundred catches in all | Landed a hundred catches in all |
| com.leeo.EgingLab.badge.kilo | 60 | kilo.png | 키로급 | 1kg 이 넘는 무늬오징어를 낚으세요 | 1kg 이 넘는 무늬오징어를 낚았습니다 | Kilo Class | Land a bigfin squid of 1 kg or more | Landed a bigfin squid of 1 kg or more |
| com.leeo.EgingLab.badge.monster | 100 | monster.png | 대물 | 1.5kg 이 넘는 무늬오징어를 낚으세요 | 1.5kg 이 넘는 무늬오징어를 낚았습니다 | The Monster | Land a bigfin squid of 1.5 kg or more | Landed a bigfin squid of 1.5 kg or more |
| com.leeo.EgingLab.badge.blind | 80 | blind.png | 손끝으로 | 물속을 보지 않고 열 마리를 낚으세요 | 물속을 보지 않고 열 마리를 낚았습니다 | By Feel Alone | Land ten without looking underwater | Landed ten without looking underwater |
| com.leeo.EgingLab.badge.night | 60 | night.png | 밤낚시꾼 | 밤에 열 마리를 낚으세요 | 밤에 열 마리를 낚았습니다 | Night Angler | Land ten at night | Landed ten at night |
| com.leeo.EgingLab.badge.limit | 80 | limit.png | 쿨러 가득 | 하루에 열 마리를 낚으세요 | 하루에 열 마리를 낚았습니다 | Full Cooler | Land ten in a single day | Landed ten in a single day |
| com.leeo.EgingLab.badge.squids | 100 | squids.png | 다리 달린 것들 | 오징어 · 문어 여섯 종을 모두 낚으세요 | 오징어 · 문어 여섯 종을 모두 낚았습니다 | All Arms | Land all six kinds of squid and octopus | Landed all six kinds of squid and octopus |
| com.leeo.EgingLab.badge.everything | 100 | everything.png | 바다 도감 | 모든 어종을 한 번씩 낚으세요 | 모든 어종을 한 번씩 낚았습니다 | The Whole Sea | Land every species once | Landed every species once |
| com.leeo.EgingLab.badge.everywhere | 80 | everywhere.png | 발 닿는 데까지 | 다섯 장소 모두에서 낚으세요 | 다섯 장소 모두에서 낚았습니다 | Everywhere | Land a catch at all five places | Landed a catch at all five places |
| com.leeo.EgingLab.badge.merchant | 80 | merchant.png | 어시장 단골 | 어시장에서 모두 100만 원어치를 파세요 | 어시장에서 모두 100만 원어치를 팔았습니다 | Market Regular | Sell 1,000,000 won of catch at the market | Sold 1,000,000 won of catch at the market |
