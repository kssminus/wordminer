# Word Zombie Defence 소리 검토표

검토 기준 · 2026-12-09, v0.5.1 작업본

Mac에서는 [소리 듣기](../build/sfx-review.html)를 열면 적용된 효과음과 이전 후보를 비교해 들을 수 있다. Finder에서는 프로젝트의 `word-defense/build` 폴더를 열고 `sfx-review.html`을 더블클릭한다.

| 범위 | 확인 결과 |
| --- | --- |
| 게임 효과음 | 등록 키 28개 중 24개를 게임에서 호출한다. 비장갑 피격에 번갈아 쓰는 녹음 2개를 포함하면 실제 재생 음색은 25개다. |
| 효과음 미리듣기 | 등록된 28개 키와 비장갑 피격 변형의 WAV 29/29개를 확인했다. 평상시 게임 볼륨을 적용한 샘플이며 발음 중 감쇠는 따로 듣는다. |
| 배경음 | 일반·보스 전투에 2곡 사용. 이전 분위기의 비교곡 1곡을 포함해 총 3곡을 들을 수 있다. |
| 단어 발음 | 베트남어 937개, 영어 3,000개, 일본어·중국어 각 1,005개, 한국어 1,000개. 전체 6,947개 표제어에 오프라인 발음이 있다. 이 표에서 네 언어의 입문 단어 예시를 들을 수 있다. |
| 선택 결과 | 모든 장면의 선택이 확정됐다. 아래 표의 현재 소리에서 게임 음량으로 들을 수 있다. |

활·새총·쇠뇌 발사, 비장갑·나무 방패 피격은 현재 게임에 반영돼 있다. 외부 음원 출처와 실제 편집 구간은 [크레딧](../assets/sfx/LICENSES.md)에 있다. 후보 표의 Freesound 링크에서도 원본을 청취할 수 있다.

## 선택 메모

- 활 발사 — W1A 짧은 활시위 적용
- 새총 발사 — W2B 고무줄 튕김 적용
- 폭죽 — F5 그랜드 피날레 적용
- 새 무기 구매 — U7A 구매 확인음 적용
- 무기 강화 — U4A 철판 타격 적용
- 바리케이드 피격 — W8B 목재 타격 적용
- 성문 돌파 — W7B 무거운 문 충격 적용
- 바리케이드 파괴 — W7E 목조 구조물 붕괴 적용
- 바리케이드 수리 — W8D 망치질 두 번 적용
- 보스 등장 — W9F 거대 괴수 적용
- 보스 격퇴 — 0.6.10부터 낮아지는 신음 1.68초. 첫 0.55초 동안 레벨업과 클리어 음악을 8 dB 낮추고 0.6초에 걸쳐 복귀한다. 발음 재생 중에는 신음도 11 dB 낮춘다.
- 일반 버튼 — U1A 물리 클릭 적용
- 일시정지·재개 — U1B 레트로 클릭 적용
- 웨이브 시작 — 무음
- 정답과 탄약 보급 — U2A 정답음 한 번 재생, 오답은 기존 음 유지
- 웨이브 클리어 — U5A 첫 화음 적용
- 시간대 방어 성공·최종 클리어 — U5B 승리 팡파르 적용
- 적 격퇴·코인 획득 — W10A 동전 한 번 적용
- 패배 — U6A 게임오버 적용

## 1. 레벨업 폭죽

| 장면 | 현재 소리 | 후보 듣기 | 선택 |
| --- | --- | --- | --- |
| 학습 레벨업 | [level_up.wav](../build/sfx-review-current/level_up.wav) · 2.24초, 금관풍 팡파르와 종소리 | [F4 · 별빛 퍼레이드](../build/sfx-review-previews/F4-star-parade.wav) / [F5 · 그랜드 피날레](../build/sfx-review-previews/F5-grand-finale.wav) | F5 적용 |

학습 레벨이 오르면 [F5 원본](../build/sfx-review-previews/F5-grand-finale.wav)의 금관풍 팡파르가 화면 불꽃 일곱 번과 함께 재생된다. 평상시 게임 음량은 −10 dB이며, 발음과 겹치면 −21 dB로 낮아진다.

- **F4 별빛 퍼레이드** — 하프와 작은 종소리가 오르내리는 가볍고 반짝이는 축하음.
- **F5 그랜드 피날레** — 금관풍 팡파르와 반짝임이 마지막 화음으로 모이는 축하음.

