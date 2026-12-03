# WordMiner 효과음 출처

이 표의 원본 효과음은 Freesound의 CC0 음원입니다. 프로젝트 자체 합성 효과음은 아래에 별도로 적었습니다.

| 프로젝트 파일명 | 제작자 | 원본 URL | 라이선스 | 원본 형식 | 저장 방식 |
| --- | --- | --- | --- | --- | --- |
| `mining_hit.wav` | NoisyRedFox | [Pickaxe1](https://freesound.org/people/NoisyRedFox/sounds/760565/) | CC0 | OGG | 16비트 PCM WAV로 변환 |
| `mining_break.wav` | Kastenfrosch | [Stone Crumble](https://freesound.org/people/Kastenfrosch/sounds/521955/) | CC0 | OGG | 16비트 PCM WAV로 변환 |
| `ore_pickup.wav` | Samuel54tw | [Pickup_Coin](https://freesound.org/people/Samuel54tw/sounds/705735/) | CC0 | WAV | 원본 복사 |
| `footsteps_stone_source.wav` | Nox_Sound | [Footsteps Mountain Boots Rock Walk Sequence Mono](https://freesound.org/people/Nox_Sound/sounds/558472/) | CC0 | WAV | 원본 복사 |
| `footsteps_gravel_source.wav` | Nox_Sound | [Footsteps Mountain Boots Gravel Mono](https://freesound.org/people/Nox_Sound/sounds/556002/) | CC0 | WAV | 원본 복사 |

## 돌바닥 발소리

`footsteps_stone_source.wav`에서 한 걸음씩 150ms를 잘라 16비트 PCM WAV로 저장했습니다. 각 클립의 첫 타격음이 바로 들리도록 구간을 골랐고, 최대 음량을 약 -12dBFS로 맞춘 뒤 양 끝을 페이드 처리했습니다.

| 프로젝트 파일명 | 원본 시작 위치 | 제작자 | 원본 URL | 라이선스 |
| --- | --- | --- | --- | --- |
| `footstep_stone_01.wav` | 1.868초 | Nox_Sound | [Rock Walk Sequence](https://freesound.org/people/Nox_Sound/sounds/558472/) | CC0 |
| `footstep_stone_02.wav` | 6.502초 | Nox_Sound | [Rock Walk Sequence](https://freesound.org/people/Nox_Sound/sounds/558472/) | CC0 |
| `footstep_stone_03.wav` | 11.257초 | Nox_Sound | [Rock Walk Sequence](https://freesound.org/people/Nox_Sound/sounds/558472/) | CC0 |

## 자갈길 발소리

`footsteps_gravel_source.wav`에서 0.493초, 3.713초, 7.042초에 시작하는 125ms 구간을 잘라 `footstep_gravel_01.wav`, `footstep_gravel_02.wav`, `footstep_gravel_03.wav`로 사용합니다.

## 프로젝트에서 합성한 효과음

웹과 Android는 버튼 `ui_click.wav`, 정답 `answer_correct.wav`, 오답 `answer_wrong.wav`를 공유합니다. 이 파일은 프로젝트에서 합성한 PCM WAV이며 Freesound 원본을 사용하지 않았습니다.

단어·예문의 합성 음성은 효과음과 별개입니다. [발음 음원 안내](pronunciation/VIETNAMESE.md)
