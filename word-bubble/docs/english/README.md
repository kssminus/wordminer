# 워드버블-영어

[그림 단어장 150쌍 열기](word-pairs.html) · [1~5단계](pairs/01-05.png) · [6~10단계](pairs/06-10.png) · [11~15단계](pairs/11-15.png) · [16~20단계](pairs/16-20.png) · [21~25단계](pairs/21-25.png) · [26~30단계](pairs/26-30.png)

단어장은 영어와 한국어로 검색할 수 있다. 그림을 누르면 파닉스와 함께 크게 볼 수 있다. 영어 프로젝트를 생성한 후 `node tools/english-gallery.cjs`로 HTML을 갱신한다. 단계별 PNG는 2026-12-16 기준이다.

[처음 화면](intro.png) · [오늘의 단어](apple.png) · [파닉스 읽는 법](read.png) · [한눈에 보기](overview.png) · [본 게임](basketball.png)

워드버블의 한국어 사용자용 영어판이다. 매 단계 새 단어 5개를 익히고 복습을 섞어 30단계에 걸쳐 150개를 배운다. 기본 문제와 듣기를 합쳐 1,180문제다. 패키지와 Mac 사용자 데이터 폴더가 중국어판과 달라 진도·오답·구매 권한이 섞이지 않는다.

## 읽기 연습

1. **오늘의 단어**에서 그림, 영어, 철자 묶음과 한국어 뜻을 본다. 방울을 누르면 단어 전체를 다시 듣는다. **천천히 듣기**는 같은 녹음을 음높이를 유지하며 0.72배 속도로 들려준다.
2. **읽는 법 보기**에서 왼쪽부터 묶음을 눌러 입술과 혀의 움직임을 읽는다. 예를 들어 `a·pp·le`의 `pp`를 누르면 `pen`에서 같은 소리를 내는 `p`를 강조하고 예시 단어 전체를 재생한다. 묵음은 소리를 내지 않는다고 안내한다.
3. **이어 듣기**로 원래 단어를 다시 듣고 따라 읽는다. **돌아가기** 또는 뒤로 가기를 누르면 보던 자리로 돌아간다. 한눈에 보기와 모아 복습에서도 카드의 파란 철자 묶음을 누르면 해당 단어의 읽는 법을 확인할 수 있다.

