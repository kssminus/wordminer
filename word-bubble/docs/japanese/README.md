# 워드버블-일본어

[그림 단어장 150개](word-pairs.html) · [홈](home.png) · [단어 카드](school.png) · [읽는 법](reading.png) · [가나 표](kana.png) · [듣기 퀴즈](quiz.png) · [30단계](board.png)

한국어로 일본어를 처음 배우는 사람을 위한 오프라인 게임입니다. 1단계에서 물, 달걀, 빵, 생선, 밥을 익힌 뒤 뜻과 소리에 맞는 방울을 찾습니다. 한 단계에 새 단어 다섯 개씩, 30단계에서 150개를 배웁니다. 이전 단어가 다시 등장하는 횟수까지 세면 295개 목표와 1,180문제입니다.

## 공부하는 방법

- **가나 연습**은 홈과 단어 카드에서 열 수 있습니다. 히라가나와 가타카나를 바꿔 가며 기본음 46개, 탁음·반탁음 25개, 요음 33개를 눌러 보세요. 듣기 퀴즈는 선택한 표에서 다섯 문제를 냅니다. 소리가 같은 글자는 한 문제의 보기에 함께 나오지 않습니다.
- **오늘의 단어**에서 그림, 가나, 한국어 뜻을 봅니다. 한자를 쓰는 단어 129개에는 일상 표기를 함께 보여 줍니다. 게임의 일본어 방울에는 가나만 나옵니다.
- **읽는 법 보기**에서는 한 박자씩 눌러 들을 수 있습니다. 예를 들어 ぎゅうにゅう는 ぎゅ·う·にゅ·う 네 박자입니다. がっこう의 작은 っ에서는 한 박자 멈추고, こう에서는 모음을 한 박자 늘입니다. 촉음과 장음은 선택한 글자를 강조하고 단어 전체를 느리게 들려줍니다. 가나 표로 이동해도 보던 카드와 묶음이 유지됩니다.
- **모아 복습**은 틀린 단어부터 다섯 개씩 연습합니다. 한눈에 보기와 복습 카드의 파란 글자를 누르면 읽는 법으로 이동합니다. Mac에서는 스페이스바로 발음을 반복하고 Esc로 돌아갑니다.
- **그림 단어장**은 HTML 파일 하나를 브라우저로 열어 사용합니다. 단계, 한국어, 히라가나, 가타카나, 한자로 찾을 수 있습니다. 그림을 누르면 크게 보고 보통 속도와 느린 속도로 들을 수 있습니다.

## 빌드

[원스토어 등록 기록과 출시 서명 절차](../../../docs/onestore-wordbubble-ja.md) · [판매 문안](onestore-listing.md) · [등록 이미지](onestore/)

저장소의 `word-bubble`에서 실행합니다. Node.js, FFmpeg(libmp3lame), Godot 4.7.2와 같은 버전의 내보내기 템플릿이 필요합니다. Mac 앱의 로컬 서명에는 macOS의 codesign, plutil, ditto를 사용합니다. Android에는 Python 3, JDK 17, Android SDK가 필요합니다. Godot 편집기에도 SDK와 JDK 경로를 설정하세요.

```sh
node tools/japanese.cjs
"${GODOT:-godot}" --path build/japanese/project --headless --import
"${GODOT:-godot}" --path build/japanese/project

node tools/japanese.cjs --test --mac --android
node tools/japanese-gallery.cjs
```

- `build/japanese/word-bubble-ja-mac.zip`은 로컬 테스트용 서명을 적용한 전체판입니다. 30단계를 순서대로 엽니다. 개발자 ID 서명과 공증은 포함하지 않습니다.
- `build/japanese/word-bubble-ja-debug.apk`는 `com.wordbubble.ja` 디버그 빌드입니다. 가나 연습과 1~5단계가 무료입니다. 6~30단계는 기존 정책을 따라 1,900원 일회 결제로 설정했습니다. 스토어 등록과 실제 결제는 별도입니다. 일본어판 전용 공개키 `WORDBUBBLE_JA_ONESTORE_PUBLIC_KEY`가 없으면 구매와 복원이 차단됩니다. 상품 ID는 `wordbubble_ja_full`입니다.
- 별도 체험판이 필요하면 `node tools/japanese.cjs --trial`로 `com.wordbubble.ja.trial`을 만듭니다. 이 패키지는 결제를 차단합니다.
- `build/japanese/project`는 다시 생성됩니다. [공유 게임](../../game/), [일본어 과정](../../editions/ja/course.json), [가나 표](../../editions/ja/kana.json)를 수정한 뒤 빌드하세요. Android는 패키지, Mac은 Godot의 앱 이름으로 저장 경로가 분리됩니다.

## 콘텐츠와 검증

- [기존 일본어 과정](../../../data/ja-curriculum.js)에서 고른 원본 ID를 저장과 복습에 사용합니다. 단계 순서는 일본어 과정 파일의 배열 순서를 따릅니다. 그림은 공통 123개, 영어판 7개, 일본어판 전용 20개입니다.
- 일본어 음성은 모두 `ja-JP-Chirp3-HD-Aoede`입니다. 원음 135개와 표기대로 읽도록 재합성한 [교정 음원 15개](../../editions/ja/audio/)를 사용합니다. 일본어판 전용 파일이 우선합니다. 단어의 느린 음성은 같은 녹음을 FFmpeg로 음높이를 유지하며 0.72배 속도로 만듭니다. 가나 208개는 같은 발음끼리 101개 녹음을 공유합니다. 빌드 중 외부 합성 API를 호출하지 않습니다.
- [Noto Sans JP](https://github.com/google/fonts/tree/main/ofl/notosansjp)에서 가나와 과정에 쓰인 한자를 추출했습니다. [글꼴 라이선스](../../editions/ja/OFL.txt)와 Noto Sans KR 라이선스는 앱 설정에서도 볼 수 있습니다.
- [단어 시험](../../tests/test_lesson.gd)은 문제 순서·중복·표기와 글꼴을, [읽기 시험](../../tests/test_phonics.gd)은 433개 묶음·음원·카드 복귀를, [가나 시험](../../tests/test_kana.gd)은 글자별 터치와 퀴즈 오답 처리를 검사합니다. [게임 시험](../../tests/test_game.gd)은 30단계를 진행하며 득점, 잠금 해제, 재시작, 방울 위치와 크기 복원을 확인합니다.
