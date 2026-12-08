# UART 명령 기반 멀티센서 · 타이머 통합 시스템 (Basys-3)

## 📅 프로젝트 정보
* **진행 기간**: 2026.10.20 ~ 2026.11.02 (2주, 4인 팀)
* **설계 대상**: 스톱워치 / 시계 / 타이머 + HC-SR04 초음파 거리 + DHT11 온습도, PC에서 UART 명령으로 제어
* **담당**: UART ASCII 디코더, UART 컨트롤러, Top 통합 (`merge_final_top`), 그룹 테스트벤치
* **기술 스택**: `Verilog` `SystemVerilog` `Vivado 2022.2` `XSim` `ILA` `Basys-3 (Artix-7)`
* **발표 자료**: [Team4_Final.pdf](Team4_Final.pdf)

---

## 📝 개요
Basys-3 보드 하나에 시계 · 스톱워치 · 타이머, 초음파 거리 측정, 온습도 측정 기능을 함께 올린 프로젝트입니다.
보드의 스위치와 버튼으로도 조작할 수 있고, PC 터미널에 명령을 입력해서도 조작할 수 있습니다.
센서 값과 현재 시간은 `/get`으로 한 번 받거나 `/auto`로 1초마다 계속 받을 수 있습니다.
저는 UART 수신 쪽 (디코더, 컨트롤러)과 팀원 모듈을 하나로 묶는 Top 통합, 최종 확인에 쓴 그룹 테스트벤치를 맡았습니다.

---

## 👥 팀 구성

| 이름 | 담당 |
|---|---|
| **정안성 (본인)** | UART_ASCII_DECODER, UART_CONTROLLER, Top 통합, 그룹 TB (A ~ L) |
| 견다혜 | SR04 설계 · 검증, 오류 코드 (Err1 ~ 3), 스펙 문서 |
| 이종혁 | DHT11 설계 · 검증, 블록 다이어그램, Top TB 시나리오 |
| 정보윤 | UART_SENDER 설계 · 검증, 보드 테스트, 트러블슈팅 |

---

## 🏗️ 시스템 구조

### Top 블록 다이어그램
![Top 블록 다이어그램](img/top_block.png)

### UART 블록 (담당 파트)
![UART 블록 다이어그램](img/uart_block.png)

---

## 🎯 모드

| 모드 | 스위치 | UART |
|---|---|---|
| 시계 (초 / 시.분) | `sw0 = 0`, `sw1` | `/mod w_ms`, `/mod w_hm` |
| 스톱워치 (초 / 시.분) | `sw0 = 1`, `sw1` | `/mod s_ms`, `/mod s_hm` |
| 타이머 | `sw4 = 1` | `/mod t_ms`, `/mod t_hm` |
| 거리 | `sw5 = 1` | `/mod dist` |
| 온습도 | `sw6 = 1` | `/mod temp` |

리셋 직후에는 스위치가 화면을 정하고, 정상 `/mod`가 한 번 들어오면 다음 리셋까지 UART가 화면을 정합니다.

---

## 🕹️ 입력 매핑

### 스위치
| 스위치 | 기능 |
|---|---|
| `sw0` | 시계 / 스톱워치 |
| `sw1` | 초.1/100초 / 시.분 |
| `sw2` | 시계 시간 설정 |
| `sw3` | 12시간 / 24시간 |
| `sw4` ~ `sw6` | 타이머 / 거리 / 온습도 |

### PC 명령
| 명령 | 예시 | 동작 |
|---|---|---|
| `/mod` | `/mod dist` | 화면 전환 (옵션 8종) |
| `/btn` | `/btn R` | 보드 버튼을 누른 것과 같음 |
| `/get` | `/get ⏎` | 현재 값 1회 전송 |
| `/auto` | `/auto _sw`, `/auto all` | 1초마다 전송 (`all`은 5종을 차례로) |
| `/set` | `/set w_hm`, `/set 24h` | 시계 설정 모드, 24시간 표시 |
| `/off` | `/off w_hm` | 설정 모드 해제 |

* 명령마다 옵션 길이가 정해져 있어서, 옵션 마지막 글자가 들어오면 Enter 없이 바로 실행됩니다. 옵션이 더 짧으면 CR 또는 LF로 끝냅니다.
* 형식이 틀리면 (모르는 명령, 공백 없음, 빈 옵션) `ERROR` 한 줄을 보내고 다음 `/`를 기다립니다.

---

## 📐 기본 스펙과 근거

