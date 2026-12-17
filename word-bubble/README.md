# Word Bubble

한국어 뜻과 중국어·영어·일본어 단어를 짝짓는 오프라인 Godot 4.7 게임이다. 가로형 태블릿 터치와 Mac 마우스를 지원한다. 세 앱은 게임 규칙, 30단계 구성, 진도에 따른 복습 방식을 공유하고 저장 기록과 구매 권한을 따로 관리한다.

| 앱 | Android 패키지 | 전체판 ID | 개발 프로젝트 |
| --- | --- | --- | --- |
| 워드버블-중국어 | `com.wordbubble.ch` | `wordbubble_ch_full` | 이 폴더에서 직접 실행 |
| 워드버블-영어 | `com.wordbubble.en` | `wordbubble_en_full` | [영어판 준비와 실행](docs/english/README.md) |
| 워드버블-일본어 | `com.wordbubble.ja` | `wordbubble_ja_full` | [일본어판 준비와 실행](docs/japanese/README.md) |

일본어판은 [가나 연습](docs/japanese/kana.png), [읽는 법](docs/japanese/reading.png), [그림 단어장 150개](docs/japanese/word-pairs.html)를 제공합니다. [일본어판 준비와 실행](docs/japanese/README.md)에서 빌드와 학습 방법을 확인할 수 있습니다.

영어판에는 [오늘의 단어](docs/english/apple.png)와 [파닉스 읽는 법](docs/english/read.png)이 있다. 단어별 철자 묶음과 소리 내는 방법을 익히고 느린 속도와 보통 속도로 들을 수 있다. 아래의 원스토어 등록 이력, 단어 학습 예시와 빌드 명령은 중국어판 기준이다.

## Android 무료 체험과 전체판

원스토어 앱은 1~5단계와 해당 단어 복습을 기간 제한 없이 제공한다. 6~30단계는 **1,900원 한 번 결제**로 이용할 수 있다. 구매 후에도 앞 단계를 마치면 다음 단계가 열리는 학습 순서는 유지된다. Mac은 기존 30단계 구성을 유지한다.

- 홈의 **보호자 메뉴**, 스테이지의 **전체판**, 5단계 완료 화면의 **전체판 안내**에서 가격을 확인한다. 보호자 계산 문제와 최종 확인을 통과해야 원스토어 결제창으로 이동한다. 광고와 정기 결제는 없다.
- 재설치 후 같은 원스토어 계정으로 **구매 복원**을 선택하면 이용권을 다시 확인한다. 학습 기록은 기기 내부에 저장하며 복원에 포함되지 않는다. 결제 정보를 확인할 수 없으면 1~5단계를 계속 이용할 수 있다.
- 원스토어 V21 관리형 상품 `wordbubble_ch_full` 하나를 사용한다. 앱은 구매 전 보유 여부와 KRW 1,900원 가격을 확인한다. 구매 결과를 다시 조회하고 영수증 서명과 구매 상태, 패키지명, 상품 ID를 검증한 뒤 구매를 승인한다. 이용권을 소비하지 않는다.
- 앱 시작과 복귀 시 소유권을 확인한다. 오프라인에서는 앱 내부에 보관한 영수증의 서명을 재검증한다. 정상 조회에서 미보유가 확인되면 이용권만 해제하고 진도와 기록을 남긴다. 서버에서 실시간으로 환불을 통보받는 구조는 없으므로 오프라인 중에는 변경이 반영되지 않는다.

[원스토어 등록 이력과 다음 할 일](docs/onestore-history.md) · [결제 시험·출시 서명·검증 메모](docs/onestore.md) · [다른 앱 등록 가이드](../docs/onestore-release.md) · [새 앱용 작업지](../docs/onestore-new-app-template.md)

### 오픈소스 라이선스

