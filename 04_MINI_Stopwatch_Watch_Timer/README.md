# 스톱워치 · 시계 · 타이머 (MINI 프로젝트, Basys-3)

## 📅 프로젝트 정보
* **진행 기간**: 2026.10.13 ~ 2026.10.18 (1주, 4인 팀)
* **설계 대상**: 스위치로 스톱워치 · 시계 · 타이머를 골라 4자리 FND에 표시하는 시계. 이후 [FPGA 통합 시스템](../01_FPGA_Integrated_System/README.md)의 `WTS` 블록이 됨
* **담당**: FND 컨트롤러 점멸 설계 (`SW2_FND_CONTROLLER`), AI 툴을 활용한 기능 · 결함 주입 검증 케이스 작성
* **기술 스택**: `Verilog` `SystemVerilog` `Vivado 2022.2` `XSim` `Basys-3 (Artix-7)`
* **발표 자료**: [Team4_MINI_Presentation.pdf](Team4_MINI_Presentation.pdf)

---

## 📝 개요
세 가지 시간 기능이 보드 하나, 버튼 한 세트, 4자리 FND 하나를 같이 씁니다.
`sw0`로 시계와 스톱워치를 고르고, `sw4`를 올리면 그보다 우선해서 타이머로 바뀝니다.
시계 설정 모드에서는 커서 자리가 0.5초마다 깜빡이는데, 이 부분을 FND 컨트롤러에 넣은 것이 제 담당입니다.
가장 큰 문제는 스톱워치와 타이머의 첫 1/100초가 최대 10 ms 일찍 바뀌는 것이었고, 기능마다 100 Hz tick을 따로 둬서 해결했습니다.

---

## 🏗️ 시스템 구조

### Top 블록 다이어그램
![Top 블록 다이어그램](img/top_block.png)

### FND 컨트롤러 (담당 파트)
![FND 컨트롤러](img/fnd_block.png)

---

## 🕹️ 입력 매핑

### 스위치
| 스위치 | 0 | 1 |
|---|---|---|
| `sw0` | 시계 | 스톱워치 |
| `sw1` | 초.1/100초 | 시.분 |
| `sw2` | 보통 | 시계 시간 설정 (커서 자리 점멸) |
| `sw3` | 12시간 | 24시간 |
| `sw4` | | 타이머 (`sw0`보다 우선) |

### 버튼
| 버튼 | 스톱워치 | 시계 (설정 중) | 타이머 |
|---|---|---|---|
| R | 시작 / 정지 | 커서 오른쪽 | +1분 |
| L | 지우기, 랩 해제 | 커서 왼쪽 | 시작 / 취소 |
| U | 업 / 다운 | 커서 자리 + | +10초 |
| D | 랩 | 커서 자리 - | +10분 |

---

## 🔑 주요 구현 내용

### 1. 버튼 게이팅
* **버튼 한 세트를 세 기능이 공유**: 디바운스된 버튼을 `sel_sw`, `sel_wt`, `sel_tm`과 AND해서 지금 켜진 기능만 버튼을 받음
* **타이머 우선**: `sel_tm = sw4`, `sel_sw = ~sw4 & sw0`, `sel_wt = ~sw4 & ~sw0`

### 2. Control Unit + Datapath
* 기능마다 FSM Control Unit (SystemVerilog `enum`)과 카운트하는 Datapath로 나눔
* 시계에는 `Hour_12_24` 블록을 따로 둬서, 카운터는 항상 24시간으로 세고 표시만 바꿈

### 3. FND 컨트롤러 점멸 (담당)
* **스캔**: 4 kHz 카운터가 8칸 (숫자 4자리 + 점 등)을 돌아서 자리마다 2 ms에 한 번 갱신
* **점멸**: 설정 모드에서 시계의 1/100초가 50 이상인 동안 커서 자리를 비워, 별도 타이머 없이 0.5초 켜짐 / 0.5초 꺼짐을 만듦
* **화면 선택**: 자리별 MUX 뒤에 2:1 MUX로 초.1/100초와 시.분 중 하나를 고름

---

## ✅ 검증

| 폴더 | TB 수 | 확인하는 것 |
|---|:-:|---|
| `top` | 2 | 디바운서 (누름 길이, 바운스), FND 자리별 스캔 |
| `01_stopwatch` | 3 | 시작 / 정지 / 지우기, 올림 · 빌림 경계, 랩 |
| `02_timer` | 3 | 59:59 상한, 실제 10초 카운트다운과 알람, 취소 |
| `03_watch` | 9 | 설정 UI, 커서 FSM, 버튼 우선순위, 1초 정확도, 분 · 자정 올림, 12/24시간, 점멸 |
| `defect_1 ~ 4` | 4 | 결함 주입: FND com 지연 (고스팅), 스위치 채터링, 누름 시점, 리셋 글리치 |

