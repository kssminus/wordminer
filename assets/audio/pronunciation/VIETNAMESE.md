# WordMiner 발음 및 예문 음원

웹과 Android는 같은 Google Cloud Text-to-Speech MP3를 사용한다. Android에는 파일이 포함되어 오프라인에서도 재생된다. [Google Cloud 지원 음성](https://docs.cloud.google.com/text-to-speech/docs/list-voices-and-types)

베트남어 단어·예문·성조 샘플은 재생할 때만 원본의 0.75배속으로 느리게 하고 음높이는 유지한다. MP3를 다시 합성하거나 다른 언어의 재생 속도를 바꾸지 않는다.

| 과정 | 음성 | 학습 항목 | 예문 | 서로 다른 예문 MP3 |
| --- | --- | ---: | ---: | ---: |
| 영어 | `en-US-Chirp3-HD-Kore` | 3,000 | 3,000 | 2,999 |
| 베트남어 | `vi-VN-Chirp3-HD-Aoede` | 810 | 810 | 810 |

베트남어는 별도로 성조 비교 음절 6개를 제공한다. 단어·성조·예문은 저장소에 포함되어 있으므로 게임 실행과 Android 빌드에는 Google 인증이 필요 없다.

## 생성과 기록

```sh
python3 tools/generate_pronunciation.py --vietnamese --dry-run
python3 tools/generate_pronunciation.py --vietnamese
```

Google Cloud Application Default Credentials와 Text-to-Speech API가 필요하다. 생성 도구는 해당 월의 Cloud Billing 확인 기록, 로컬 요청 장부, 배치 크기로 무료 한도를 계산한다. 첫 사용 시에는 Cloud Billing에서 확인한 문자 수를 `--billing-used`로 전달한다. `--through-level 5`로 제한하면 첫 광산의 표제어와 여섯 성조 음원을 생성한다. 전체 생성의 범위는 270레벨이다.

생성된 파일은 학습 데이터의 ID로 찾아오며, 표제어 텍스트를 수정한 경우 해당 MP3도 다시 생성한다. 짧은 표제어에는 합성 입력에만 첫 글자 대문자와 마침표를 사용한다. `speech` 필드가 있으면 그 값을 사용하며, `khá`의 경우 소리가 확인된 소문자 단독 표기를 지정했다.

영어 표제어는 `--curriculum` 모드로 계획하거나 생성한다. `--dry-run`은 두 언어의 대상과 누락을 확인하며 음성 요청을 보내지 않는다.

## 영어·베트남어 예문 음원

예문별로 개별 합성하고 분당 185회로 제한한다. 같은 목소리와 정규화된 문장의 파일은 재사용하며, `--examples`를 다시 실행하면 아직 없는 파일만 합성한다. 예문 3,810문장에 고유 MP3 3,809개가 연결된다.

```sh
python3 tools/generate_pronunciation.py --examples --dry-run
python3 tools/generate_pronunciation.py --examples --billing-used "$chirp_monthly_used_characters"
```

`chirp_monthly_used_characters`에는 해당 월 결제 계정에서 이미 사용한 Chirp 3 HD 문자 수를 넣는다. 별도 인증 파일을 쓰면 실행 환경의 `GOOGLE_APPLICATION_CREDENTIALS`를 해당 파일로 지정한다. 웹은 `examples-manifest.js`에서 예문 MP3를 찾아 재생하고, 안드로이드는 빌드할 때 같은 예문과 파일을 APK에 넣는다.

## 음원 검수

- 성조 예시는 같은 음절의 `ma`, `mà`, `má`, `mả`, `mã`, `mạ`이다.
- 베트남어 표제어·성조 음원 816개의 음성 신호를 FFmpeg로 검사했다.
- 영어·베트남어 예문 생성 시 유효한 MP3와 음성 신호를 검사했다. 예문별 파일 연결과 APK 자산을 대조하고, 웹 브라우저와 Android 에뮬레이터에서 두 언어의 샘플 재생을 확인했다.
- Aoede의 `mả`는 약 191 Hz까지 내려갔다가 다시 올랐으며, `mã`는 유성 구간이 잠시 끊긴 뒤 약 358 Hz까지 올라갔다. 두 예시의 음높이 흐름을 Praat으로 비교했다.
- 앱에는 음원을 **베트남어 · Google Chirp 3: HD Aoede**로 표시한다. 음성의 하노이 지역 판정과 예문별 원어민 청취 검수는 남아 있다.
