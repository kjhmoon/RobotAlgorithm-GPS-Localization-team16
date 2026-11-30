# 2주차: 칼만 필터로 캠퍼스 내 위치 찾기

**16번 개인 | 2021245017 공지혁**

## 준비물과 연결

- Arduino Mega 2560, M5Stack Unit GPS v1.1, USB 케이블
- GPS 케이블: 흰색 → RX1(19), 노랑 → TX1(18), 검정 → GND, 빨강 → 5V (과제 안내문 1.1 메뉴얼과 같음)

## 실행 방법

저장소를 새 폴더에 clone한 뒤 아래 순서로 실행합니다.

```powershell
git clone https://github.com/kjhmoon/RobotAlgorithm-GPS-Localization-team16.git
cd RobotAlgorithm-GPS-Localization-team16
```

1. **아두이노**: Arduino IDE 2.x에서 `week2/src/GPS_LLA/GPS_LLA.ino`를 엽니다.
   보드를 `Arduino Mega or Mega 2560`으로 고르고 업로드합니다.
   시리얼 모니터(115200)에서 `[위도, 경도, 고도]`를 확인합니다. 실내에서는 `[NaN, NaN, NaN]`이 나옵니다.
2. **포트 설정**: `week2/src/main.m`의 `port`를 Arduino IDE의 도구 > 포트에 표시된 번호로 바꿉니다(이 노트북은 `COM3`).
   그다음 Arduino IDE의 시리얼 모니터를 닫습니다.
3. **MATLAB**: 저장소 최상위 폴더에서 실행합니다.

```powershell
matlab -r "run(fullfile('week2', 'src', 'main.m'))"
```

`matlab`이 PATH에 없으면 MATLAB 앱을 열고, 명령 창에서 저장소 최상위 폴더로 이동한 뒤 `run(fullfile('week2', 'src', 'main.m'))`를 입력합니다.

지도 창에 원래 GPS(회색 선), 잡음을 더한 센서 값(파란 점), 칼만 필터 추정(빨간 선과 95% 범위 원)이 1초마다 그려집니다.
창을 닫으면 종료됩니다. 지도 파일과 로그 파일 경로는 `main.m`이 있는 폴더를 기준으로 정합니다.

## 캠퍼스 실외 측정 (과제 2.2, 2.3)

지도(`campus.geojson`)는 원주 캠퍼스 범위입니다. 실내나 캠퍼스 밖에서는 지도 위에 궤적이 그려지지 않으므로, 하늘이 트인 캠퍼스 운동장에서 측정합니다.

1. `week2/src/star_log.csv`가 남아 있으면 지우거나 이름을 바꿉니다(기록은 기존 파일 뒤에 이어 붙습니다).
2. 위 실행 방법대로 `main.m`을 실행하고, 제목에 위도·경도가 표시될 때까지 기다립니다(처음에는 1~3분 걸릴 수 있음).
3. **영상 (2.2)**: 지도 창 녹화를 시작합니다(Windows: `Win+Alt+R`). 회색 선·파란 점·빨간 선과 원이 모두 보이게 약 30초 녹화합니다.
4. **별 궤적 (2.3)**: 녹화와 이어서 별을 그립니다. 변 하나는 약 40 m(30~50 m), 꼭짓점마다 5초 멈춘 뒤 144° 돌아 다음 변을 걷고, 5번 반복해 출발점으로 돌아옵니다.
5. 별을 다 그리면 지도 창을 캡처한 뒤 창을 닫습니다. 기록은 `week2/src/star_log.csv`에 저장됩니다.

## 칼만 필터 구현 (`main.m`의 빈칸 #1~#5)

강의자료 「칼만필터 실제 적용해보기」 [그림 4-1]의 네 단계를 그대로 옮겼습니다.

| 단계 | 식 | 코드 |
| --- | --- | --- |
| I. 예측 | x̂ₖ⁻ = A x̂ₖ₋₁,  Pₖ⁻ = A Pₖ₋₁ Aᵀ + Q | `x_hat_minus = A * x_hat;`  `P_minus = A * P * A' + Q;` |
| II. 칼만 이득 | Kₖ = Pₖ⁻ Hᵀ (H Pₖ⁻ Hᵀ + R)⁻¹ | `K = P_minus * H' * inv(H * P_minus * H' + R);` |
| III. 추정값 | x̂ₖ = x̂ₖ⁻ + Kₖ (zₖ − H x̂ₖ⁻) | `x_hat = x_hat_minus + K * (z - H * x_hat_minus);` |
| IV. 오차 공분산 | Pₖ = Pₖ⁻ − Kₖ H Pₖ⁻ | `P = P_minus - K * H * P_minus;` |

위치를 받지 못한 시각에는 II~IV를 건너뛰고 예측값을 그대로 씁니다.

## 하이퍼파라미터 (`main.m`)

| 이름 | 값 | 뜻 |
| --- | --- | --- |
| `sampleTime` | 1 s | GPS를 읽는 주기 |
| 상태 x | [x, y, vx, vy] | 지도 중심 기준 동(x)·북(y) 위치(m)와 속도(m/s), 등속 모델 |
| `sensor_Std` | 3.0 m | 센서 잡음 표준편차 → R = 3.0² I |
| `system_Std` | 0.5 m/s² | 가속도 잡음 표준편차 → Q = G Gᵀ · 0.5² |
| `noiseStd` | 2.5 m | 원래 GPS 위치에 더하는 인공 잡음 (센서 값 z 생성) |
| P₀ | diag(3², 3², 1, 1) | 초기 오차 공분산, x̂₀ = [z; 0; 0] |
| `viewSize` | 200 m | 지도 창에 보이는 범위 |
| `logFile` | `'star_log.csv'` | 별 궤적 기록을 `main.m` 폴더에 저장 (`''`이면 저장 안 함) |

## 측정 결과 (2026-11-30, 원주 캠퍼스 실외)

| 항목 | 결과 |
| --- | --- |
| 기록 | `src/star_log.csv`, 330행 (21:55:45~22:01:16), 전 구간 위치 확보 |
| RMSE (원래 GPS 기준) | 센서 3.51 m → Kalman 2.16 m (38% 감소) |
| 최대 오차 | 센서 11.32 m → Kalman 5.44 m |
| 별 크기 | 직선 5개 평균 49.7 m (43.5~55.4 m), 동서 55 m × 남북 43 m |

- [보고서 PDF](reports/team16_week2.pdf) ([원고 Markdown](reports/team16_week2.md))
- [실행 영상 30초](reports/team16_week2_video_30s.mp4): 원본 5분 20초를 10.7배속 (과제 2.2)
- [별 궤적 지도 창](reports/figures/star_map_window.png), [직접 캡처](reports/figures/star_capture.png), [로그로 다시 그린 궤적](reports/figures/star_trajectory.png) (과제 2.3)

### 보고서 그림·PDF 다시 만들기 (선택)

Python 3.10 이상에서 저장소 최상위 폴더 기준으로 실행합니다. `star_log.csv`에서 그림 2개와 수치(`reports/star_stats.txt`), PDF를 만듭니다.

```powershell
python -m pip install -r requirements-report.txt
python tools/build_week2_report.py
```

## 폴더

- `src/`: 2주차 코드 (`GPS_LLA/GPS_LLA.ino`, `main.m`, 제공된 지도·시리얼 함수, `campus.geojson`), 측정 기록 `star_log.csv`
- `reports/`: 보고서 PDF·원고, 실행 영상, 그림