* 시간을 줄이지 않고 실제 100 MHz 클럭으로 시뮬레이션했습니다. 경계값은 바로 앞 값을 미리 넣어 두고 실제 tick으로 넘어가게 했습니다.
* 폴더마다 `fnd_monitor.sv`가 있습니다. `fnd_com` / `fnd_font` 핀을 `12.34` 같은 문자열로 되돌려 참조 모델과 비교하고, 자리별 고스팅 시간을 잽니다.
* **AI 활용 검증**: 스펙과 경계 조건을 정리한 뒤 AI 툴을 활용해 기능·결함 주입(`defect_1 ~ 4`) 테스트 케이스를 빠르게 확장하고, 모든 시뮬레이션 결과와 파형은 직접 검토해 RTL 수정까지 연결했습니다.

---

## 🚀 트러블슈팅

### 첫 1/100초가 최대 10 ms 일찍 바뀜
* **문제**: 10초 타이머가 9,998 ms에 끝남 (`tb_tm_2`)
* **원인**: 100 Hz tick 하나를 시계 · 스톱워치 · 타이머가 같이 씀. 10 ms 주기 중 언제 시작을 누르느냐에 따라 첫 tick이 0 ~ 10 ms 사이 아무 때나 옴
* **해결**: 스톱워치와 타이머에 run · clear 입력이 있는 `tick_gen_100hz_run`을 따로 추가하고, 시계는 기존 tick을 그대로 씀. 4 kHz (디바운스, FND 스캔)는 시작 시점이 상관없어서 계속 공유
* **추가 수정 2건**: 타이머 tick을 알람 때도 지우도록 수정 (알람 뒤 첫 tick이 20 ns 일찍 오던 문제), 스톱워치 Datapath의 중복 AND 삭제 (STOP이 tick과 같은 클럭에 오면 마지막 10 ms를 잃던 문제)
* **결과**: 리셋 뒤, 알람 뒤, 취소 뒤 모두 첫 tick이 정확히 10,000,000 ns

| 버전 | tick 구조 | LUT | FF | WNS | 시작 → 첫 tick |
|---|---|---:|---:|---:|---|
| 수정 전 | 4 kHz 1개 + 100 Hz 1개 공유 | 327 | 186 | +3.22 ns | 최대 10 ms 일찍 |
| **수정 후** | 4 kHz 공유 + 100 Hz 기능별 | **356** | **228** | **+3.63 ns** | **항상 10 ms** |

FF 42개 (tick 생성기 2개)를 더 쓰고 정확한 시간을 얻는 쪽으로 팀에서 결정했습니다.

---

## 📚 배운 점
**공유에는 숨은 비용이 있습니다.** tick을 공유해서 FF 몇 개를 아꼈지만, "0부터 시작한다"는 동작이 깨졌습니다. 공유해도 되는 클럭 (4 kHz 스캔)과 안 되는 클럭 (100 Hz 카운트 시작)을 나눠야 했습니다.

**작은 오차는 실제 시간 TB에서 드러납니다.** 20 ns, 10 ms 차이는 보드에서는 보이지 않았지만 100 MHz 시뮬레이션에서는 숫자로 분명히 나왔습니다.

---

## 🖥️ 개발 환경

| 항목 | 내용 |
|---|---|
| HDL | Verilog, SystemVerilog (FSM enum) |
| Tool | Vivado 2022.2, XSim |
| Board | Digilent Basys-3 (Artix-7 XC7A35T) |

---

## 📁 파일 구조 및 주요 코드 바로가기

* **핵심 RTL**: [`SW2_FND_CONTROLLER.v`](Stopwatch_Watch_Timer.srcs/sources_1/new/SW2_FND_CONTROLLER.v) · [`tick_gen_100hz_run.v`](Stopwatch_Watch_Timer.srcs/sources_1/new/tick_gen_100hz_run.v) · [`stopwatch_watch.v`](Stopwatch_Watch_Timer.srcs/sources_1/new/stopwatch_watch.v)
* **검증 TB**: [`sim_1/new/`](Stopwatch_Watch_Timer.srcs/sim_1/new) (기능 TB 17종 + 결함 주입 TB 4종)

```
04_MINI_Stopwatch_Watch_Timer/
├── Stopwatch_Watch_Timer.srcs/
│   ├── sources_1/new/
│   │   ├── stopwatch_watch.v           # Top
│   │   ├── *_control_unit.sv           # 스톱워치 / 시계 / 타이머 FSM
│   │   ├── *_datapath.v                # 카운터
│   │   ├── tick_gen_100hz(_run).v      # 100 Hz tick
│   │   ├── SW2_FND_CONTROLLER.v        # FND 스캔 + 점멸
│   │   └── ...                         # 디바운서, 디코더, MUX, 자리 분리
│   ├── constrs_1/new/
│   │   └── stopwatch_watch.xdc
│   └── sim_1/new/
│       ├── top/                        # 디바운서, FND 스캔
│       ├── 01_stopwatch/
│       ├── 02_timer/
│       ├── 03_watch/
│       └── defect_1 ~ defect_4/        # 결함 주입
├── wcfg/                               # 파형 설정
├── img/
├── Team4_MINI_Presentation.pdf         # 발표 자료
├── block_diagram.pdf
├── control_unit_fsm.pdf
└── README.md
```