Finder의 `word-defense/build/sfx-review-previews`에서 두 WAV를 들을 수 있다. 파일이 없으면 저장소에서 `python3 word-defense/tools/compose_levelup_previews.py`로 다시 만들 수 있다. 실녹음 [F1](https://freesound.org/people/Rudmer_Rotteveel/sounds/336008/)·[F2](https://freesound.org/people/P4INKILLA/sounds/841958/)·[F3](https://freesound.org/people/unfa/sounds/209312/)는 비교용으로만 남겼다.

단어 발음 중에는 레벨업 등 일반 효과음이 11 dB 작아진다. 오답음은 알아듣기 쉽도록 3.5 dB만 줄어든다. F5의 첫 불꽃에 맞춘 밝은 음은 시작 0.10초 뒤에 들린다.

## 2. 무기와 타격

| 장면 | 현재 소리 | 후보 듣기 | 선택 |
| --- | --- | --- | --- |
| 활 발사 | [bow.wav](../build/sfx-review-current/bow.wav) · 0.180초 | [W1A · 짧은 활시위](https://freesound.org/people/saturdaysoundguy/sounds/394178/) / [W1B · 야외 롱보우 녹음](https://freesound.org/people/JoeDinesSound/sounds/534940/) | W1A 적용 |
| 새총 발사 | [sling.wav](../build/sfx-review-current/sling.wav) · 0.268초 | [W2A · 0.28초 휘익](https://freesound.org/people/saturdaysoundguy/sounds/394202/) / [W2B · 고무줄 튕김](https://freesound.org/people/8bitmyketison/sounds/701064/) | W2B 적용 |
| 쇠뇌 발사 | [crossbow.wav](../build/sfx-review-current/crossbow.wav) · 0.285초 | [Benboncan · 선택한 활시위 풀림](https://freesound.org/people/Benboncan/sounds/85019/) / [W3A](https://freesound.org/people/Ali_6868/sounds/384906/) / [W3B](https://freesound.org/people/LeMudCrab/sounds/163453/) | 적용 |
| 방어구가 없는 적 피격 | [flesh_hit.wav](../build/sfx-review-current/flesh_hit.wav) · 0.221초 / [변형](../build/sfx-review-current/flesh_hit-alt.wav) | [DaleT92 · 선택한 멜론 적중 녹음](https://freesound.org/people/DaleT92/sounds/207805/) / [W4A](https://freesound.org/people/BenParamoreAudio/sounds/868715/) / [W4B](https://freesound.org/people/Mythmazter/sounds/708223/) | 적용 |
| 철갑병·대장장이·판금 보스·철문 간수장 피격 | [metal_hit.wav](../build/sfx-review-current/metal_hit.wav) · 0.230초 | [W5A · 금속 충돌](https://freesound.org/people/spycrah/sounds/471095/) / [W5B · 더 무거운 금속 충격](https://freesound.org/people/magnuswaker/sounds/614062/) | 기존 금속음 유지 |
| 나무 방패병 피격 | [wood_hit.wav](../build/sfx-review-current/wood_hit.wav) · 0.240초 | [JoeDinesSound · 화살이 목재에 꽂히는 녹음](https://freesound.org/people/JoeDinesSound/sounds/534956/) | 적용 |
| 덫 설치 | [trap.wav](../build/sfx-review-current/trap.wav) · 0.191초 | [W6A · 2.02초 녹음에서 잠기는 구간만 발췌](https://freesound.org/people/qubodup/sounds/752067/) | 0.6.0에서 제거 |
| 감속 덫 발동 | [trap_slow.wav](../build/sfx-review-current/trap_slow.wav) · 0.355초 | 음이 내려가며 부드럽게 사라지는 오리지널 감속음. [이전 폭발음](../build/sfx-review-current/blast.wav)은 비교용. | 0.6.0에서 제거 |

발사음은 무기마다 다르지만 적중음은 무기와 관계없이 적의 외피를 따른다. 철갑병·대장장이·판금 보스·철문 간수장은 금속음, 나무 방패병은 나무에 꽂히는 소리, 그 밖의 적은 비장갑 적중음이다. 활·새총·쇠뇌의 기본 비행 시간은 각각 0.55·0.48·0.66초다.

## 3. 성벽과 보상

| 장면 | 현재 소리 | 후보 듣기 | 선택 |
| --- | --- | --- | --- |
| 바리케이드 피격 | [barricade_hit.wav](../build/sfx-review-current/barricade_hit.wav) · 나무 한 타, 0.240초 | [W8B · 여러 나무 타격 중 가벼운 한 타](https://freesound.org/people/mistorcaveman/sounds/154703/) / [W7A · 짧은 나무 파열 일부](https://freesound.org/people/CheatinSloth/sounds/738787/) | W8B 적용 |
| 바리케이드 파괴 | [barricade_break.wav](../build/sfx-review-current/barricade_break.wav) · 와르르 무너지는 목재, 1.60초 | [W7E · 선택한 원음](../build/sfx-review-previews/W7E.wav) / [W7A · 짧은 나무 파열](https://freesound.org/people/CheatinSloth/sounds/738787/) | W7E 적용 |
| 성문 돌파로 피해 | [breach.wav](../build/sfx-review-current/breach.wav) · 문이 닫히는 충격과 잔향, 0.720초 | [W7B · 무거운 문 충격](https://freesound.org/people/qubodup/sounds/218890/) | W7B 적용 |
| 바리케이드 수리 | [barricade_repair.wav](../build/sfx-review-current/barricade_repair.wav) · 나무에 못을 박는 두 타, 0.70초 | [W8D · 선택한 원음](https://freesound.org/people/L.i.Z.e.L.l.E_%2B/sounds/707864/) / [W8A · 다른 망치질](https://freesound.org/people/deraj/sounds/202231/) | W8D 적용 |
| 적 격퇴·코인 획득 | [coin.wav](../build/sfx-review-current/coin.wav) · 0.280초 | [W10A · 코인 질감](https://freesound.org/people/altfuture/sounds/174629/) / 기존 보상음 유지 | W10A 적용 |
| 보스 등장 | [boss_spawn.wav](../build/sfx-review-current/boss_spawn.wav) · 낮은 으르렁, 1.35초 | [W9F · 거대 괴수](../build/sfx-review-previews/W9F-colossal-growl.wav) / [W9G · 낮은 악어 으르렁](../build/sfx-review-previews/W9G-alligator-growl.wav) / [W9H · 용의 포효](../build/sfx-review-previews/W9H-dragon-snarl.wav) | W9F 적용 |
| 보스 격퇴 | [boss-defeat.wav](../assets/sfx/boss-defeat.wav) · 음원 원본 1.68초 | [레벨업·클리어 동시 재생](../build/boss-defeat-mix.wav) | 전 보스 공통 |

### 바리케이드 파괴 비교

| 번호 | 게임 길이로 듣기 | 원본 |
| --- | --- | --- |
| W7C | [목재가 한 번에 터지는 충격](../build/sfx-review-previews/W7C.wav) | [gristi · snd_box_smash, CC0](https://freesound.org/people/gristi/sounds/562189/) |
| W7D | [목재가 부러지고 파편이 떨어지는 연속음](../build/sfx-review-previews/W7D.wav) | [Kreastricon62 · Smashing a Wooden Container, CC0](https://freesound.org/people/Kreastricon62/sounds/241601/) |
| W7E | [큰 목조 구조물이 와르르 무너지는 소리](../build/sfx-review-previews/W7E.wav) | [craigsmith · Crashing Collapse of Wood Building, CC0](https://freesound.org/people/craigsmith/sounds/487142/) |

### 바리케이드 수리 비교

W8D에서 망치가 못을 두 번 치는 0.70초를 사용한다. 코인을 지불해 수리가 완료되는 순간에 재생한다.

| 번호 | 원본 | 특징 |
| --- | --- | --- |
| W8D | [Hammer on Wood](https://freesound.org/people/L.i.Z.e.L.l.E_%2B/sounds/707864/) | 2.00초 원본의 0.24–0.94초 구간을 사용한다. W8D 적용. |
| W8E | [Hitting Nails with Hammer](https://freesound.org/people/aidansamuel/sounds/540139/) | 4.09초. 무거운 망치로 판자에 못을 박는 묵직한 소리. |
| W8F | [Hammering Wood](https://freesound.org/people/CapsLok/sounds/204946/) | 13.35초. 작은 판자에 못을 박는 녹음. 짧은 목공 작업처럼 잘라 쓰기 좋다. |

### 보스 등장 비교

W9F에서 들은 1.35초를 모든 보스의 등장음으로 사용한다. 표의 비교 음원 세 개는 모두 CC0이다.

| 번호 | 게임 길이로 미리듣기 | 원본과 특징 |
| --- | --- | --- |
| W9F | [거대 괴수](../build/sfx-review-previews/W9F-colossal-growl.wav) | 거대한 몬스터의 등장용으로 디자인된 으르렁. [Colossal Growl](https://freesound.org/people/Tmd17/sounds/411753/) |
| W9G | [악어의 낮은 으르렁](../build/sfx-review-previews/W9G-alligator-growl.wav) | 포효보다는 악어의 낮고 거친 목울림. [Alligator Growls 02](https://freesound.org/people/D.jones/sounds/527844/) |
| W9H | [용의 포효](../build/sfx-review-previews/W9H-dragon-snarl.wav) | 낮은 으르렁에서 짧은 포효로 커지는 용 소리. [Dragon: Snarl, Roar + Attack](https://freesound.org/people/Breviceps/sounds/466830/) |

## 4. 퀴즈·메뉴·구매·강화·클리어

| 장면 | 현재 소리 | 후보 듣기 | 선택 |
| --- | --- | --- | --- |
| 일반 버튼과 메뉴 전환 | [menu_click.wav](../build/sfx-review-current/menu_click.wav) · 0.253초 | [U1A · 물리 스위치, 0.25초](https://freesound.org/people/michorvath/sounds/269504/) / [U1B · 레트로 클릭, 1.00초](https://freesound.org/people/SignatureSoundsOrg/sounds/881010/) | U1A 적용 |
| 퀴즈 정답 | [ui.wav](../build/sfx-review-current/ui.wav) · 밝은 종소리, 0.732초 + 발음 | [U2A · 밝은 딩](https://freesound.org/people/Qvantor/sounds/878603/) / [U2B · 퀴즈쇼 정답음](https://freesound.org/people/craigscottuk/sounds/644942/) | U2A 적용 |
| 퀴즈 오답 | [wrong.wav](../build/sfx-review-current/wrong.wav) · 0.245초 + 발음 | [U3A · 짧은 오류](https://freesound.org/people/SignatureSoundsOrg/sounds/869268/) / [U3B · 오답 버저](https://freesound.org/people/Breviceps/sounds/493163/) | 기존 오답음 유지 |
| 탄약 보급 | [ui.wav](../build/sfx-review-current/ui.wav) · 정답과 보급을 합쳐 한 번 재생 | [U2A · 정답음과 통합](https://freesound.org/people/Qvantor/sounds/878603/) / 전용음 없이 유지 | U2A 적용 |
| 새 무기 구매 성공 | [purchase.wav](../build/sfx-review-current/purchase.wav) · 0.900초 | [U7A · 구매 확인음](https://freesound.org/people/Qvantor/sounds/878619/) / [U7B · 나무 상자 열기](https://freesound.org/people/The_Frisbee_of_Peace/sounds/573654/) | U7A 적용 |
| 기존 무기 강화 성공 | [upgrade.wav](../build/sfx-review-current/upgrade.wav) · 0.380초 | [U4A · 철판을 두드리는 소리](https://freesound.org/people/loganzsound/sounds/784156/) / [U4B · 상승하는 충전음](https://freesound.org/people/Qvantor/sounds/878599/) | U4A 적용 |
| 웨이브 시작 | 무음 | — | 무음 확정 |
| 웨이브 클리어 | [wave_clear.wav](../build/sfx-review-current/wave_clear.wav) · 네 번 뛰는 화음, 1.10초 | [U5A · 짧은 클리어 음 일부](https://freesound.org/people/Qvantor/sounds/878611/) / 전용음 없이 유지 | U5A 적용 |
| 시간대 방어 성공·최종 클리어 | [stage_clear.wav](../build/sfx-review-current/stage_clear.wav) · 승리 팡파르, 4.697초 | [U5A · Stage Clear](https://freesound.org/people/Qvantor/sounds/878611/) / [U5B · 승리 팡파르](https://freesound.org/people/Qvantor/sounds/878608/) | U5B 적용 |
| 패배 | [game_over.wav](../build/sfx-review-current/game_over.wav) · 2.50초 | [U6A · End Game – Fail](https://freesound.org/people/davidbain/sounds/135831/) / 전용음 없이 유지 | U6A 적용 |
| 일시정지·재개 | [retro_click.wav](../build/sfx-review-current/retro_click.wav) · 0.320초 | [U1B · 레트로 클릭 원본](https://freesound.org/people/SignatureSoundsOrg/sounds/881010/) | U1B 적용 |

새 무기 도입에는 U7A, 능력치 강화에는 U4A가 한 번 울린다. 코인과 포인트가 부족하면 재생하지 않는다. 학습 레벨업 폭죽은 정답을 맞혀 레벨이 오르는 순간 재생된다.

## 5. 보관 중인 효과음

아래 4개 키는 현재 게임에서 호출하지 않는다. 예전 새총·쇠뇌 변형 WAV와 [예전 덫 폭발음](../build/sfx-review-current/blast.wav)은 청취용으로만 보관한다.

| 키 | 들어보기 | 결정 |
| --- | --- | --- |
| `charge` | [charge.wav](../build/sfx-review-current/charge.wav) · 0.145초 | 비교용 |
| `soft_hit` | [soft_hit.wav](../build/sfx-review-current/soft_hit.wav) · 0.130초 | 비교용 |
| `sling_hit` · 예전 새총 적중음 | [sling_hit.wav](../build/sfx-review-current/sling_hit.wav) / [변형](../build/sfx-review-current/sling_hit-alt.wav) | 비교용 |
| `crossbow_hit` · 예전 쇠뇌 적중음 | [crossbow_hit.wav](../build/sfx-review-current/crossbow_hit.wav) / [변형](../build/sfx-review-current/crossbow_hit-alt.wav) | 비교용 |

## 6. 배경음

기본 배경음 설정은 −20 dB다. 발음 재생 중에는 −35 dB로 낮아지고, 보스 등장·퇴장 때 두 곡의 볼륨이 약 0.48초 동안 교차한다.

| 곡 | 현재 사용 | 들어보기 |
| --- | --- | --- |
| Dread Watch | 45초, 메인 메뉴·일반 전투에서 반복 | [dread-watch.ogg](../assets/music/dread-watch.ogg) |
| Boss Siege | 32초, 보스 다섯 종 공통 | [boss-siege.ogg](../assets/music/boss-siege.ogg) |
| Dusk Watch | 45.71초, 이전 곡 | [dusk-watch.ogg](../assets/music/dusk-watch.ogg) |

## 7. 언어판별 단어 발음

아래 표에는 각 언어판의 첫 26개 녹음이 있다. 소리를 재생하는 문제, 답 선택과 새 단어 소개에서 같은 단어 녹음을 사용한다. 내 단어장은 해당 언어판에 일치하는 표기가 있을 때 그 음원을 재사용한다.

| 언어판 | Chirp 3 HD 음성 | 재생용 음원 속도 | 확인 |
| --- | --- | --- | --- |
| 베트남어 | `vi-VN-Chirp3-HD-Aoede` | 0.75배 | 937/937 |
| 영어 | `en-US-Chirp3-HD-Kore` | 1배 | 3,000/3,000 |
| 일본어 | `ja-JP-Chirp3-HD-Aoede` | 1배 | 1,005/1,005 |
| 중국어 | `cmn-CN-Chirp3-HD-Orus` | 1배 | 1,005/1,005 |
| 한국어 | `ko-KR-Chirp3-HD-Aoede` | 1배 | 1,000/1,000 |

### 베트남어

| 단어 | 뜻 | 현재 발음 |
| --- | --- | --- |
| xin chào | 안녕하세요 | [듣기](../content/audio/xin-chao.mp3) |
| cảm ơn | 감사합니다 | [듣기](../content/audio/cam-on.mp3) |
| xin lỗi | 죄송합니다 | [듣기](../content/audio/xin-loi.mp3) |
| ăn | 먹다 | [듣기](../content/audio/an.mp3) |
| uống | 마시다 | [듣기](../content/audio/uong.mp3) |
| nước | 물 | [듣기](../content/audio/nuoc.mp3) |
| bạn | 친구 | [듣기](../content/audio/ban.mp3) |
| tôi | 저 | [듣기](../content/audio/toi.mp3) |
| có | 있다 | [듣기](../content/audio/co.mp3) |
| không | 안 ~하다 | [듣기](../content/audio/khong.mp3) |
| muốn | ~하고 싶다 | [듣기](../content/audio/muon.mp3) |
| là | ~이다 | [듣기](../content/audio/la.mp3) |
| một | 하나 | [듣기](../content/audio/mot.mp3) |
| hai | 둘 | [듣기](../content/audio/hai.mp3) |
| bao nhiêu | 얼마 | [듣기](../content/audio/bao-nhieu.mp3) |
| tạm biệt | 안녕히 가세요 / 계세요 | [듣기](../content/audio/tam-biet.mp3) |
| tên | 이름 | [듣기](../content/audio/ten.mp3) |
| gia đình | 가족 | [듣기](../content/audio/gia-dinh.mp3) |
| mẹ | 엄마 / 어머니 | [듣기](../content/audio/me.mp3) |
| bố | 아빠 / 아버지 | [듣기](../content/audio/bo.mp3) |
| rất | 아주 / 매우 | [듣기](../content/audio/rat.mp3) |
| đây | 여기 / 이것 | [듣기](../content/audio/day.mp3) |
| đó | 거기 / 그것 | [듣기](../content/audio/do.mp3) |
| kia | 저기 / 저것 | [듣기](../content/audio/kia.mp3) |
| khỏe | 건강하다 / 잘 지내다 | [듣기](../content/audio/khoe.mp3) |
| chúng tôi | 저희 (듣는 사람 제외) | [듣기](../content/audio/chung-toi.mp3) |

### 영어

| 단어 | 뜻 | 현재 발음 |
| --- | --- | --- |
| hello | 안녕하세요 (만났을 때 인사) | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/hello.mp3) |
| goodbye | 안녕히 가세요, 안녕히 계세요 (헤어질 때 인사) | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/goodbye.mp3) |
| thank | 고마움을 표현하다 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/thank.mp3) |
| I | 나 (문장의 주어) | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/I.mp3) |
| you | 너, 당신 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/you.mp3) |
| name | 이름 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/name.mp3) |
| friend | 친구 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/friend.mp3) |
| water | 물 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/water.mp3) |
| bread | 빵 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/bread.mp3) |
| drink | 마시다 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/drink.mp3) |
| school | 학교 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/school.mp3) |
| book | 책 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/book.mp3) |
| pen | 잉크로 쓰는 펜 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/pen.mp3) |
| family | 가족 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/family.mp3) |
| mother | 어머니 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/mother.mp3) |
| father | 아버지 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/father.mp3) |
| one | 하나 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/one.mp3) |
| two | 둘 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/two.mp3) |
| three | 셋 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/three.mp3) |
| today | 오늘 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/today.mp3) |
| tomorrow | 내일 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/tomorrow.mp3) |
| morning | 아침 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/morning.mp3) |
| bus | 버스 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/bus.mp3) |
| train | 기차 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/train.mp3) |
| left | 왼쪽의 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/left.mp3) |
| right | 오른쪽의 | [듣기](../../assets/audio/pronunciation/en-US-Chirp3-HD-Kore/right.mp3) |

### 일본어

| 단어 | 뜻 | 현재 발음 |
| --- | --- | --- |
| こんにちは | 안녕하세요 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/125aeadf27b0459b8760c13a3d80912dfa8a81a68261906f60d87f4a0268646c.mp3) |
| ありがとう | 고마워요 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/5773be7d3dedf7cbda8a0ea503873b85d558dcbb78a636f491ed206a375eda3f.mp3) |
| すみません | 실례합니다 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/20c644122287a484288cfe443fa5362c448bcbc8ab5adaa4f505ca0122ba805a.mp3) |
| 私 | 저, 나 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/53f24f734e7083e2a1c48dcea6b1020b83f2c7c3092d283ae5dd34b968d7be9e.mp3) |
| 名前 | 이름 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/7ec26292414bccefa35290004928d8cf8f5e19d2bfb8b0c0322ee9e8b2854349.mp3) |
| はじめまして | 처음 뵙겠습니다 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/1a7b00c2059a05e6e47ca584d7c2e243da64e90f2d6a8b1d48489be7381ee458.mp3) |
| はい | 네 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/8f90d85ec13a0b1b12d81203f2f3262ca156028a94aeaf91ae52fcd5a9de4170.mp3) |
| いいえ | 아니요 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/48ef2b674823d03d45863e46e4706682f9588ef1d13921134ae3a8508483ffb5.mp3) |
| 一 | 하나, 1 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/6f649784b6e2de3737fe7de539cca2250dbe8f5b5d8a40ce60dd7fc56205ad41.mp3) |
| 二 | 둘, 2 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/5f945f18ef58973201d6df7fc5efda98c57557242b02afb62e8023aacc832b54.mp3) |
| 三 | 셋, 3 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/93663a351728650fd9e971a97b44a6240558e0dc3da048fe22e19b7dc45cd3ff.mp3) |
| 水 | 물 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/327b54d04f71f2126114d9d61d4c3640ca0fc5b30878ad28416ff634a51a712d.mp3) |
| パン | 빵 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/433c68371a3d55886bbda3a6ff24cb1644f6cc02d2b3f299825fe80bec1c9ac2.mp3) |
| お茶 | 차 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/d56d29df4445ad66853362101aa4569ff902f2c30caf19eb5b0f95fed55a4726.mp3) |
| 友達 | 친구 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/93015cdfdcb0f67afdb4c02087a6e610ca0249d3215487ba86bfde18ffdd8f0b.mp3) |
| 母 | 어머니 (자기 가족) | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/27fc5e9108a2f8b12a7800639deb997906a75d88a52e94021a45c46639cc888e.mp3) |
| 父 | 아버지 (자기 가족) | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/3497b4c6e6d4bf140a29eb5d8230c6114d9588562652dff8ece346f622e770ec.mp3) |
| これ | 이것 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/f0b5ecd06b9a3cd1474acde81f4155b28c403f774164d93fda3e6f30fa170589.mp3) |
| あれ | 저것 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/c3fc1fc547e5003078b99187395305f408578a2ada217421c2e5aee143cba715.mp3) |
| どこ | 어디 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/90cd87d006829630f943f93bcb9a6e336afa13af4991ffeb9c7151b28bb9e40f.mp3) |
| 右 | 오른쪽 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/14ab1f2bce0a87771f101516843032895bf8cf2905a5ce32f3e521c34f8dc350.mp3) |
| 左 | 왼쪽 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/e2e0c454e5d5318643907d75393de605324c1f69a554ae3d9efa2b6f2a6663b4.mp3) |
| 駅 | 역 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/53e5e276999d5674f7c322564a9c45d89dd01a08fadee9761f22a67f3fad076f.mp3) |
| バス | 버스 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/2cc0af026c1155c76edd75ce4b0d00b2b91e499a712cffa4b2dadf49eb7d305e.mp3) |
| 今日 | 오늘 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/5c9cf5e0dd47dc80ac046d84c26886ec532668448d339ab524ddb876103b26e4.mp3) |
| 明日 | 내일 | [듣기](../../assets/audio/pronunciation/east-asian/ja-JP-Chirp3-HD-Aoede/6450d5f86685fd01626e21bb95250884e5ac22408cb58038a5caaa9fecc1654e.mp3) |

