# WordMiner

광산을 탐험하고 단어 퀴즈를 풀어 광석을 캐는 한국어 기반 언어 학습 게임입니다. 웹과 네이티브 Android에서 영어·베트남어 두 과정을 플레이할 수 있습니다.

| 학습 과정 | 학습 항목과 예문 | 레벨 | 광산 | 발음 |
| --- | ---: | ---: | ---: | --- |
| 한국어로 영어 배우기 | 3,000 | 1,000 | 200 | Chirp 3 HD Kore |
| 한국어로 베트남어 배우기 | 810 | 270 | 54 | Chirp 3 HD Aoede |

광맥을 누르면 퀴즈가 시작됩니다. 기본 채광 성공으로 레벨이 오르면 바로 새 단어가 열리고, 단어장에서 단어·예문 발음을 들을 수 있습니다. 웹과 앱은 학습 데이터와 녹음 음원을 공유하지만, 언어별 학습 진도는 각 환경에 따로 저장됩니다.

## 웹 실행

저장소 루트에서 로컬 웹 서버를 열고 [WordMiner 웹 게임](http://127.0.0.1:8000/WordMiner.html)에 접속합니다.

```sh
python3 -m http.server 8000 --bind 127.0.0.1
```

웹의 픽셀 광산 화면은 Phaser를 CDN에서 불러옵니다. [WordMiner-Prototype.html](WordMiner-Prototype.html)은 초기 프로토타입이며, 현재 게임의 진입점은 [WordMiner.html](WordMiner.html)입니다.

## Android 빌드와 설치

JDK 17, Android SDK Platform 36, Node.js가 필요합니다. SDK 경로를 설정한 다음 저장소 루트에서 실행합니다.

```sh
cd android-native
./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

Android 8.0(API 26) 이상이 필요합니다. 예문 MP3를 포함한 디버그 APK는 약 91.7 MiB입니다. 안드로이드 에뮬레이터에서 두 언어의 예문 재생을, 갤럭시 탭 SM-T583에서 무선 설치와 기존 학습 진도 보존을 확인했습니다. Google Play에 출시된 버전은 아닙니다. [Android 상세 안내](android-native/README.md)

## 문서

- [게임 기획과 교육과정](A.기획.md)
- [그래픽 방향과 구현 현황](C.그래픽방향.md)
- [아트 에셋과 타일 시트](assets/README.md)
- [효과음 출처](assets/audio/SOURCES.md)
- [단어·예문·성조 음원 생성과 검수](assets/audio/pronunciation/VIETNAMESE.md)
- [요청별 진행 현황](context_progress.md)
