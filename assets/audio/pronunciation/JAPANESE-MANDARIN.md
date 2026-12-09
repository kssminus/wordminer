# 일본어·중국어 어휘와 발음

두 과정은 한국어 사용자를 위한 생활 회화 과정이다. 인사와 숫자는 학습 순서대로 배치하고, 이후 광산은 주문, 이동, 집, 학교와 일처럼 쓰임이 비슷한 표현을 묶는다. 각 광산은 15개, 각 레벨은 3개다. 일본어는 가나 읽기, 중국어는 간체자와 음절별 병음을 표시한다. 중국어 퀴즈의 성조는 **표제어의 기본 성조**이며, 문장 속 성조 변화를 그대로 정답으로 삼지 않는다.

- 일본어 일상 회화 주제는 [일본국제교류기금 이로도리 입문](https://www.irodori.jpf.go.jp/en/starter/pdf.html)을 참조했다. [국립국어연구소 CEJC 2022-01 단어표](https://www2.ninjal.ac.jp/conversation/cejc-monitor/cejc-wc.html)의 표제어·읽기 또는 충돌 없는 읽기와 대조했다. [JLPT](https://www.jlpt.jp/e/faq/)는 난이도 참고용이며 이 과정은 JLPT 공식 단어 목록이 아니다.
- 중국어는 [SUBTLEX-CH](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0010729)의 자막 기반 표제어 순위와 [HSK 3.0 공개 범위](https://www.chinesetest.cn/hsk?lang=cn)를 참고했다. HSK 등급별 전체 목록을 옮겨 놓은 과정은 아니다.
- 실사용 빈도는 각 주제 안에서 순서를 조정하는 기준으로만 사용했다. 예문과 한국어 번역은 별도로 작성했다. 원문 말뭉치, 문제집 또는 어휘표 파일은 패키지에 포함하지 않는다.

## Chirp 3 HD

일본어는 `ja-JP-Chirp3-HD-Aoede`, 중국어는 `cmn-CN-Chirp3-HD-Orus`를 사용한다. 사용자가 동일한 단어와 예문을 세 음성으로 비교한 뒤 각각 선택했다. 일반적으로 표제어의 글자를 합성하지만, 단독으로 읽는 방법이 달라질 수 있는 일본어 표제어는 `speech`로 읽기를 지정할 수 있다. 표준 표기는 게임 카드에 그대로 남는다. 예문은 기본적으로 표기된 문장 그대로 읽는다. [Google Cloud Chirp 3 HD](https://docs.cloud.google.com/text-to-speech/docs/chirp3-hd)

```sh
python3 tools/check_east_asian_content.py
python3 tools/generate_east_asian_audio.py --ja-voice Aoede --zh-voice Orus --dry-run
python3 tools/generate_east_asian_audio.py --ja-voice Aoede --zh-voice Orus
python3 tools/check_east_asian_content.py --audio
```

생성 시 해당 월의 Cloud Billing 문자 수 확인 기록과 로컬 요청 장부를 합산해 보수적으로 계산한다. 기록이 없으면 확인된 월 사용량을 `--billing-used`로 전달해야 한다. 두 언어를 단일 작업에서 분당 최대 185회로 처리한다. `--stage-data`와 `--stage-output`을 함께 지정하면 아직 공개하지 않을 배치를 별도 저장한다. 이후 `--cache-from`으로 동일한 목소리와 본문의 MP3를 재사용할 수 있다. 공개 매니페스트는 모든 대상이 생성된 뒤에만 교체된다.

웹과 Android는 동일한 MP3를 재생한다. 제목과 예문이 같은 정확한 합성 입력은 음성별로 하나의 파일을 공유한다. APK 빌드에서는 ID가 가리키는 해시가 학습 자료와 맞는지 검사하고, 음원은 오프라인에서 들을 수 있다.
