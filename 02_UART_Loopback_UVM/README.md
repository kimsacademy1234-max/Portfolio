# UART Loopback + ASCII 명령 디코더 UVM 검증

## 📅 프로젝트 정보
* **진행 기간**: 2026.11.25 ~ 2026.11.30 (개인)
* **검증 대상**: `uart_loopback_top` (16배 오버샘플링 UART RX, FIFO, ASCII 명령 디코더, TX 에코)
* **기술 스택**: `SystemVerilog` `UVM 1.2` `Synopsys VCS W-2024.09` `Verdi`
* **발표 자료**: [UART_Loopback_UVM_Presentation.pdf](UART_Loopback_UVM_Presentation.pdf)

---

## 📝 개요
[FPGA 통합 시스템](../01_FPGA_Integrated_System/README.md)에서 직접 설계한 UART 수신 경로 (RX, FIFO, ASCII 디코더)를 UVM으로 다시 검증했습니다.
고정 시나리오 TB로는 랜덤한 형식 오류, 프레임 사이 간격, baud 오차를 고루 넣기 어려워서 제약 랜덤으로 만들었고, 실제로 무엇을 확인했는지는 기능 커버리지로 남겼습니다.
설계 때 계산한 baud 허용 오차도 이 환경에서 직접 측정해 비교했습니다.

> **DUT 범위 참고**: FPGA 통합 시스템의 전체 디코더에서 옵션 파싱은 컨트롤러 단계와 연동되므로, 본 UVM 환경에서는 **UART RX + FIFO + 명령 헤더 디코더(`"/" + 명령 + " " + CR/LF`) + TX 에코 경로**를 독립 검증 대상으로 분리해 심층 검증했습니다.

---

## 🏗️ 검증 환경 구조
![UVM 환경](img/uvm_env.png)

| 설계 결정 | 이유 |
|---|---|
| seq item = **1바이트** | driver, 모니터, loopback 비교를 명령 형식과 상관없이 유지. 명령 단위 정보 (명령어, 공백, CR/LF, 오류 종류)는 시퀀스가 가짐 |
| 기대값은 **rx 바이트로만** 결정 | DUT 출력을 정답으로 쓰지 않음. 받은 바이트가 `"/" + 명령 + " " + CR/LF`면 정상 명령이고, 기대 출력은 정답표에서 가져옴 |
| 명령 큐는 **mon_rx 기준** | mon_rx는 stop 비트 중앙에서 write해서 handshake보다 먼저 도착. mon_tx 기준이면 한 프레임 (약 1 ms) 늦음 |
| 시퀀스는 `item_random()` 오버라이드 | base, fast, slow, burst는 바이트 속성 (kind, baud_pct, interval)만 다름 |

---

## 🎯 검증 목표

| # | 목표 | 확인 방법 |
|---|---|---|
| G1 | RX로 들어온 바이트가 그대로 TX로 나옴 | 스코어보드 loopback 비교 |
| G2 | 정상 명령이면 handshake와 명령 펄스 1개가 같은 클럭에 나옴 | 스코어보드 명령 판독 |
| G3 | 틀린 명령이면 error 펄스만 나옴 | 스코어보드 명령 판독 |
| G4 | 프레임 간격 0 ~ 65, 연속 전송에서도 G1 ~ G3 유지 | interval 커버리지 + burst test |
| G5 | 수신기가 baud 오차를 어디까지 받는지 | fast / slow test, 오차별 집계 |

---

## 🎲 자극 (제약 랜덤)

| 항목 | 분포 |
|---|---|
| 명령 | 6종 (`/get` `/set` `/btn` `/mod` `/auto` `/off`) 균등 |
| 종단 | CR 40 %, LF 40 %, CRLF 20 % |
| 형식 | 정상 70 %, 오류 9종 30 % |
| 프레임 간격 | 0 ~ 65 (1 단위 = 100 ns) |
| baud 오차 | FASTER / SLOWER, 0 ~ 10 % (0.5 % 간격) |

