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

## 2026-12-09 일반 적 5종과 보스 4종

Codex 내장 ImageGen으로 캐릭터마다 전신 원화를 별도로 생성했다. [원화 폴더](../assets/arena/roster/)의 PNG는 생성된 알파와 가로세로 비율을 유지한다. 모든 캐릭터의 캔버스는 256×288이며 발바닥 기준선은 y=277이다.

공통 프롬프트는 중세 판타지 횡스크롤 게임에 쓰는 손으로 그린 듯한 전신 초상, 화면 왼쪽을 보는 ¾ 측면, 두 발이 구분되는 작은 보폭, 배경과 접지 그림자가 없는 투명 알파, 왼쪽 위 호박색 조명과 오른쪽 보랏빛 테두리, 낡은 직물과 금속의 질감이었다.

| 캐릭터 | 개별 프롬프트에 지정한 외형 |
| --- | --- |
| [전령](../assets/arena/roster/courier.png) | 땋아 올린 머리, 바람에 날리는 붉은 목도리, 청록색 겉옷, 둥근 가죽 우편 가방을 멘 날렵한 여성 |
| [약초꾼](../assets/arena/roster/herbalist.png) | 올리브색 머릿수건과 라벤더 약초 바구니, 무게를 지탱하느라 앞으로 숙인 노년 여성 |
| [대장장이](../assets/arena/roster/smith.png) | 짧게 민 옆머리와 상투, 그을린 가죽 앞치마와 짧은 망치, 다부진 체격의 여성 |
| [뱃사공](../assets/arena/roster/ferryman.png) | 해진 밀짚모자와 청록색 목도리, 등에 짧은 노를 멘 늙은 뱃사공 |
| [순례자](../assets/arena/roster/pilgrim.png) | 황토색 뾰족 후드와 붉은 망토, 조가비 표식과 작은 가방을 지닌 중성적인 순례자 |
| [종지기](../assets/arena/roster/banshee.png) | 종탑을 닮은 청동 투구, 은백색 머리, 남보라색 망토와 커다란 손종을 든 여성 보스 |
| [포자 여왕](../assets/arena/roster/matriarch.png) | 산호색과 황토색 버섯 왕관, 수피처럼 갈라진 갑옷, 창백한 녹색 주름살을 지닌 노년 여왕 |
| [철문 간수장](../assets/arena/roster/warden.png) | 철창 투구와 육중한 어깨 장갑, 철문 모양 흉갑, 허리에 커다란 열쇠 꾸러미 |
| [녹각 군주](../assets/arena/roster/staglord.png) | 사슴 두개골과 호박색 뿔, 짙은 녹색 망토, 나무껍질 견갑과 두 발굽을 지닌 군주 |


## Word Zombie Defence 앱 아이콘

내장 ImageGen 도구로 생성한 새 원화는 `assets/icon.png`다. Android 일반 아이콘과 적응형 아이콘은 작은 화면에서 눈과 성벽 투구가 보이도록 별도 크기로 내보냈다.

**생성 프롬프트**

> Use case: logo-brand. Design a premium square mobile game launcher icon for Word Zombie Defence. A single striking undead sentry face with glowing amber eyes in a weathered teal iron helmet shaped like the three crenellations of a medieval castle. Chunky graphic silhouette, hand-painted dark-fantasy game key art with warm torchlight, expressive and playfully menacing. Deep midnight indigo full-bleed backdrop. Frame the helmet and face front and center within the middle 65 percent, with simple shapes and readable 48px contrast. Clean square image to the edges, no text, letters, border, pre-rounded corners, blood or gore.

## 2026-12-13 · 전투 장착 그림과 하단 아이콘

활·새총·쇠뇌는 전투용 측면 그림(`assets/arena/emplacements/`)과 하단 버튼용 정사각형 아이콘(`assets/icons/`)을 각각 SVG로 직접 그렸다. 전투용 그림은 게임 좌표의 3배로 가져온다. 나뭇결, 가죽과 금속의 명암은 SVG 경로와 그라데이션으로 표현했다. 장착물과 게이지에는 전투 화면의 흔들림을 적용하지 않는다. 전투용 SVG는 무기별로 같은 크기의 바탕과 가동 레이어로 나뉜다. `game/emplacement_motion.gd`에서 활과 쇠뇌의 중앙을 고정하고 위아래 곡선과 줄을 함께 움직인다. 새총은 주머니와 돌을 따로 표시한다. 애니메이션은 저장되는 전투 모델의 재사용 대기시간을 사용한다.
