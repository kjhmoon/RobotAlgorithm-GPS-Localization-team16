# GPS와 칼만필터·파티클필터로 캠퍼스에서 내 위치 찾기

2026년도 가을학기 로봇 알고리즘(SWE4007) 프로젝트

**16번 개인 | 2021245017 공지혁 | GitHub: kjhmoon**

## 실행 방법

Python 3.10 이상이 필요하며, 추가 패키지 설치 없이 실행할 수 있습니다.

```powershell
git clone https://github.com/kjhmoon/RobotAlgorithm-GPS-Localization-team16.git
cd RobotAlgorithm-GPS-Localization-team16
python src/check_environment.py
```

환경 확인 코드는 Python 버전과 1주차 필수 파일·폴더의 존재를 검사합니다.

## 1주차 제출물

- [실행법 및 하이퍼파라미터](week1/README.md)
- [보고서 PDF](week1/reports/team16_week1.pdf)
- [자기소개](2021245017_공지혁.md)
- [참여자 정보](team.md)

## 2주차 제출물

- [실행법·칼만 필터 구현·하이퍼파라미터](week2/README.md)
- [보고서 PDF](week2/reports/team16_week2.pdf)
- [실행 영상 (30초, 10.7배속)](week2/reports/team16_week2_video_30s.mp4)
- [별 궤적 기록](week2/src/star_log.csv)

## 폴더 구조

- `src/`: 프로젝트 작업 코드 (2주차: Arduino 스케치, MATLAB 칼만 필터)
- `week1/src/`: 1주차 제출 코드
- `week1/reports/`: 1주차 보고서 및 그림
- `week2/reports/`: 2주차 보고서, 실행 영상, 그림
- `tools/`: 보고서 생성 스크립트
- `week2/` ~ `week4/`: 주차별 제출 폴더