| 오류 종류 | 예 | 기대 |
|---|---|---|
| `NO_SLASH` | `get \r` | 출력 없음 |
| `CHAR_MISS`, `CHAR_EXTRA`, `TYPO`, `UPPER` | `/gt`, `/gext`, `/gxt`, `/gEt` | error |
| `SPACE_MISS`, `SPACE_EXTRA` | `/get\r`, `/get  \r` | error |
| `TERM_MISS` | `/get ` 뒤에 다음 `/` | error 1번, 다음 명령은 정상 |
| `GARBAGE` | 랜덤 1 ~ 7바이트 | 스코어보드가 판정 |

* 오타와 추가 글자에는 어떤 명령에도 쓰이지 않는 소문자만 써서, 오타가 우연히 다른 정상 명령이 되지 않게 했습니다.
* 테스트의 마지막 명령에는 `TERM_MISS`, `GARBAGE`를 넣지 않았습니다. 뒤에 명령이 없으면 DUT 출력이 정해지지 않기 때문입니다.

---

## 📊 기능 커버리지

| covergroup | 세는 것 | `base_uart_test` (random) | `uart_normal_test` |
|---|---|:-:|:-:|
| `cg_interval` | 프레임 간격 0 ~ 65 (66 bins) | **100 %** | **100 %** |
| `cg_byte` | `/`, CR, LF, 공백, 소문자, 대문자, 숫자 | **100 %** | **100 %** |
| `cg_out` | 명령별 handshake 6종 + error | **100 %** | **100 %** |
| `cg_cmd` | valid/invalid × handshake/error, 명령 6종 × CR/LF | **100 %** | **100 %** |
| `cg_err` | 관측한 오류 10종 × DUT 결과 | **100 %** | **100 %** |
| `cg_baud` | baud 오차 방향(FASTER/SLOWER) × 0.0~10.0 % (42 bins) | **100 %** | 0 % *(NORMAL 전용)* |

* `cg_err`는 시퀀스가 정한 오류 종류를 그대로 받지 않고, DUT가 실제로 받은 바이트를 다시 분류 (`classify_cmd()`)해서 셉니다. 그래서 "보냈다"가 아니라 "DUT가 받았다"를 보여 줍니다.
* error 펄스가 나오는 순간의 큐에는 처음 틀린 글자까지만 있어서 오류 종류를 가를 수 없습니다. 그래서 명령이 끝날 때까지 모은 뒤 다음 바이트에서 결과와 함께 샘플합니다.
* 반대 조합 (정상인데 error, 틀렸는데 handshake)은 DUT 버그라서 `ignore_bins`로 두고, 스코어보드가 fail로 잡습니다.

---

## 📐 baud 허용 오차: 이론 vs 측정
`uart_rx`는 start 엣지를 tick 때만 확인하고 (최대 1/16 bit 늦음), 8 tick 뒤 중앙에서 한 번, 그 뒤로 16 tick마다 샘플합니다. stop 비트는 검사하지 않아서 마지막으로 중요한 샘플은 D7 중앙입니다.

| 방향 | 깨지는 조건 (d = 검출 지연, 0 ~ 1/16 bit) | 이론 | UVM 측정 |
|---|---|:-:|---|
| FASTER (송신 비트가 짧음) | D7 샘플이 D7 끝을 넘음: `e > (0.5 - d) / 9` | **4.86 %** ~ 5.56 % | 4.5 %까지 fail 0, **5.0 %**에서 첫 fail |
| SLOWER (송신 비트가 김) | D7 샘플이 D7 시작보다 앞섬: `e > (0.5 + d) / 8` | **6.25 %** ~ 7.03 % | 6.0 %까지 fail 0, **6.5 %**에서 첫 fail |

![baud 허용 오차](img/baud_tolerance.png)

* 두 측정 경계 모두 이론 범위 안에 들어와서, 설계 때 계산한 margin이 실제 동작과 맞는다는 걸 확인했습니다.
* 한계를 넘어도 일부 바이트는 PASS합니다. 이웃 비트 값이 같으면 잘못된 비트를 읽어도 값은 맞기 때문입니다.
* FINAL 설계 때 쓴 일반식 (stop 중앙 9.5 bit 기준, 4.61 %)은 두 측정값보다 작아서 안전한 설계 기준이었습니다.