### 중국어

| 단어 | 뜻 | 현재 발음 |
| --- | --- | --- |
| 你好 | 안녕하세요 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/670d9743542cae3ea7ebe36af56bd53648b0a1126162e78d81a32934a711302e.mp3) |
| 谢谢 | 고마워요 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/1bf7ac688560d3b0f11d5d80686020760300e0b0c57fd0b83b5a9aacc67d4037.mp3) |
| 对不起 | 미안합니다 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/73cc81388c9bd644a7fc3a07e6a29f8f032f4f64c108dd84ce7810793343bda6.mp3) |
| 再见 | 안녕히 가세요 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/c90a1cdb561d0269284d52e41013bb2bd68e3b61e186db87e03ebced48b00d60.mp3) |
| 我 | 저, 나 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/b70bb4acc0484cf040de4c07c60f9db722283da2c4a672c39291de621e92c33f.mp3) |
| 你 | 당신, 너 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/a0c7716669b5ded0d8051abfc232b828d489f7d889b2928eefcf43f0b8f495d6.mp3) |
| 名字 | 이름 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/6773310492a96fcf96035a33dc957b7f552d26dd6630bc2c14189d2e6aa723ee.mp3) |
| 水 | 물 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/327b54d04f71f2126114d9d61d4c3640ca0fc5b30878ad28416ff634a51a712d.mp3) |
| 茶 | 차 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/7e005ba311f86fa76eb028796ba28ad3e81f594c7c75fd6a7fbbdc89deb511d4.mp3) |
| 米饭 | 밥, 쌀밥 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/e233a13a49e5110647b505962b1e6b36264fdb70cd7e8afff2cdd6532c0779d1.mp3) |
| 爸爸 | 아빠, 아버지 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/d45ce71dd359d0e71e08dcfc2946f92804659f6141180460e366871c95f0bca9.mp3) |
| 妈妈 | 엄마, 어머니 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/45f1364f08aed165934542d80884ffcfbcb991021f5a4ee3f077457b60e9fa80.mp3) |
| 朋友 | 친구 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/677aad1a0ee44cd64f79887236a96c3a7234fb6c1b9289f3354eaedee0d56942.mp3) |
| 学生 | 학생 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/13a58ec2074e014ae64e5c360193b1d2d32a594a78713f22b0984d510e281eb9.mp3) |
| 一 | 하나, 1 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/51a75f4634dfa8598a0a1436da0b7764830edd1f3a97661222387da2fe2b38d1.mp3) |
| 二 | 둘, 2 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/084b42f6e95e4e6545e236975ade8e205383fefe1021c9d793f758c21f9377dc.mp3) |
| 三 | 셋, 3 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/a4c3313deb180960469d0e79a770b9deee47fdeed74fe0f74d0bf51006fcc4f0.mp3) |
| 请问 | 실례지만, 여쭤볼게요 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/42be23d8344a497124dca6fba07f0b841b15ae367f1100a68dafd7da3f06ee03.mp3) |
| 多少 | 얼마, 몇 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/fb8f01cb6d4be28b2e0b326fb16d80064bb17dec99e913d2ec6a9d79ea3b25db.mp3) |
| 钱 | 돈 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/0eb863c78da3e38b6b92d1f3999566e5d8e17a6f700a112c8993cf6bfc48f70b.mp3) |
| 左 | 왼쪽 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/e2e0c454e5d5318643907d75393de605324c1f69a554ae3d9efa2b6f2a6663b4.mp3) |
| 右 | 오른쪽 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/14ab1f2bce0a87771f101516843032895bf8cf2905a5ce32f3e521c34f8dc350.mp3) |
| 地铁 | 지하철 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/b8466cd555e689929442ee0d22e2c7f723415283e15e2403a995bc30699e2233.mp3) |
| 车站 | 정류장, 역 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/abee017e1b03833b08dcfd5e3b88ea7e874985999e849201f9d54f52aa2d4b84.mp3) |
| 今天 | 오늘 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/d5f5a7a010731feb6cc67fcbde1bc7133c86019f6d88186e5075344f59de5ff5.mp3) |
| 明天 | 내일 | [듣기](../../assets/audio/pronunciation/east-asian/cmn-CN-Chirp3-HD-Orus/b1d841b978fb524c350a0c4e32ab661ab1742147e1b1a208b96ccc37a6d28c4e.mp3) |