| 항목 | 값 | 근거 |
|---|---|---|
| 시스템 클럭 | 100 MHz | Basys-3 온보드 오실레이터 |
| UART | 9600 bps, 8N1, **16배 오버샘플링** | 아래 계산 |
| 디바운스 | 4 kHz x 8샘플 = 2 ms | 1.5 ms 누름은 무시, 2.25 ms는 통과 (TB B3에서 확인) |
| SR04 | 0 ~ 400 cm, 측정 주기 60 ms | 데이터시트 58 us/cm, 400 cm면 echo 23.2 ms, 30 ms 동안 응답이 없으면 오류 |
| DHT11 | 시작 LOW 18 ms, 40비트, 체크섬 mod 256 | 데이터시트, 전원 후 1초 · 측정 간격 2초 대기 |
| FIFO | RX 8, TX 64 | RX는 9600 bps 수신 대비 디코더가 100 MHz로 즉시 pop해 8 B로 충분 / TX는 최장 1줄 13 B (`HH:MM:SS.CC` + CR LF), `/auto all` 5줄 연속 출력(약 50 B)을 stall 없이 수용 |

### 16배 오버샘플링을 고른 이유

| N배 | 카운트 | 실제 baud | 속도 오차 | data margin | 허용 baud 오차 |
|:-:|:-:|:-:|:-:|:-:|:-:|
| 8 | 1302 | 9600.61 | 0.0064 % | 0.375 bit | 3.95 % |
| **16** | **651** | **9600.61** | **0.0064 %** | **0.4375 bit** | **4.61 %** |
| 32 | 325 | 9615.38 | 0.16 % | 0.469 bit | 4.93 % |
| 64 | 162 | 9645.06 | 0.47 % | 0.484 bit | 5.10 % |