---

## ✅ 결과

| 테스트 | Loopback | 명령 판독 | 결과 |
|---|---|---|:-:|
| `normal` | 1,239 / 1,239 | 182 (pass 142, error_pass 40, fail 0) | ✅ |
| `burst` (간격 0) | 1,240 / 1,240 | 188, fail 0 | ✅ |
| `fast`, `slow` | 오차별 집계 (위 표) | 허용 오차 측정 모드 | ✅ (UVM_ERROR 0) |
| `random` (FASTER · SLOWER 섞음) | 위와 같은 경계 (4.5 %, 6.0 %) | 허용 오차 측정 모드 | ✅ (UVM_ERROR 0) |

테스트별 요약은 [`uart_loopback_uvm/log/SUMMARY.md`](uart_loopback_uvm/log/SUMMARY.md), 전체 로그는 [`uart_loopback_uvm/log/`](uart_loopback_uvm/log)에서 확인할 수 있습니다.

---

## 🚀 트러블슈팅

### 1. 시뮬레이션 시간이 멈추고 로그가 끝없이 반복됨
* **문제**: 첫 handshake 시각에서 시뮬레이션 시간이 멈추고 같은 로그가 약 147만 번 출력됨 (`sim.log` 413 MB)
* **원인**: `uart_cmd_monitor`가 `forever` 안에서 `wait(handshake || error)`로 기다림. 1클럭 펄스가 1인 동안 `wait`가 바로 통과하고, 루프 안에 시간이 흐르는 구문이 없었음
* **해결**: `@(posedge clk); if (handshake || error)`로 바꿔 클럭마다 한 번만 샘플
* **결과**: 펄스 1개에 write 1번, 테스트 정상 종료. 같은 시각 로그가 반복되면 zero-delay loop부터 의심하게 됨

### 2. 정상 명령이 `CMD FAIL`로 나옴 (TB 버그)
* **문제**: 명령 200개 실행에서 정상 명령 3 ~ 4개가 `CMD FAIL`. 파형상 DUT는 정상
* **원인**: `TERM_MISS`의 error는 다음 명령의 `/` 때문에 나옴. 스코어보드가 그 `/`를 먼저 받아 큐를 새로 시작한 뒤 error를 판독하면서 큐를 지워, 다음 명령이 `/`를 잃고 FAIL. 다음 명령이 오류 명령이면 결과가 우연히 맞아 드러나지 않았음
* **해결**: `/`를 받을 때 이전 큐를 `prev_q`로 보관하고, 뒤따르는 error는 `prev_q`로 판독
* **결과**: `CMD FAIL` 0건. 이후로는 FAIL이 나면 파형부터 보고 DUT 버그인지 TB 버그인지 먼저 가름

---

## 📚 배운 점
**커버리지 100 %는 무엇을 셌는지 설명할 수 있어야 의미가 있습니다.** 그래서 `cg_err`는 시퀀스가 보낸 것이 아니라 DUT가 받은 것으로 분류했습니다.

**기대값을 어디서 가져오는지가 중요합니다.** 입력 바이트와 정답표로만 판정해야 DUT 버그가 기대값에 섞이지 않습니다.

**계산한 숫자는 측정으로 확인합니다.** baud 허용 오차를 0.5 % 단위로 측정해 보니, 설계 때의 추정치가 근거 있는 숫자가 됐습니다.

**TB 버그도 버그입니다.** 두 문제 모두 테스트벤치 쪽이었습니다. 펄스를 어떻게 샘플할지, 이벤트가 어떤 순서로 도착하는지는 처음부터 정해 둬야 합니다.

---

## 📌 향후 개선
* `uart_rx`에 stop 비트 검사를 넣고 프레임 오류 테스트 추가
* FIFO를 채우는 full / overflow 테스트 (지금 자극으로는 깊이 4 FIFO가 차지 않음)
* 기능 커버리지와 함께 코드 커버리지 보고