## 작동 검증

- 검토표가 직접 링크하는 로컬 오디오 147/147개를 끝까지 디코딩했다. WAV 40개, 단어 MP3 104개, 배경음 OGG 3개다. 사람의 음색 선호와 패드 스피커에서 들리는 크기는 아래 청취 항목에 남긴다.
- 무기 3종과 적 16종의 조합 48/48개를 검사했다. 금속·목재·비장갑의 재질에 맞는 음원으로 연결된다. 같은 일제사격에서는 첫 발에만 발사음이 난다.
- 보스 5종의 등장, 격퇴 코인, 정답·오답, 레벨업, 바리케이드의 타격·파괴·수리, 성문 돌파 경로를 검사했다. 바리케이드를 부순 마지막 타격에서는 파괴음만 한 번 난다.
- 효과음 WAV 29/29개는 게임의 합성 샘플 또는 원본 녹음에 평상시 볼륨을 적용한 값과 대조했다. 길이가 일치하고 샘플 차이는 16비트 PCM 기준 최대 1단위다. 정답·보급은 합쳐 한 번, 웨이브와 시간대 방어 성공음은 둘 중 하나만 재생한다. 성벽 체력이 0이 되면 U6A가 한 번 울리고, 웨이브 시작은 무음이다. 구매·강화·수리의 성공·실패 분기와 발음 중 감쇠도 검사했다.

## 선택 후 청취

- 발음이 나오는 중 레벨업했을 때 발음은 또렷하고, 마지막 폭죽은 묻히지 않는지 듣는다.
- 일반 적 피격·방어구·나무 바리케이드·성문 충격을 구분할 수 있는지 듣는다.
- 상점의 구매 성공과 무기 강화 성공이 구분되고, 구매 실패 때 성공음이 나지 않는지 확인한다.
- 패드 스피커와 이어폰에서 다발 공격, 코인, 퀴즈 피드백이 겹쳐도 너무 날카롭거나 크지 않은지 확인한다.
