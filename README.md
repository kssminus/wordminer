# WordMiner

광산을 탐험하고 단어 퀴즈를 풀어 광석을 캐는 한국어 기반 언어 학습 게임입니다. 웹과 네이티브 Android에서 영어·베트남어·일본어·중국어 네 과정을 플레이할 수 있습니다.

| 학습 과정 | 학습 항목과 예문 | 레벨 | 광산 | 발음 |
| --- | ---: | ---: | ---: | --- |
| 한국어로 영어 배우기 | 3,000 | 1,000 | 200 | Chirp 3 HD Kore |
| 한국어로 베트남어 배우기 | 810 | 270 | 54 | Chirp 3 HD Aoede |
| 한국어로 일본어 배우기 | 1,005 | 335 | 67 | Chirp 3 HD Aoede |
| 한국어로 중국어 배우기 | 1,005 | 335 | 67 | Chirp 3 HD Orus |

시작 메뉴에서 새 게임을 만들거나 저장한 게임을 이어 할 수 있습니다. 한 게임에서 선택한 언어는 고정되며, 같은 언어의 게임도 여러 개 만들어 각각 저장할 수 있습니다. 로컬 프로필은 로그인과 무관하고, 브라우저와 Android 기기 사이에서 동기화되지 않습니다.

광맥을 누르면 퀴즈가 시작됩니다. 기본 채광 성공으로 레벨이 오르면 바로 새 단어가 열리고, 단어장에서 단어·예문 발음을 들을 수 있습니다. 시작 메뉴의 옵션에서는 효과음을 끄거나 선택한 게임 하나만 초기화할 수 있습니다.

## 원스토어 Android 출시 자료

[등록 가이드](docs/onestore-release.md) · [새 앱용 작업지](docs/onestore-new-app-template.md) · [워드버블-중국어 등록 이력과 남은 단계](word-bubble/docs/onestore-history.md)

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

Android 8.0(API 26) 이상이 필요합니다. 네 언어의 녹음 파일을 포함한 디버그 APK는 약 143.8 MiB입니다. Android 가방에는 광석 아이콘과 용량이 표시되며 상점에서 더 큰 가방을 살 수 있습니다. 공개 순위는 앱과 서버 코드가 있지만 온라인으로 배포하지 않았습니다. Google Play에 출시된 버전은 아닙니다. [Android 상세 안내](android-native/README.md)

## 문서

- [게임 기획과 교육과정](A.기획.md)
- [그래픽 방향과 구현 현황](C.그래픽방향.md)
- [아트 에셋과 타일 시트](assets/README.md)
- [효과음 출처](assets/audio/SOURCES.md)
- [단어·예문·성조 음원 생성과 검수](assets/audio/pronunciation/VIETNAMESE.md)
- [일본어·중국어의 어휘와 발음](assets/audio/pronunciation/JAPANESE-MANDARIN.md)
- [Android 공개 순위 서버](leaderboard/README.md)
- [요청별 진행 현황](context_progress.md)