---

## 🖥️ 개발 환경

| 항목 | 내용 |
|---|---|
| 언어 | SystemVerilog, UVM 1.2 |
| 시뮬레이터 | Synopsys VCS W-2024.09-SP1 (line, cond, FSM, branch, toggle 커버리지 수집) |
| 파형 | Verdi W-2024.09-SP2 |
| DUT | 100 MHz, 9600 bps 8N1, 16배 오버샘플링, FIFO RX 4 / TX 4 |

### 실행 (`Makefile`)
```bash
cd uart_loopback_uvm
make comp                                  # VCS 컴파일 (커버리지 옵션 포함)
make run TEST=uart_normal_test             # 단일 테스트 실행 (base_uart_test / uart_fast_test / uart_slow_test / uart_burst_test)
make run_all                               # 전체 5개 테스트 일괄 실행
make cov_report                            # URG 코드 커버리지 리포트 생성
make verdi                                 # Verdi 파형 뷰어 실행
```

---

## 📁 파일 구조 및 주요 코드 바로가기

* **TB 핵심**: [`uart_package.sv`](uart_loopback_uvm/tb/uart_package.sv) · [`uart_sequences.svh`](uart_loopback_uvm/tb/seq/uart_sequences.svh) · [`uart_driver.svh`](uart_loopback_uvm/tb/agent/uart_driver.svh) · [`uart_scoreboard.svh`](uart_loopback_uvm/tb/env/uart_scoreboard.svh) · [`uart_coverage.svh`](uart_loopback_uvm/tb/env/uart_coverage.svh) · [`Makefile`](uart_loopback_uvm/Makefile)
* **DUT RTL**: [`uart_loopback_top.sv`](uart_loopback_uvm/rtl/uart_loopback_top.sv) · [`uart_rx.sv`](uart_loopback_uvm/rtl/uart_rx.sv) · [`02_UART_ASCII_DECODER.sv`](uart_loopback_uvm/rtl/02_UART_ASCII_DECODER.sv)

```
02_UART_Loopback_UVM/
├── uart_loopback_uvm/
│   ├── rtl/
│   │   ├── uart_loopback_top.sv        # DUT Top
│   │   ├── uart_rx.sv                  # 16배 오버샘플링 수신기
│   │   ├── uart_tx.sv
│   │   ├── fifo.sv
│   │   ├── b_tick_gen.sv               # 9600 x 16 tick
│   │   └── 02_UART_ASCII_DECODER.sv    # 명령 디코더
│   ├── tb/
│   │   ├── uart_package.sv             # 파라미터, typedef, 정답표, classify_cmd, analysis imp
│   │   ├── uart_interface.sv           # DUT 인터페이스
│   │   ├── seq/
│   │   │   ├── uart_seq_item.svh       # 1바이트 트랜잭션 & 제약 조건
│   │   │   └── uart_sequences.svh      # base / normal / fast / slow / burst 시퀀스
│   │   ├── agent/
│   │   │   ├── uart_driver.svh         # UART 드라이버 (baud 오차 주입)
│   │   │   ├── uart_monitors.svh       # mon_rx, mon_tx, mon_cmd
│   │   │   └── uart_agents.svh         # agt_rx, agt_tx, agt_cmd
│   │   ├── env/
│   │   │   ├── uart_scoreboard.svh     # Loopback 비교, 명령 판독, tolerance 집계
│   │   │   ├── uart_coverage.svh       # 기능 커버리지 (6개 covergroup)
│   │   │   └── uart_env.svh            # Agent - Scoreboard - Coverage 연결
│   │   ├── tests/
│   │   │   └── uart_tests.svh          # 5개 UVM 테스트 (Factory type override)
│   │   └── tb_uart.sv                  # Top 모듈 (DUT 연결, config_db, run_test)
│   ├── log/                            # 테스트 로그 및 SUMMARY.md
│   ├── filelist.f
│   └── Makefile
├── img/
├── UART_Loopback_UVM_Presentation.pdf  # 발표 자료
└── README.md
```