묶음은 해당 단어를 읽는 데 도움을 주는 단위다. 예를 들어 `tea`와 `bread`의 `ea`는 서로 다른 소리 예시를 쓴다. 읽기 팁은 미국식 녹음을 따라 하기 위한 안내이며 한글로 적은 소리는 근삿값이다. [파닉스 지도 참고 자료](https://www.readingrockets.org/sites/default/files/2023-10/Keys%20to%20Literacy%20Systematic-Phonics-Scope-and-Sequence.pdf)

## 개발과 빌드

저장소의 `word-bubble` 폴더에서 실행한다. Node.js, FFmpeg(libmp3lame 포함), Godot 4.7.2와 같은 버전의 내보내기 템플릿을 사용한다. Android는 Python 3, JDK 17과 Android SDK가 필요하다. Godot 편집기에서도 SDK와 JDK 경로를 설정한다. 실행 파일이 PATH에 없으면 `GODOT` 환경 변수로 지정한다.

```sh
# 영어 프로젝트 생성과 개발용 실행
node tools/english.cjs
"${GODOT:-godot}" --path build/english/project --headless --import
"${GODOT:-godot}" --path build/english/project

# 영어판 회귀 시험과 두 플랫폼 빌드
node tools/english.cjs --test --mac --android
```

- `build/english/word-bubble-en-mac.zip`에 30단계를 모두 플레이할 수 있는 Mac 앱이 들어 있다.
- `build/english/word-bubble-en-debug.apk`는 `com.wordbubble.en` 디버그 빌드다. 1~5단계는 무료이며, 6~30단계는 진도에 따라 열리는 1,900원 전체판으로 설정했다. 영어판 원스토어 공개키가 없는 빌드에서는 결제와 복원이 비활성화된다.
- 별도 체험 패키지가 필요한 경우 `node tools/english.cjs --trial`로 `com.wordbubble.en.trial`을 만든다. 이 빌드는 항상 결제를 차단한다.
- `build/english/project`는 [빌드 도구](../../tools/english.cjs)가 다시 만드는 임시 프로젝트다. 게임 로직은 [공유 소스](../../game/), 영어판 데이터는 [영어 자료](../../editions/en/)에서 수정한 후 재생성한다.

## 자료와 시험

- [단어와 뜻](../../editions/en/course.json)의 세 자리 번호는 [공통 단계표](../../game/lesson.gd)의 슬롯에 대응한다. 영어판에서는 `en-100`처럼 저장한다. 영어판을 빌드할 때는 [영어판 전용 그림](../../editions/en/words/)에서 같은 번호의 PNG, SVG 순서로 찾는다. 둘 다 없으면 [공통 그림](../../assets/words/)의 `zh-번호.svg`를 복사한다. 현재 공통 137개와 영어판 전용 13개를 사용한다.
- [바뀐 카드 3장](updated-cards.png) 중 17단계 `face`와 25단계 `doctor`는 영어판 전용이다. 22단계 `table tennis`는 중국어판 `乒乓球`와 그림을 공유한다. [탁구 음성](../../editions/en/audio/table-tennis.mp3)은 같은 목소리의 `table`과 `tennis` 녹음을 이어 만들었다. 기존 저장 기록의 `hit`과 `치다`는 불러올 때 새 표기로 바뀐다.
- [파닉스](../../editions/en/phonics.json)의 각 행에는 철자 묶음, 그 순서에 맞는 소리 코드, 한 문장 팁이 있다. [소리 안내](../../editions/en/sounds.json)는 코드별 발음 방법과 예시 단어를 정한다. 예시에서 대괄호로 감싼 철자가 강조된다. 현재 611개 묶음, 소리 예시 45개, 묵음 안내 1종을 제공한다.
- [프로젝트 영어 녹음](../../../assets/audio/pronunciation/manifest.js)의 en-US-Chirp3-HD-Kore 음성과 [Noto Sans](https://github.com/google/fonts/tree/main/ofl/notosans) 및 Noto Sans KR을 사용한다. 각 글꼴의 OFL 고지는 앱의 **설정 → 오픈소스 라이선스**에 포함한다.
- [파닉스 시험](../../tests/test_phonics.gd)은 모든 묶음의 버튼을 누르고 예시, 묵음, 원래 속도와 느린 녹음, 복습 화면 복귀를 검사한다. 공유 기능 변경 후에는 중국어판 회귀 시험도 실행한다.

## 원스토어 영어판 출시 빌드

[등록 작업지](../../../docs/onestore-wordbubble-en.md)에서 PID, AID, 서명 지문, 업로드 기록 및 후속 시험을 확인한다. 패키지는 `com.wordbubble.en`, 관리형 상품은 `wordbubble_en_full`이다. [판매 자료](onestore/)와 [판매 문안](onestore/listing-ko.md)은 영어판 전용이다.

macOS에서 위의 Godot, JDK, Android SDK 환경을 설정하고 `word-bubble`에서 실행한다.

```sh
node tools/english.cjs --test
python3 tools/release_english.py --cert-sha256 153b582c6eecae57fd361afc2e301c58a4f47556c707f9c545ecdad6647abae4
```

출시 도구는 영어판 전용 서명 자료와 ONEconsole 라이선스 공개키를 읽고, 패키지와 상품 ID를 검사한다. 출시 키의 암호는 Mac 키체인에서 가져온다. 출력 파일은 `build/english/word-bubble-en-release.apk`다. 업데이트 시 인증서와 패키지를 유지하고 기존 버전 코드보다 높은 값을 사용한다. 영어판 키를 잃어버렸다면 원본을 복구한다. 키를 새로 생성하면 기존 앱을 업데이트할 수 없다.

현재 Mac의 백업은 같은 기기에 있으므로 별도 보안 저장소에도 백업하고 암호는 분리 보관한다. 디버그 서명으로 설치한 태블릿에는 출시 서명 APK를 덮어쓸 수 없다. 기기의 기존 기록을 보존하고 별도 시험 환경을 사용한다.
