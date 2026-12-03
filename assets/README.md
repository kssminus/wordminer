# WordMiner 그래픽 에셋

웹과 Android는 캠페인 스프라이트를 공유한다. 웹은 Phaser에서 읽고, Android는 [자산 변환 스크립트](../android-native/tools/export-content.cjs)로 사용 파일을 APK에 넣는다. 타일은 16×16, 광부 프레임은 24×24를 기준으로 사용한다.

| 에셋 | 현재 용도 |
| --- | --- |
| `mine_tiles_16.png`, `mine_earth_16.png` | 광산 기본 타일과 흙 |
| `campaign_ores_16.png`, `campaign_surfaces_16.png`, `campaign_deep_tiles_16.png` | 광석, 광산 표면, 심층 지형 |
| `miner_walk_24.png`, `miner_pick_24.png` | 광부의 걷기·채굴 프레임 |
| `campaign_miner_walk_wear_24.png`, `campaign_miner_pick_wear_24.png` | 걷기·채굴 시 광부 장비 표현 |

[효과음 출처](audio/SOURCES.md) · [발음과 예문 음원](audio/pronunciation/VIETNAMESE.md)

## 초기 에셋팩 v0.2 예시

아래는 동봉된 테스트 시트의 설명이다. 현재 캠페인의 광맥 보상은 퀴즈로 처리하고, 흙과 암석의 타격 횟수는 블록 내구도와 곡괭이에 따라 달라진다.

광석이 바닥에 놓이는 대신 벽처럼 길을 막는 암석에 박혀 있습니다. 블록을 세 번 캐면 균열이 생긴 뒤 통과 가능한 바닥으로 바뀝니다. 바닥 위에 광석을 배치하지 않았습니다.

### 예시 파일

* mine_tiles_16.png: 16×16 셀, 8열, 여백 없음. 채굴 암석, 금과 녹색 광맥, 기반암, 균열 2단계 등 27종.
* miner_walk_24.png, miner_pick_24.png: 24×24 프레임, 3열 4행. 위부터 아래, 왼쪽, 오른쪽, 위 방향.
* tile_index_and_scene.json: 0부터 시작하는 좌표, 타일 소스 영역, 충돌 및 체력, 채굴 전후 예시 맵.
* mine_before_1x.png, mine_after_1x.png: 실제 에셋을 배치한 288×192 예시.
* word_mine_before_after_v0.2.png: 두 화면을 비교하는 미리보기.

### 예시 맵 규칙

1. 타일은 nearest 또는 point 필터링으로 읽고, 배경 terrain 위에 props를 겹칩니다.
2. 기반암과 암석은 충돌 처리합니다. 정면에 인접한 채굴 가능 블록만 타격합니다. 1차와 2차 타격에는 균열 레이어를 겹칩니다.
3. 3차 타격 성공 시 타일을 바닥으로 바꾸고 충돌을 해제합니다. 광맥일 때만 같은 상태 변경에서 보상 1개를 지급합니다. 부서진 칸에 다시 타격해도 보상은 나오지 않습니다.

동봉 맵에서 시작 위치 기준 이동 가능한 칸은 48칸에서 91칸으로 늘고, 통로 뒤 공간에 도달할 수 있게 됩니다. 예시의 통로는 바닥이 된 3칸을 통해 연결됩니다. 이 팩은 PNG와 상태 예시이며, 게임 엔진 코드나 단어 퀴즈를 포함하지 않습니다.
