# 워드버블-일본어 Android 원스토어 등록 기록

[ONEconsole 신규 바이너리](https://dev.onestore.net/dev/apps/product/0001015207/android/new-binary-aab) · [앱 개발 문서](../word-bubble/docs/japanese/README.md) · [한국어 판매 문안](../word-bubble/docs/japanese/onestore-listing.md) · [이미지 7개](../word-bubble/docs/japanese/onestore/) · [출시 절차](onestore-release.md)

## 등록 및 결제

2026-12-16 사용자 승인으로 기존 원스토어 계정에서 일본어판을 신규 등록했다. 패키지명과 외부결제 미사용은 등록 후 변경할 수 없다는 안내를 확인했다. 상단 서비스 정보와 상품제목은 사용자가 입력했다.

| 항목 | 확인한 값 |
| --- | --- |
| 상품 | 워드버블-일본어 · Android 정식 출시 · 한국어 |
| PID / Android AID | `0001015207` / `OA01015207` |
| 패키지명 | `com.wordbubble.ja` |
| 배포 및 가격 | 대한민국 한 곳 · 무료 설치 0원 · 가나 연습과 1~5단계 무료 |
| 결제 | 원스토어 인앱 결제만 사용 · 외부결제 사용 안 함 |
| 관리형 상품 | `wordbubble_ja_full` · 워드버블 일본어 전체판 · 비소모성 일회 구매 |
| 가격 | 기본 1,728원 · 2026-12-17 저장한 상세 화면에서 대한민국 배포, 세금 포함 1,900원 확인 |
| 구매 효과 | 6~30단계 구매 제한 해제 · 진도에 따라 순차 개방 · 학습 기록은 기기별로 보관 |

## 출시 파일

| 항목 | 검증 결과 |
| --- | --- |
| 파일 | `word-bubble/build/japanese/word-bubble-ja-0.4.2-7-release.apk` · 60,676,988바이트 |
| Android | 0.4.2 (7) · 최소 API 24 · 대상 API 36 · arm64-v8a / armeabi-v7a |
| APK SHA-256 | `712ead6e0f99972e3ccf8a8d6e42b35c98aa187667d8c1de7dca0e56de04825f` |
| 인증서 SHA-256 | `57497fa4387fef2b0eee46a9d73d7b20a86913eb28f1294e4fe38a7ac8703d94` |
| 검사 | v2·v3 서명, 16KB 정렬, 디버그 플래그 없음, 일본어 과정 및 가나 일치, 그림 150개와 음원 401개 연결, 한·일 글꼴 고지, 상품 ID와 앱 전용 공개키 일치 |
| 서명 | 개발자가 APK를 직접 서명 · 서명키 미전송 · ONE store IAP SDK 21.04.00 |

### 같은 서명으로 후속 버전 만들기

릴리스 키와 공개 인증서, 결제 공개키는 로컬 `~/Library/Application Support/WordBubble/signing/com.wordbubble.ja/`에 있다. `~/WordBubble-Backups/com.wordbubble.ja/`는 같은 Mac에 있는 사본이며, 세 파일을 바이트 단위로 대조했다. 암호는 macOS 키체인 서비스 `WordBubble Android Release`의 `com.wordbubble.ja` 항목에 있다. 다른 Mac에서 복원하려면 기존 암호가 필요하다. 키 파일 사본에는 키체인 항목이 포함되지 않는다. 인증서 지문 불일치 시 기존 서명을 복구한다.

`word-bubble`에서 GODOT, ANDROID_HOME, JAVA_HOME을 설정하고 실행한다. 다음 버전은 먼저 버전 코드를 올린다.

```sh
node tools/japanese.cjs
python3 tools/release_japanese.py --cert-sha256 57497fa4387fef2b0eee46a9d73d7b20a86913eb28f1294e4fe38a7ac8703d94
```

실제 산출물은 `build/japanese/word-bubble-ja-release.apk`다. 등록용으로 버전을 붙여 복사하고 해시를 대조한다. 같은 패키지의 디버그 앱은 서명이 달라 덮어쓸 수 없다. 기존 학습 데이터를 보존하려면 별도 시험 기기를 사용한다.

## 출시 전 확인

- [x] 신규 바이너리 목록 재조회. 2026-12-17 00:05:07 KST에 등록된 7 / 0.4.2, 57.87 MB, 이름 일치, Android 권한 0개 확인. Android 개발자 인증은 미인증으로 표시됨.
- [x] Android 기본정보에서 Android Auto 및 광고 SDK 모두 아니오 확인.
- [ ] 공통정보의 수집정보 및 권리 증빙 확인
- [x] 2026-12-17 00:14 KST [판매정보](https://dev.onestore.net/dev/apps/product/0001015207/android/sales-info) 저장 후 재조회. 한줄설명 65자, 상세설명 806자, 권한설명, 키워드 8개, 아이콘, 대표 이미지, 화면 5장 확인. 키워드는 표시 순서만 다르다. 중국어판의 공개 지원 연락처 2개를 사용자 승인 후 적용하고 대조했다.
- [x] [연령등급](https://dev.onestore.net/dev/apps/product/0001015207/common/age-rating) · 2026-12-17 00:20:02 KST. 사용자가 설문을 완료하고 ONEconsole에서 설문완료 처리 후 GRAC 전체이용가, IARC 3+ 확인. [IARC 약관](https://web.iarcservices.com/terms?lang=ko-KR)과 등급 통지 목적의 원스토어 회원 이메일 제공(삭제 요청 시까지 보관)은 사용자 승인 후 진행했다.
- [x] [Sandbox](https://dev.onestore.net/dev/apps/product/0001015207/monetization/in-app/payment-test)에서 SM-T500에 로그인된 계정을 테스터로 등록하고 설정을 다시 조회했다. 00:40 KST 요금이 청구되지 않는 관리형 Sandbox에서 성공을 선택한 뒤 ‘전체판 구매를 확인했어요.’를 확인했다. 00:41 강제 종료·재실행 후 ‘전체판 이용 중’이 유지됐다. 설정 → 전체판 · 구매 복원 → 구매 복원 후 다시 성공 문구가 표시됐다. 콘솔에서 `wordbubble_ja_full` 1,900원 성공 1건, 구매확인 Y를 확인했다. 취소·계정 전환·환불은 시험하지 않았다.
- [x] [검증요청 화면](https://dev.onestore.net/dev/apps/product/0001015207/android/verification-request)에서 Sandbox 조건 해소 후 2026-12-17 00:43:12 KST 접수, 00:43:29 KST 검증 승인 확인. 배포 옵션은 직접 적용이다. 공개하지 않았다.

## 태블릿 설치 확인

2026-12-17 00:26 KST, 무선 ADB로 연결한 SM-T500의 일본어 디버그판에 학습 기록과 결제 저장값이 없었다. 사용자가 교체를 승인한 뒤 일본어판만 제거하고 0.4.2(7) 출시판을 설치했다. 기기 APK SHA-256은 위 등록 파일과 일치했다. 디버그 플래그가 없고 일본어 홈과 보호자 메뉴에서 1~5단계 무료, 6~30단계 125개 단어, 1,900원 한 번 결제 및 구매 복원 버튼을 확인했다. [원스토어 공식 배포처](https://m.onestore.co.kr/ko-kr/etc/marketDownloadGuide.omp)의 8.41.0 앱도 서명 검증 후 설치했다. 00:34 KST에 원스토어 서비스 8.8.0의 IapService가 기기에서 정상 조회됐다.

## 가상결제 시험 순서

1. [테스트 ID 등록/관리](https://dev.onestore.net/dev/apps/product/0001015207/monetization/in-app/payment-test)에서 일본어판을 선택하고 대한민국 시험 기기의 원스토어 ID를 Sandbox로 설정한다. 다른 앱의 등록은 이 앱에 적용되지 않는다.
2. 콘솔에 등록한 서명과 같은 위 출시 APK를 설치한다. 기존 디버그 앱과 충돌하면 데이터 삭제 없이 멈추고 기기와 보존 방법을 정한다. 시험 계정으로 원스토어 앱에 로그인하고 게임을 다시 시작한다.
3. 보호자 메뉴에서 확인 문제를 풀고 전체판 구매를 선택한다. 가상 성공·실패 선택창에서만 진행한다. 실제 결제수단이나 승인이 표시되면 취소한다.
4. 구매 내역에서 상품 ID, 금액과 구매 확인을 대조한다. 게임을 다시 열고 설정에서 복원한다. 같은 거래로 복원되는지, 추가 결제가 없는지 확인한다. [시험 목록](../word-bubble/docs/onestore.md)과 검증요청 화면을 다시 확인한다.

## 신고 검토 근거

일본어판은 광고, 사용자 간 대화, 위치 공유, 임의 콘텐츠 업로드, 확률형 아이템이 없는 단어 학습 게임이다. 보호자 확인 뒤 정해진 전체판을 한 번 구매할 수 있다. 150개 어휘와 구매 화면, 권한 목록을 확인했다.

- [공통정보](https://dev.onestore.net/dev/apps/product/0001015207/common/basic-info)를 다시 열었을 때 게임 / 캐주얼, 확률형 아이템 미포함, 외부결제 사용안함, 정보 수집 및 공유 아니오로 표시됐다. 공통정보의 안내문은 기기 내 저장도 수집·공유 범위에 포함한다. 일본어판은 [기록 관리](../word-bubble/game/record.gd)에서 진도와 오답을 기기의 `user://word-bubble.cfg`에 저장한다. 결제 플러그인은 원스토어 서비스와 통신하며 앱 전용 저장소에 영수증 원문과 서명을 보관한다. 기존 저장값은 변경하지 않았고 검증 메모에 실제 기기 내 저장 여부를 명시했다. 공개 전에 [수집정보 안내](https://onestore-dev.gitbook.io/dev/docs/apps/product/common-info/main-info/data)와 콘솔 안내의 적용 범위를 재검토한다.
- 게임 엔진, 폰트 및 음성은 [콘텐츠와 검증](../word-bubble/docs/japanese/README.md#콘텐츠와-검증) 및 [앱 내 라이선스](../word-bubble/game/license_data.gd)를 참고한다. 일본어판에서 사용하는 Noto Sans JP와 일본어 합성 음성을 포함해 증빙을 확인한다.
