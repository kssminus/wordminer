# 워드버블 원스토어 출시와 결제 검증

[등록 이력과 다음 할 일](onestore-history.md) · [새 앱 등록 가이드](../../docs/onestore-release.md) · [작업지 복사본 만들기](../../docs/onestore-new-app-template.md)

대한민국 Android용 운영 안내다. **앱은 무료로 배포하고, ‘워드버블 전체판’을 1,900원에 한 번 판매한다.** 1~5단계는 기간 제한 없이 이용할 수 있다. 결제하면 6~30단계의 구매 제한이 풀린다. 학습 진도에 따라 다음 단계가 열리며 구독료와 광고는 없다.

## 1. 정산정보 등록과 앱 설정

2026년 12월 13일 [ONEconsole](https://dev.onestore.net/)에서 **워드버블-중국어**의 Android 서비스 구분이 **정식 출시**, 상태가 **등록중**, 패키지 네임이 `com.wordbubble.ch`임을 확인했다. 정산정보 등록 후 **수익화 → 인앱 상품**에서 첫 상품 등록이 가능해졌다.

1. **수익화 → 인앱 상품 → 정산정보 등록**을 누르거나 [계정설정 → 정산정보](https://dev.onestore.net/dev/mypage/settings/payment)를 연다. 국내 개인 개발자는 비밀번호를 다시 입력한 뒤 주민등록번호와 본인 명의 원화 계좌정보를 콘솔에 직접 입력한다. **계좌 인증하기 → 등록** 순서로 진행한다. [정산정보 안내](https://onestore-dev.gitbook.io/dev/docs/member/info/settlement-info)
2. **Apps → 상품현황 → 워드버블-중국어**를 연다. **Android 상품관리 → 기본정보**에서 패키지 이름을 확인하고 Android auto와 광고 SDK 적용 여부를 모두 **아니오**로 설정한다. [Android 기본정보](https://onestore-dev.gitbook.io/dev/docs/apps/product/android/main-info)
3. 배포 지역을 대한민국으로 정하고 **수익화 → 앱 가격**에서 앱 가격을 **무료**로 설정한다. [앱 가격](https://onestore-dev.gitbook.io/dev/docs/apps/product/monetization/price-info)
4. **상품관리 → 공통정보 → 라이선스 관리**에서 이 앱의 **라이선스 키(Public Key)**를 복사한다. 결제 내역의 서명을 검증하는 값이다. 개발 담당자에게 패키지 이름과 함께 전달한다. OAuth Client secret, 서명키 파일과 비밀번호는 앱에 넣거나 공유하지 않는다. [라이선스 키 확인](https://onestore-dev.gitbook.io/dev/tools/billing/v21/pre)

## 2. 전체판 상품 하나 등록

**수익화 → 인앱 상품 → In-App 상품 등록**을 연다. 첫 등록 시 **외부결제 사용안함 확인** 창이 표시된다. 이 창에서 **확인**을 누르면 해당 상품의 외부결제 미사용 설정이 즉시 저장되며 이후 변경할 수 없다. 원스토어 인앱 결제만 사용하기로 결정한 경우에 진행한다. [인앱 상품 등록 절차](https://onestore-dev.gitbook.io/dev/tools/onesdk/android/store-setup/onestore-products)

| 항목 | 입력값 및 확인 사항 |
| --- | --- |
| In-App ID | `wordbubble_ch_full`을 입력하고 중복 체크한다. 저장 뒤 ID를 바꿀 수 없다. |
| In-App 상품제목 | 워드버블 전체판 |
| 상품 종류 | 관리형 상품(`INAPP`), 수량 1개, 비소모성 |
| 대한민국 현지가격 | **KRW 1,900원**으로 설정한다. 부가세를 포함한 판매가다. |
| 판매상태 | 2026-12-13에는 Android **등록중**이었다. 공개 후 **판매중**인지 다시 확인한다. |

**기본가격과 현지가격을 구분한다.** 기본가격은 세금을 제외한 금액이다. 콘솔에서 제공하는 가격 계산 결과를 확인하고 대한민국 소비자 가격을 1,900원으로 맞춘다. 환율 업데이트 후에도 다시 확인한다. 앱에 표시된 가격, 스토어 상품 조회 가격, 결제창의 할인 전 가격이 모두 1,900원이어야 한다. [가격 설정 기준](https://onestore-dev.gitbook.io/dev/docs/apps/product/monetization/inapp) · [국가별 세금](https://onestore-dev.gitbook.io/dev/docs/payment/tax_information)

비소모성은 앱이 구매를 확인하고 상품을 소비하지 않는 방식으로 구현한다. 구매 확인이 3일 내에 끝나지 않으면 자동 환불될 수 있다. 모의 결제에서 구매 확인과 복원까지 점검한다. [영구성 상품과 구매 확인](https://onestore-dev.gitbook.io/dev/tools/billing/v21/ov)

## 3. 실제 과금 없이 테스트 계정 준비

**등록하지 않은 ID로 결제하거나 ‘상용테스트’를 선택하면 실제 요금이 발생할 수 있다.** 이 절차는 Sandbox만 사용한다. [결제 테스트 및 보안](https://onestore-dev.gitbook.io/dev/tools/billing/v21/test)

2026년 12월 13일 기준 원스토어에 `wordbubble_ch_full`의 국내 판매가 1,900원과 Sandbox 계정 1개가 등록됐다. 패드에 설치한 테스트 앱은 **워드버블-중국어**(`com.wordbubble.ch`)다. 기존 **Word Bubble**과 **워드버블 체험판**은 별도 앱이며 학습 기록을 공유하지 않는다.

테스트 APK는 `WORDBUBBLE_ONESTORE_PUBLIC_KEY`를 설정한 빌드 환경에서 `godot --headless --export-debug Android build/word-bubble-onestore-debug.apk`로 만든다. 공개키는 빌드 시 주입하므로 재빌드할 때도 설정해야 한다. 디버그 서명본은 출시용으로 제출하지 않는다. Sandbox 여부는 로그인한 원스토어 계정의 설정에 따라 결정된다.

1. **수익화 → 인앱 상품 → 결제테스트 → 테스트 ID 등록/관리**에서 테스트용 원스토어 회원 ID를 조회한다.
2. **Sandbox**를 선택하고 등록한다. 목록에서 해당 앱과 ID의 결제환경을 재확인한다. 기존 설정을 바꿨다면 해당 행을 저장하고 게임을 완전히 종료한 뒤 다시 시작한다.
3. 테스트가 허용된 Android 기기에서 원스토어 앱에 같은 ID로 로그인한다. 다른 계정 전환 테스트를 위해 보유 이력이 없는 두 번째 ID도 Sandbox에 등록한다. 개인 학습 기록이 있는 기기에서는 앱을 삭제하거나 데이터를 초기화하지 않는다.
4. 해당 앱의 라이선스 키를 적용한 `com.wordbubble.ch` 빌드로 테스트한다. 내부 체험판 `com.wordbubble.ch.trial`은 결제와 복원이 차단된다. **가상 성공·실패 선택 화면**을 확인한다. 실제 결제수단 입력이나 승인이 나타나면 즉시 취소하고 계정과 결제환경을 재확인한다. [테스트 계정과 기기 준비](https://onestore-dev.gitbook.io/dev/tools/onesdk/android/store-setup/onestore-test-id)

<a id="purchase-tests"></a>

## 4. 구매 전후 검증표

체크된 두 항목은 0.4.0(5) 디버그 빌드의 결과다. 출시 후보 0.4.1(6)에서 시험한 결과는 별도로 기록한다.

구매 경로는 **홈 → 보호자 메뉴 → 보호자 확인 → 구매 전 확인 → 원스토어에서 1,900원 결제하기**다. 5단계 클리어 후 **전체판 안내**로도 접근할 수 있다.

구매 후에는 홈의 **설정 → 전체판 · 구매 복원 → 구매 복원**에서 현재 계정의 권한을 다시 확인한다. 복원할 때는 결제창이 열리거나 새 거래가 생기지 않아야 한다.

| 확인 | 시나리오 | 통과 기준 |
| --- | --- | --- |
| [ ] | 미구매 상태 | 1~5단계와 배운 단어 복습이 가능하다. 6단계 선택, 이어하기, 복습을 통해 유료 콘텐츠에 진입할 수 없다. |
| [ ] | 보호자 확인 실패 또는 뒤로 가기 | 결제창이 열리지 않으며 무료 학습을 계속할 수 있다. |
| [ ] | 결제창 닫기, 가상 결제 실패, 결제 전 네트워크 단절 | 미구매 상태에서 전체판이 열리지 않는다. 무료 진도는 유지된다. |
| [x] | 가상 결제 성공과 구매 확인 | 2026-12-13 20:38:09 KST, TB330FU 0.4.0(5). Android Sandbox에서 `wordbubble_ch_full` 1,900원 1건 성공, 구매확인 Y. 패드에 저장된 영수증의 서명·패키지명·상품 ID·구매 상태를 검증했다. |
| [x] | 동일 기기 구매 복원 | 2026-12-13 KST, 사용자가 패드에서 복원 성공을 확인했다. 복원 후 원스토어 Sandbox를 다시 조회해 기존 거래 1건과 구매확인 Y를 확인했다. 패드의 저장 영수증도 서명·상품·패키지·구매 상태 검증을 통과했다. |
| [ ] | 전체판 화면과 진도 | 전체판에서 다시 구매를 유도하지 않는다. 5단계를 마쳤다면 6단계에 진입할 수 있다. |
| [ ] | 결제 직후 앱 중단 | 다시 실행하거나 **구매 복원**을 누르면 추가 결제 없이 결제 결과가 반영된다. |
| [ ] | 같은 구매 계정으로 다른 테스트 기기 사용 | **보호자 메뉴 → 구매 복원**에서 구매 권한을 확인한다. 학습 진도는 기기별로 저장되며 구매 복원에 포함되지 않는다. |
| [ ] | 미구매 계정으로 전환 | 온라인에서 보유 내역을 정상 조회한 뒤 이전 계정의 전체판 권한이 남지 않는다. 원래 계정으로 돌아가 복원할 수 있다. |
| [ ] | 구매 완료 후 환불 시험 | **결제테스트 → Sandbox**에서 해당 거래를 찾아 **결제취소**한다. 취소 상태를 확인하고 앱에서 온라인으로 재조회한다. 6~30단계가 다시 잠기며 기존 진도와 오답 기록은 남는다. |

앱 버전, 기기, 시각, 시나리오별 결과와 가린 거래 식별자를 기록한다. 영수증 원문, 구매 토큰, 개인 계정 정보는 공개 자료에서 제외한다. **이 앱은 Android Sandbox 테스트 기록이 최소 1회 있어야 검증을 요청할 수 있다.** [테스트 결과와 취소](https://onestore-dev.gitbook.io/dev/tools/billing/v21/test)

<a id="release-signing"></a>

## 5. 출시 키 관리와 복구

중국어판 패키지는 `com.wordbubble.ch`다. 앱 서명용 인증서의 SHA-256 지문은 `E9:17:66:2C:B2:99:0F:AC:73:15:A9:59:F2:FF:FA:67:AD:D1:60:9A:07:D8:5F:9A:7D:84:46:53:97:FE:DE:E6`이며 2059년 10월 21일까지 유효하다. 이후 업데이트에도 같은 키를 사용한다. 다른 언어판은 패키지마다 별도의 키와 원스토어 라이선스 공개키를 준비한다.

- 키 폴더는 `~/Library/Application Support/WordBubble/signing/com.wordbubble.ch/`다. `wordbubble-ch.p12`에 암호화된 개인키가 있고 별칭은 `wordbubble-ch`다. `release.der`는 공개 인증서, `onestore-public-key.txt`는 결제 검증용 공개키다.
- 비밀번호는 macOS 키체인 접근에서 서비스 `WordBubble Android Release`, 계정 `com.wordbubble.ch`로 찾는다. 키 파일이나 비밀번호를 Git에 추가하거나 채팅으로 공유하지 않는다.
- 같은 Mac의 별도 백업 폴더에 세 파일을 복사했다. 컴퓨터 분실에 대비해 이 폴더를 별도 보안 저장장치에 복사하고, 비밀번호는 키 파일과 분리해 복구 가능한 비밀번호 관리자에 보관한다.
- 복구할 때는 원본을 보존하고 백업 3개 파일을 위 키 폴더로 복사한 뒤 폴더 권한 700, 파일 권한 600을 적용한다. 새 Mac이면 키체인 접근에서 동일한 서비스와 계정으로 기존 비밀번호를 복구한다. 인증서 지문이 다르면 빌드를 중지하고 원본을 확인한다.

### APK 빌드

Godot 4.7.2와 Android 내보내기 템플릿, JDK 17, Android SDK Build Tools 36.1.0이 필요하다. `JAVA_HOME`과 `ANDROID_HOME`을 지정하고 Godot 편집기에도 경로를 설정한다. `godot`이 PATH에 없으면 `GODOT`에 실행 파일의 절대 경로를 지정한다. 게임 프로젝트 폴더에서 다음을 실행한다.

```sh
python3 tools/release_android.py
"${ANDROID_HOME}/build-tools/36.1.0/apksigner" verify --verbose --print-certs build/word-bubble-release.apk
```

스크립트는 임시 프로젝트에 게임과 결제 모듈을 복사해 서명 전 APK를 만든다. [apksigner](https://developer.android.com/tools/apksigner)에 키체인 비밀번호를 표준 입력으로 전달하고 서명·인증서 지문·정렬을 검증한 뒤 APK를 갱신한다. 다음 출시 때는 Android 프리셋의 버전 코드를 올린다.

국내 자체 서명 APK를 그대로 배포할 경우 **신규 바이너리 → APK → 앱 서명 사용 안함**을 선택한다. 이 옵션은 개발자가 서명한 APK를 등록하는 방식이다. [원스토어 바이너리 안내](https://onestore-dev.gitbook.io/dev/docs/apps/product/android/binary)

기존 패드의 결제 테스트용 앱과 출시 APK는 같은 패키지명에 서명이 다르므로 덮어 설치할 수 없다. 학습 기록을 보존하려면 테스트 앱을 삭제하지 않고 별도 기기에서 출시 버전을 확인한다.

## 6. 출시 직전 점검

아래는 제출 직전에 반복하는 확인 목록이다. 2026-12-13에 저장한 값과 아직 결정하지 않은 항목은 [등록 이력](onestore-history.md#resume)에 구분했다.

- [ ] 판매 설명에 “1~5단계는 무료입니다. 1,900원을 한 번 결제하면 6~30단계를 진도에 맞춰 이용할 수 있습니다. 광고와 자동 결제는 없습니다.”라고 안내한다. 512×512 아이콘, 1024×578 그래픽, 스크린샷 2~8장과 지원 연락처를 준비한다. [판매정보](https://onestore-dev.gitbook.io/dev/docs/apps/product/android/app-info)
- [ ] **공통정보 → 연령등급**에서 실제 콘텐츠와 인앱 구매에 맞춰 IARC 설문을 작성한다. 결제 화면에 상품명·금액·일회성 구매를 표시하고 구매 미지급 시 복원 경로를 안내한다. [연령등급](https://onestore-dev.gitbook.io/dev/docs/apps/product/common-info/age-rating) · [결제 심사 기준](https://onestore-dev.gitbook.io/dev/docs/review/one-store-review-guideline/undefined-1)
- [ ] 결제 SDK를 포함한 최종 앱의 수집·공유 정보와 목적을 확인해 신고한다. 개인정보를 수집하면 처리방침 URL과 고지·동의 절차를 마련한다. 아동 개인정보 수집 전에는 원스토어가 요구하는 법정대리인 사전 고지와 명시적 동의를 별도로 준비한다. 게임의 보호자 확인 문제는 실수로 결제창을 여는 일을 줄이는 기능이다. [수집정보](https://onestore-dev.gitbook.io/dev/docs/apps/product/common-info/main-info/data) · [개인정보 심사 기준](https://onestore-dev.gitbook.io/dev/docs/review/one-store-review-guideline/undefined-2)
- [ ] 정식 서명한 배포 파일과 원스토어 배포 인증서 지문, 패키지 이름, Android 개발자 인증 상태를 점검한다. 검증 메모에 보호자 메뉴와 구매 복원 경로를 적는다. 첫 출시에는 **직접 적용**을 선택하면 심사 통과 후 운영자가 공개 시점을 정할 수 있다. [바이너리 등록](https://onestore-dev.gitbook.io/dev/docs/apps/product/android/binary) · [검증 요청](https://onestore-dev.gitbook.io/dev/docs/apps/request-for-review)

<a id="review-note"></a>

### 0.4.1(6) 검증 시 참고사항

**검증요청 → 배포 옵션**에서 **직접 적용**을 선택한다. 아래 세 줄은 검증팀용 메모다.

```text
별도 게임 계정 없이 1~5단계를 무료로 이용할 수 있습니다. 구매와 복원 시 원스토어 앱에 로그인하고 인터넷에 연결해 주세요.
미구매 상태에서 홈 왼쪽 위 보호자 메뉴 → 보호자 확인 → 덧셈 정답 입력 → 확인 → 원스토어에서 1,900원 결제하기 순으로 진행합니다. 5단계 완료 전에도 구매할 수 있습니다. 한 번 구매하면 6~30단계가 학습 진도에 따라 열립니다.
같은 원스토어 계정으로 홈 오른쪽 위 설정 → 전체판 · 구매 복원 → 구매 복원을 선택하세요. 학습 기록은 기기에 저장됩니다.
```

## 7. 매출과 정산

대한민국 일반 인앱 결제의 기본 서비스 이용료율은 20%다. 할인 없는 1,900원 결제 1건에서 이용료 380원을 빼면 1,520원이다. 월 합산 거래액이 미화 5,000달러 이하이고 감면 조건을 충족하면 해당 월의 기본 요율이 절반으로 줄어 같은 계산에서 1,710원이 남는다. 쿠폰·포인트 할인분은 요율이 다를 수 있다. 이 예시는 이용료만 뺀 금액이다. [대한민국 서비스 이용료율과 감면 조건](https://onestore-dev.gitbook.io/dev/docs/payment/service_fee/korea)

대한민국 개발자는 매월 말 전월 판매분의 정산·송금 내역과 취소분을 대조한다. 국내 부가세 신고와 납부는 개발자가 담당하므로 정산 자료를 보관한다. [송금 일정과 정산 통화](https://onestore-dev.gitbook.io/dev/docs/payment/payment_type/onestore) · [세금 안내](https://onestore-dev.gitbook.io/dev/docs/payment/tax_information)