* tick 카운터는 `100_000_000 / (9600 * N)`을 정수 나눗셈으로 구해서, 32배 · 64배는 버림 오차가 커집니다.
* `uart_rx`는 start 엣지를 tick 때만 보기 때문에 최대 1/N bit 늦게 잡고, 그만큼 margin이 0.5 - 1/N으로 줄어듭니다.
* 16배는 8배와 속도 오차가 같으면서 margin이 넓고, 그 이상은 margin이 0.03 bit 정도만 늘어납니다.
* 이 허용 오차는 이후 [UVM 프로젝트](../02_UART_Loopback_UVM/README.md#-baud-허용-오차-이론-vs-측정)에서 시뮬레이션으로 다시 측정했습니다.

![허용 baud 오차 계산](img/baud_tolerance_calc.png)

---

## 🔑 주요 구현 내용

### 1. UART ASCII 디코더
* **형식**: `/` + 명령 + 공백 1칸 + 옵션
* **즉시 실행**: 명령마다 옵션 길이가 고정이라 Enter를 기다리지 않음
* **오류 복구**: 형식이 틀리면 `ERROR`를 한 번 보내고 IDLE로 돌아감. 틀린 글자가 `/`면 그 자리부터 새 명령으로 받음 (`/ge/get`은 ERROR 1줄 후 `/get` 실행)
* **남는 글자**: IDLE에서 `/`가 아닌 글자는 무시

### 2. UART 컨트롤러
* **제어권 전환**: 리셋 후에는 스위치가 화면을 정하고, 정상 `/mod`를 받으면 UART로 넘어감
* **버튼 우선순위**: 보드 버튼과 `/btn`이 같은 클럭에 겹치면 보드 버튼 먼저, `/btn`은 저장했다가 다음 클럭에 처리
* **전송 요청**: sender가 바쁠 때 들어온 `/get` · `/auto` 요청을 버리지 않고 개수로 저장 (v3에서 수정, 아래 H9)
* **전송 우선순위**: `ERROR`가 먼저, 그다음 `/get` · `/auto`. 1초 자동 전송은 다른 줄을 보내는 중이면 차례를 기다림

### 3. Top 통합 (`merge_final_top`)
* **포트 이름 규칙**: 입력 `i_*`, 출력 `o_*`, Top 안의 선 `w_*`, 스위치 `*_swN`. 한 신호는 출력부터 입력까지 같은 이름을 씀
* **공용 IP**: 리셋 동기화, 디바운서, 1 us tick (SR04 · DHT11), baud tick, FIFO를 모듈마다 두지 않고 하나씩만 둠
* **핀 충돌**: DHT11 DATA가 SR04 trig와 겹쳐서 JA1에서 JXADC3 (M2)로 옮김

---

## ✅ 검증

### TB 구조
```
tb_merge_harness.sv          # 공통 하네스
 ├─ DUT : merge_final_top
 ├─ 핀 모델 : 버튼 (채터링), 스위치, PC UART,
 │            SR04 (거리 -> echo 폭, 무응답, 고착), DHT11 (40비트, 체크섬, 선 끊김)
 ├─ 모니터  : FND 문자열, 받은 UART 줄, LED
 └─ 스코어보드 : OK / FAIL 집계 -> [SUMMARY]
tb_A_reset.sv ~ tb_L_integration.sv   # 하네스는 그대로 두고 시나리오만 작성
```

* 기대값은 DUT가 실제로 내는 값이 아니라 스펙 표 (명령 표, LED 표, 데이터시트 타이밍)에서 가져왔습니다.
* `FAST = 1`이면 시간 파라미터만 줄이고, 판정 코드도 같은 파라미터로 계산해서 판정 기준은 바뀌지 않습니다. 실제 시간 TB는 따로 돌렸습니다.

### 그룹 TB 결과

| TB | 영역 | 시나리오 | 검사 | 결과 |
|---|---|:-:|:-:|:-:|
| A | 리셋 | 2 | 14 | ✅ |
| B | 버튼 / 디바운스 | 5 | 14 | ✅ |
| C | 모드 선택 | 8 | 30 | ✅ |
| D | 스톱워치 | 7 | 15 | ✅ |
| E | 시계 | 6 | 23 | ✅ |
| F | 타이머 | 6 | 16 | ✅ |
| G | UART 수신 / 디코더 | 9 | 52 | ✅ |
| H | UART 컨트롤러 / 전송 | 12 | 31 | ✅ |
| I | SR04 | 11 | 26 | ✅ |
| J | DHT11 | 14 | 30 | ✅ |
| K | FND / LED | 6 | 28 | ✅ |
| L | 통합 | 6 | 26 | ✅ |
| **합계** | | **92** | **305** | **305 / 305 PASS** |

전체 시나리오는 [docs/tb_scenario.md](docs/tb_scenario.md), 결과는 [docs/TB_RESULT_SUMMARY_1031.md](docs/TB_RESULT_SUMMARY_1031.md)에 있습니다.

### TB 검증 (버그 주입)

| 넣은 버그 | 잡은 TB | 결과 |
|---|---|:-:|
| 디바운서 8샘플 AND를 OR로 | B | ✅ |
| 모드 MUX가 `/mod` 무시 | C | ✅ |
| 스톱워치 tick 1클럭 짧음 | F (D는 놓침) | ✅ |
| DHT11 체크섬 검사 제거 | J | ✅ |
| UART 거리 백의 자리 오류 | I (H는 놓침) | ✅ |
| 12시간 0시, SR04 한계, FND 점, LED 배선 | 여러 TB | ✅ |

9개 모두 잡았고, 처음 노린 TB가 놓친 2개는 다른 그룹 TB가 잡았습니다.

---

## 🚀 트러블슈팅

### 1. FND는 오류인데 PC에는 정상값이 감 (v1 -> v2)

| 상황 | FND | PC (v1) | PC (v2) |
|---|---|---|---|
| SR04 범위 밖 | `Err2` | `400cm` | `Err 2` |
| DHT11 선 뽑음 | `Err1` | `32%24C` (이전 값) | `Err 1` |
| DHT11 첫 측정 전 | `----` | `00%00C` | `--%--C` |

* **문제**: 보드 시연 중 센서 오류가 나면 FND와 PC 터미널 표시가 달랐음
* **원인**: 센서 상태 신호가 FND MUX로만 가고, 전송 MUX에는 값만 들어감
* **해결**: 24비트 포트 폭은 그대로 두고 전송 데이터의 남는 윗비트에 상태를 실어, sender가 보낼 글자를 고르게 함 (2곳 수정)
* **결과**: 시뮬레이션 불일치 0, 보드에서도 FND와 PC 표시가 같아짐

### 2. 스펙 기반 TB가 찾은 결함 8건 (v2 -> v3)

| ID | 현상 | 원인 | 수정 |
|---|---|---|---|
| H9 | `/get` 20번 연속 → 15줄만 옴 | 대기 요청을 1비트로 저장 | 요청을 개수로 저장 |
| L6 | 초가 넘어가는 순간 `/get` → 1초 늦은 값 | 올림이 1클럭 늦음 | 같은 클럭에 올림 |
| H7 | `/auto` 끄고 다시 켜면 첫 줄이 0.54초 만에 | 끌 때 1초 카운터를 안 지움 | 끌 때 카운터 0 |
| G7 | `/off` 오타 뒤 정상 `/off`도 계속 ERROR | 오류 처리에서 레지스터 하나를 안 지움 | 오류 때 0으로 |
| G3, D7, E6, J14 | `/set` 옵션 비교 없음, 랩 값 전송, 안 보이는 자리 설정, 습도 100 표시 | | 각각 수정 |

* **문제**: 설계자가 만든 통합 TB는 전부 PASS였는데, 스펙 기반으로 작성한 그룹 TB(v2, 10/31)에서 8건이 스펙 불일치(`ISSUE`)로 검출됨
* **원인**: 설계자 TB의 시나리오에 경계 조건·연속 요청·오류 복구 상황이 빠져 있었음
* **해결**: 파일 5개, 8곳 수정. 보드에서는 ILA (L6)와 PC 쪽 UART 시각 기록 (H7, H9)으로 수정 전후 확인
* **결과**: v2 297 정상 PASS + 8 ISSUE → **v3 305 / 305 PASS (ISSUE 0)**, WNS +0.320 → +1.442 ns, LUT 1,489 → 1,476

---

## ⚙️ 구현 결과

| 항목 | 값 |
|---|---|
| LUT | 1,476 (7.1 %) |
| FF | 738 |
| WNS | +1.442 ns @ 100 MHz |

---

## 📚 배운 점
**기대값은 스펙에서 가져와야 합니다.** 설계자 TB는 DUT가 원래 하던 동작을 기준으로 작성돼서 결함 8건을 하나도 못 잡았고, 스펙 표에서 출발한 그룹 TB는 잡았습니다.

**출력이 두 곳이면 둘 다 확인해야 합니다.** 센서 오류를 FND로만 확인하다가 PC 출력이 틀린 걸 놓쳤습니다.

**테스트벤치도 검증 대상입니다.** 버그를 넣어 보니 어떤 TB가 무엇을 놓치는지 보였고, TB끼리 서로 보완하도록 시나리오를 나눌 수 있었습니다.

**숫자를 먼저 정하면 TB가 쉬워집니다.** 오버샘플링 배수, 디바운스 시간, 센서 한계를 계산으로 정해 두니 TB 경계값 (1.5 / 2.25 ms, 23.2 ms)이 바로 나왔습니다.

---

## 📌 향후 개선
* 그룹 TB에서 PASS/FAIL 개수뿐 아니라 코드 커버리지도 수집
* `uart_rx`에서 stop 비트를 검사해 프레임 오류 보고
* 그룹 TB를 UVM 환경으로 옮기기 ([UVM 프로젝트](../02_UART_Loopback_UVM/README.md)에서 시작)

---

## 🖥️ 개발 환경

| 항목 | 내용 |
|---|---|
| HDL | Verilog, SystemVerilog |
| Tool | Vivado 2022.2, XSim, ILA |
| Board | Digilent Basys-3 (Artix-7 XC7A35T) |
| 센서 | HC-SR04 (JA1, JA2), DHT11 (JXADC3, 풀업) |
| UART | 9600 bps, 8N1, 16배 오버샘플링 |

---

## 📁 파일 구조 및 주요 코드 바로가기

* **담당 RTL**: [`merge_final_top.v`](FPGA_Integrated_System.srcs/sources_1/new/merge_final_top.v) · [`02_UART_ASCII_DECODER.sv`](FPGA_Integrated_System.srcs/sources_1/new/UART/02_UART_ASCII_DECODER.sv) · [`01_UART_CONTROLLER.sv`](FPGA_Integrated_System.srcs/sources_1/new/UART/01_UART_CONTROLLER.sv) · [`uart_top.v`](FPGA_Integrated_System.srcs/sources_1/new/UART/uart_top.v)
* **검증 TB**: [`tb_merge_harness.sv`](FPGA_Integrated_System.srcs/sim_1/new/tb_merge_harness.sv) · [`group/` (tb_A ~ tb_L)](FPGA_Integrated_System.srcs/sim_1/new/group)
* **제약 파일 / 문서**: [`merge_final_top.xdc`](FPGA_Integrated_System.srcs/constrs_1/new/merge_final_top.xdc) · [`tb_scenario.md`](docs/tb_scenario.md) · [`TB_RESULT_SUMMARY_1031.md`](docs/TB_RESULT_SUMMARY_1031.md)

```
01_FPGA_Integrated_System/
├── FPGA_Integrated_System.srcs/
│   ├── sources_1/new/
│   │   ├── merge_final_top.v        # Top
│   │   ├── UART/                    # 디코더, 컨트롤러, rx, tx, sender
│   │   ├── WTS/                     # 스톱워치 / 시계 / 타이머
│   │   ├── SR04/                    # 초음파
│   │   ├── DHT11/                   # 온습도
│   │   ├── FND_LED/                 # FND 컨트롤러, LED 출력
│   │   └── IP/                      # 공용: baud tick, 디바운서, FIFO, 리셋 동기화 등
│   ├── constrs_1/new/
│   │   └── merge_final_top.xdc
│   └── sim_1/new/
│       ├── tb_merge_harness.sv      # 공통 하네스
│       ├── group/                   # tb_A_reset ~ tb_L_integration
│       └── module_tb/               # UART 단위 TB
├── wcfg/                            # 그룹 TB별 파형 설정
├── docs/                            # TB 시나리오, 결과, 블록 다이어그램
├── img/
├── Team4_Final.pdf                  # 최종 발표 자료
└── README.md
```
