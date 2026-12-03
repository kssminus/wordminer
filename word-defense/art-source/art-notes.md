# 단어 성벽 아트 제작 기록

2026-12-03. 두 원본 모두 Codex 내장 이미지 생성 도구를 사용했다. [좀비 시트](zombies-sheet.png)는 실제 알파가 있는 원본이다. 게임에서 쓰는 PNG는 투명도와 원래 가로세로 비율을 유지하며 두 보행 프레임씩 잘라 정리했다. [황혼 배경](twilight-valley.png)은 게임용 JPG로 축소했다. 원본은 게임 빌드에 포함하지 않는다.

- 좀비 스프라이트 `assets/arena/{walker,runner,armor}-{1,2}.png`
- 황혼 배경 `assets/arena/twilight-valley.jpg`

## 좀비 원본 프롬프트

> Use case: stylized-concept, production 2D game sprite sheet for a side-on medieval fantasy zombie defense. Generate ONE clean landscape transparent PNG asset sheet with exactly SIX separate full-body silhouettes, evenly spaced in a strict 3 columns × 2 rows grid. Each column is one consistent character and the two rows show distinguishable opposite-foot walk-cycle poses of the very same character at the same scale: first row left foot forward, second row right foot forward. All face LEFT and look/advance left. LEFT COLUMN: menacing ragged undead villager with weathered green-gray skin, characteristic blue-gray long torn coat over coarse fabric, bent posture, two gaunt hands reaching left, warm amber eyes. MIDDLE COLUMN: agile hunched wiry undead runner with smoky aubergine hood and short torn rust-red scarf trailing right, sharper forward-leaning body, bent arms and long stride, small amber eyes. RIGHT COLUMN: heavy broad-shouldered undead knight with dented dark steel armor and brass rim highlights, visible sickly gray-green zombie face under a battered half helmet, one big asymmetrical pauldron, heavy stomping legs, no shield and no weapons. Expressive monster anatomy but no gore, no blood, no graphic wounds. Rich sophisticated painterly 2D indie-game art with clean strong ink silhouettes, restrained muted dusk palette, saturated but readable cel shading and crisp edge highlights, tiny texture selectively on fur and metal, violet upper rim light and warm gold from left. Recognizably distinct and legible when each sprite is about 90 px tall. SIDE VIEW, no top-down perspective, one shared frame scale and matching ground level within each row. Each character centered within its individual grid cell, with generous transparent margins above below and especially on both sides; sprites never overlap nor cross between cells; leave a clear transparent horizontal gap between rows. Full head, fingers and boots visible. Do not draw ground, drop shadows, colored backing, scene, watermarks, grid guides, words, labels, border, gradients outside the character. Actual transparent alpha background.

## 황혼 배경 원본 프롬프트

> Use case: stylized-concept, background art for an original 2D medieval fantasy tower-defense game. Create a panoramic side-view nightfall matte painting of a misty Carpathian-style valley behind a fortress battlefield: layered pine silhouettes, distant jagged forested ridges, deep slate-violet clouds and a large soft copper moon in the far upper-right. The bottom quarter is a gently darkening, low-contrast wall of blue-gray mist that will blend into a separate foreground road layer. Lower left is deliberately unobtrusive and dark, to sit behind a separately drawn stone gate. Rich indie-game painterly art with readable layered silhouettes, selective ink-like forms and restrained textures, dusk violet and desaturated blue, sparse amber glints, non-photoreal, no visible brush gimmicks. Cinematic horizontal crop; keep the horizon near the lower third and never put clear visual detail where characters should be legible across the lower edge. Clean atmospheric depth. No characters, weapons, roads, foreground structures or interface; no text/logo/borders. Very wide composition designed for approximately 5:1 cropping across the center, with the upper moon and lower foreground blending strip retained.

## v0.3.0 신규 좀비

내장 이미지 생성 모델을 사용해 각각 별도의 투명 PNG로 생성한 후, 투명 여백 제거와 크기 조정만 적용했다. 원본 알파는 보존했다. 결과는 전부 `assets/arena/`에 있다.

공통 최종 프롬프트는 좌측을 향한 정측면, 배경·그림자·텍스트 없는 투명 알파, 왼쪽 위의 은은한 호박색 광원, 게임 화면에서 읽히는 전신 실루엣, 손으로 그린 중세 판타지 분위기, 피나 신체 훼손 없음이다.

| 파일 | 프롬프트의 캐릭터 묘사 |
| --- | --- |
| `dog.png` | 낮고 날렵한 전력 질주 자세, 뾰족한 주둥이와 길게 뻗은 다리, 숯색 털과 옅은 호박색 눈의 언데드 사냥개 |
| `shield.png` | 이끼 낀 강철 투구와 올리브 망토, 청록색 테두리가 있는 큰 타원형 나무 방패를 든 느린 중세 방패병 |
| `bear.png` | 네 발로 걷는 넓고 무거운 어깨, 적갈색 털과 밝은 눈, 큰 앞발이 읽히는 언데드 곰 |
| `boss.png` | 거대한 어깨, 붉은 망토와 녹슨 판금, 파손된 투구 장식, 갑옷에 호박색 불씨가 비치는 공성 지휘관 |

## v0.3.2 적 보행·달리기

내장 이미지 생성 모델에 기존 적 PNG를 각각 캐릭터 참고 이미지로 제공했다. 최종 공통 프롬프트는 같은 캐릭터와 의상·색·화풍, 왼쪽을 향한 같은 시점, 배경과 텍스트가 없는 투명 PNG, 정확히 3열×2행의 여섯 전신 자세, 일관된 크기와 발바닥 기준선, 두 쪽 발의 뻗기·착지·밀기·엇갈리기 순환, 몸 전체가 위아래로 이동하지 않도록 강조하는 내용이었다. 일반 좀비의 끌리는 걸음, 붉은 후드와 개의 달리기, 갑옷과 방패병의 걸음, 곰의 네 발 보행, 보스의 묵직한 걸음을 각각 지정했다.

`tools/slice_gait_sheet.py`로 같은 배율과 바닥선을 써서 `assets/arena/walk/`에 1×6 PNG로 정리했다. 곰의 셀 경계를 몇 픽셀 옮겼고, 개의 시트는 반투명한 배경 안개를 약하게 정리했다. 실제 게임은 시간 대신 모델의 전진 거리로 프레임을 선택한다.
