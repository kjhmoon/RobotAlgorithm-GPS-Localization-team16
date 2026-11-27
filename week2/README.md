# 2주차: 칼만 필터로 캠퍼스 내 위치 찾기

**16번 개인 | 2021245017 공지혁**

## 준비물과 연결

- Arduino Mega 2560, M5Stack Unit GPS v1.1, USB 케이블
- GPS 케이블: 흰색 → RX1(19), 검정 → GND, 빨강 → 5V
  (노랑은 GPS 입력선입니다. 이 스케치는 GPS로 아무것도 보내지 않으므로 연결하지 않았습니다.)

## 실행 방법

저장소를 새 폴더에 clone한 뒤 아래 순서로 실행합니다.

```powershell
git clone https://github.com/kjhmoon/RobotAlgorithm-GPS-Localization-team16.git
cd RobotAlgorithm-GPS-Localization-team16
```

1. **아두이노**: Arduino IDE 2.x에서 `week2/src/GPS_LLA/GPS_LLA.ino`를 엽니다.
   보드를 `Arduino Mega or Mega 2560`으로 고르고 업로드합니다.
   시리얼 모니터(115200)에서 `[위도, 경도, 고도]`를 확인합니다. 실내에서는 `[NaN, NaN, NaN]`이 나옵니다.
2. **포트 설정**: `week2/src/main.m`의 `port`를 Arduino IDE의 도구 > 포트에 표시된 번호로 바꿉니다(이 노트북은 `COM5`).
   그다음 Arduino IDE의 시리얼 모니터를 닫습니다.
3. **MATLAB**: 저장소 최상위 폴더에서 실행합니다.

```powershell
matlab -r "run(fullfile('week2', 'src', 'main.m'))"
```

지도 창에 원래 GPS(회색 선), 잡음을 더한 센서 값(파란 점), 칼만 필터 추정(빨간 선과 95% 범위 원)이 1초마다 그려집니다.
창을 닫으면 종료됩니다. 지도 파일과 로그 파일 경로는 `main.m`이 있는 폴더를 기준으로 정합니다.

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
| `logFile` | `''` | `'star_log.csv'`로 바꾸면 `main.m` 폴더에 기록 저장 |

## 폴더

- `src/`: 2주차 코드 (`GPS_LLA/GPS_LLA.ino`, `main.m`, 제공된 지도·시리얼 함수, `campus.geojson`)
- `reports/`: 보고서 PDF와 그림 (실외 측정 후 작성)