홈 오른쪽 위의 **설정 → 오픈소스 라이선스**에서 Godot 엔진의 MIT 라이선스, Noto Sans KR·SC 글꼴의 SIL OFL 원문, 엔진 구성 요소의 저작권 고지와 라이선스를 오프라인으로 읽을 수 있다. 본문을 위아래로 밀거나 마우스 휠을 사용한다. 뒤로 가기 또는 Esc를 누르면 설정으로 돌아간다. [Godot 라이선스](https://godotengine.org/license/)

## 단어 익히기

총 30단계이며 처음 도전할 때마다 새 단어 5개를 소개한다. 스테이지 선택 화면 아래의 세 버튼으로 10단계씩 이동한다. 그림과 간체, 병음, 한국어 뜻을 보면서 자동 재생되는 발음을 듣는다. 방울이나 다시 듣기 버튼을 누르면 반복 재생된다. Mac에서는 스페이스바도 쓸 수 있다.

- **한눈에 보기**에서 이번 단계의 모든 카드를 눌러 발음을 듣는다. 복습 단어와 새 단어가 구분된다.
- **연습하기**에서는 그림과 뜻에 맞는 간체 방울을 세 개 중에서 고른다. 틀린 방울도 발음을 들려준다. 시간 제한과 점수 변화는 없다. 기본은 새 단어만 연습하며 복습 단어를 포함하거나 연습을 건너뛸 수 있다.
- **재도전**은 바로 게임을 시작하거나 단어를 다시 볼 수 있다. 이어하기는 학습 화면을 거치지 않는다. 진행 중에는 일시정지 메뉴에서 단어 다시 보기를 선택할 수 있다. 다른 단계의 단어를 둘러봐도 진행 중인 판은 유지된다.
- **배운 단어 복습**은 클리어 화면에서 선택한다. 전체 카드를 다시 보거나 연습하고 결과 화면으로 돌아올 수 있다.

## 복습 방식

| 단계 | 새 단어 | 본 게임에 나오는 복습 단어 | 문제 수 |
| --- | ---: | --- | ---: |
| 1 | 5개 | 없음 | 20 |
| 2 | 5개 | 1단계 전체 5개 | 40 |
| 3~4 | 5개 | 직전 단계 앞 2개, 두 단계 전 3·4번째, 1단계 마지막 단어 | 40 |
| 5~30 | 5개 | 직전 단계 앞 2개, 두 단계 전 3·4번째, 네 단계 전 마지막 단어 | 40 |

본 게임에서 복습 단어도 문자 문제 세 번과 듣기 한 번을 모두 풀면 400점을 받는다. 스테이지 시작 전 연습에 복습 단어를 포함할지는 학생이 정한다.

홈의 **모아 복습**은 소개를 마친 단계의 단어를 다섯 개씩 연습하는 별도 모드다. 연습이나 본 게임에서 틀린 문제의 정답 단어를 우선하고, 그다음에는 최근 단계부터 고른다. 다섯 단어를 끝내면 진행 상황이 저장된다. 한 바퀴가 끝나기 전까지 완료한 단어는 다시 뽑지 않는다. 모아 복습에서 한 번에 맞힌 단어는 오답 목록에서 빠지고, 틀린 단어는 다음 바퀴에서도 우선한다. 진행 중인 본 게임의 저장과 점수에는 영향이 없다.

같은 패키지를 업데이트하면 0.1·0.2 버전에서 저장된 판은 기존 문제 순서와 목표 수로 끝까지 이어진다. 이전 단계의 클리어 기록은 유지된다. 새로 시작하는 판부터 확장된 과정을 사용한다. 이전 2~10단계에 추가된 단어는 스테이지 선택이나 모아 복습에서 볼 수 있다.

## 본 게임

- 오른쪽 문제와 뜻이 같은 방울을 누른다. 오답마다 지름이 10%씩 최대 150%까지 커진다. 연속 두 번 틀리면 정답에 별이 반짝인다.
- 단어마다 한국어 → 중국어, 중국어 → 한국어, 한국어 → 중국어로 맞힌 뒤 듣기를 푼다. 스피커나 스페이스바로 발음을 반복해서 들을 수 있다. 음악과 효과음을 꺼도 발음은 재생된다.
- 듣기 정답이 점수 칸에 도착하면 400점을 얻는다. 목표 단어를 모두 채운 뒤 남은 방울을 전부 터뜨리면 다음 스테이지가 열린다.
- 입구가 계속 막히면 방울의 이동과 팽창이 멈추고 3초 경고가 시작된다. 정답 방울을 터뜨려 새 방울이 들어갈 자리를 만들면 경고가 풀린다. 입구가 계속 막혀 있으면 게임이 끝난다.
- 일시정지 버튼이나 Esc로 멈출 수 있다. 이어하기는 기기마다 한 판을 저장한다. 위치, 커진 크기, 경고 시간, 문제 진행도, 진행 중인 보상, 잠금 해제 기록과 설정은 `user://word-bubble.cfg`에 저장된다.

## 개발 환경

저장소 루트에서 Node.js로 기존 Word Defense 중국어 자료와 폰트를 준비한다. 생성된 `word-bubble/content/`는 Git에 포함하지 않는다. 단어와 발음 1,005쌍 중 30단계는 서로 다른 단어 150개와 복습을 합쳐 295개 목표, 1,180문제를 사용한다. 단원 구성은 `game/lesson.gd`에 있다.

```sh
node word-bubble/tools/prepare.cjs
cd word-bubble
godot --headless --import
godot
```

음악과 효과음은 저장소에 포함되어 있다. 다시 합성하려면 Python 3와 FFmpeg를 준비하고 프로젝트 안에서 `python3 tools/compose.py`를 실행한다.

## 검증과 내보내기

프로젝트 안에서 실행한다. Godot 4.7.2와 같은 버전의 내보내기 템플릿을 사용한다. Android 디버그 빌드는 편집기에서 SDK와 JDK 17을 설정해야 한다.

```sh
godot --headless --script res://tests/test_lesson.gd
godot --headless --script res://tests/test_sound.gd
godot --headless --fixed-fps 60 --script res://tests/test_bubble.gd
godot --headless --fixed-fps 60 --script res://tests/test_overflow.gd
godot --headless --fixed-fps 60 --script res://tests/test_game.gd
godot --headless --fixed-fps 60 --script res://tests/test_study.gd
godot --headless --fixed-fps 60 --script res://tests/test_phonics.gd
godot --headless --fixed-fps 60 --script res://tests/test_kana.gd
godot --headless --fixed-fps 60 --script res://tests/test_store.gd
godot --headless --fixed-fps 60 --script res://tests/test_licenses.gd
mkdir -p build
godot --headless --export-release macOS build/word-bubble-mac.zip
python3 tools/prepare_android.py
godot --headless --export-debug "Android Trial" build/word-bubble-trial.apk
godot --headless --export-debug Android build/word-bubble.apk
```

고정 시간 간격으로 진행하는 테스트는 시뮬레이션과 게임 규칙을 검증한다. 실제 기기의 프레임 속도는 별도로 측정해야 한다.

### Android 빌드 설정

패키지명 변경 전에 설치한 게임과 체험판은 새 패키지와 별개의 앱으로 남는다. 기존 앱의 진도와 오답 기록은 새 앱으로 자동 이전되지 않는다. 기록이 필요한 기존 앱은 삭제하지 않는다.

- Godot 4.7.2의 `android_source.zip`이 필요하다. 위 준비 스크립트는 Android Gradle 템플릿을 로컬에 설치하고 `store/wordbubble.gradle`을 연결한다. 템플릿 위치가 다르면 `python3 tools/prepare_android.py /path/to/android_source.zip`으로 지정한다. Godot 편집기에서 템플릿을 다시 설치하면 준비 스크립트도 재실행한다.
- **Android Trial**은 `com.wordbubble.ch.trial`로 설치한다. 기존 게임과 저장소가 분리되며 실제 결제나 복원은 차단된다. 앱을 삭제하면 해당 앱의 진도도 삭제된다.
- **Android**는 정식 패키지 `com.wordbubble.ch`이다. 빌드 프로세스의 환경 변수 `WORDBUBBLE_ONESTORE_PUBLIC_KEY`에 콘솔에서 복사한 해당 앱의 Base64 RSA 공개키를 설정한다. 빌드 결과물의 매니페스트에 공개키가 포함된다. 개인키와 OAuth 비밀값을 넣지 않는다. 공개키가 없으면 디버그 빌드도 구매를 차단하고 출시용 빌드는 중단된다.
- 등록된 Sandbox 테스트 계정과 정식 패키지로만 결제 경로를 점검한다. 중국어판 출시 빌드는 macOS에서 `python3 tools/release_android.py`로 생성한다. [출시 키 관리와 복구](docs/onestore.md#release-signing)를 참고한다. 패드에 설치한 디버그 버전과 출시 버전의 서명은 다르다.
- 결제 상태를 모의하는 `tests/test_store.gd`는 내보내기 대상에서 제외된다. Java 서명 검사는 JDK 17과 Maven Central의 `org.json:json:20250517` JAR을 사용한다. 환경 변수 `JSON_JAR`에 JAR 경로를 설정하고 아래처럼 실행한다.

```sh
classes=$(mktemp -d)
javac --release 11 -cp "$JSON_JAR" -d "$classes" \
  store/src/main/java/com/wordbubble/ch/FullReceipt.java \
  store/src/test/java/com/wordbubble/ch/FullReceiptTest.java
java -cp "$classes:$JSON_JAR" com.wordbubble.ch.FullReceiptTest
```
