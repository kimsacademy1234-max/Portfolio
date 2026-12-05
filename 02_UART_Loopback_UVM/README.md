# UART Loopback + ASCII 명령 디코더 UVM 검증

📅 **프로젝트 정보**

- **진행 기간** : 2026.11.25 ~ 2026.11.30 (개인)
- **검증 대상** : `uart_loopback_top` — UART RX (16 배 오버샘플링) → FIFO → ASCII 명령 디코더 / TX 에코
- **기술 스택** : `SystemVerilog` `UVM 1.2` `Synopsys VCS W-2024.09` `Verdi`
- **원본 저장소** : [System_Verilog / uvm / 02_uart_loop_back](https://github.com/kimsacademy1234-max/System_Verilog/tree/main/system_verilog/uvm/02_uart_loop_back)

| 핵심 수치 | 값 | 비고 |
|---|---|---|
| Loopback | **1,239 / 1,239 PASS** | normal test, 명령 200 개 |
| 명령 판독 | **182 판독 · fail 0** | 정상 → handshake 142, 오류 → error 40 |
| 기능 커버리지 | **100 %** | 5 개 covergroup (normal test) |
| baud 허용 오차 실측 | FASTER **4.5 %** · SLOWER **6.0 %** 까지 무오류 | 이론 한계 4.86 % · 6.25 % 와 일치 |

---

## 📌 프로젝트 개요

[FPGA 통합 시스템](../01_FPGA_Integrated_System/README.md)에서 직접 설계한 UART 수신 경로 (RX · FIFO · ASCII 디코더) 와 같은 구조의 DUT 를 **UVM 환경으로 다시 검증**했다. 고정 시나리오 TB 로는 확인하기 어려운 **랜덤 형식 오류 · 프레임 간격 · baud 오차**를 제약 랜덤으로 만들고, 기능 커버리지로 "무엇을 확인했는지"를 숫자로 남겼다.

### 검증 목표

| # | 목표 | 확인 방법 |
|---|---|---|
| G1 | RX 로 들어온 바이트가 손실 · 변형 없이 TX 로 에코 | 스코어보드 loopback 비교 |
| G2 | 정상 명령 → handshake + 명령 신호 1 개가 같은 클럭에 1 클럭 펄스 | 스코어보드 명령 판독 |
| G3 | 형식 오류 → error 펄스만, handshake · 명령 신호 없음 | 스코어보드 명령 판독 |
| G4 | 프레임 간격 0 ~ 65 · 연속 전송에서도 G1 ~ G3 유지 | interval 커버리지 + burst test |
| G5 | baud 오차 ± 0 ~ 10 % 에서 어디까지 받는지 | fast / slow test, 오차별 집계 |

---

## 🏗️ 검증 환경 구조

```
base_uart_test
└── uart_env
    ├── agt_rx  : sqr ◀ seq · drv (i_rx 구동) · mon_rx (i_rx 샘플) ──┐
    ├── agt_tx  : mon_tx (o_tx 샘플) ──────────────────────────────┤
    ├── agt_cmd : mon_cmd (디코더 출력 handshake / error / 명령) ───┤
    ├── scb     ◀── imp_rx / imp_tx / imp_cmd ─────────────────────┤  analysis port 1 : N
    └── cov     ◀── imp_rx / imp_tx / imp_cmd ─────────────────────┘
```

| 설계 결정 | 이유 |
|---|---|
| seq item = **1 바이트** | driver · 모니터 · loopback 스코어보드를 명령 형식과 무관하게 유지. 명령 단위 정보 (명령어 · 공백 · CR/LF · 오류 종류) 는 시퀀스가 가짐 |
| 기대값은 **rx 바이트로만** 결정 | DUT 출력을 정답으로 쓰지 않음. `"/" + 명령 + " " + CR/LF` 이면 valid → 정답표에서 기대 명령 |
| 명령 큐는 **mon_rx 기준** | mon_rx 는 stop 중앙에서 write 해서 handshake 보다 먼저 도착. mon_tx 기준이면 1 프레임 (≈ 1 ms) 늦어 판독 불가 |
| 시퀀스 종류는 `item_random()` 오버라이드 | base · fast · slow · burst 가 바이트 속성 (kind · baud_pct · interval) 만 다름 |

---

## 🎲 자극 — 제약 랜덤

| 필드 | 분포 |
|---|---|
| 명령 | 6 종 (`/get` `/set` `/btn` `/mod` `/auto` `/off`) 균등 |
| 종단 | CR 40 % · LF 40 % · CRLF 20 % |
| 형식 | 정상 70 % · 오류 9 종 30 % |
| 프레임 간격 | 0 ~ 65 (1 단위 = 100 ns) |
| baud 오차 | FASTER / SLOWER × 0 ~ 10 % (0.5 % 간격) |

| 오류 종류 | 예 | 기대 |
|---|---|---|
| `NO_SLASH` | `get \r` | 출력 없음 |
| `CHAR_MISS` · `CHAR_EXTRA` · `TYPO` · `UPPER` | `/gt` · `/gext` · `/gxt` · `/gEt` | error |
| `SPACE_MISS` · `SPACE_EXTRA` | `/get\r` · `/get  \r` | error |
| `TERM_MISS` | `/get ` → 다음 `/` | error 1 번, 다음 명령은 정상 |
| `GARBAGE` | 랜덤 1 ~ 7 바이트 | 스코어보드 판정 |

- 오타 · 추가 글자에는 **어떤 명령에도 안 쓰이는 소문자**만 사용 → 우연히 다른 정상 명령이 되지 않게
- 마지막 명령에는 `TERM_MISS` · `GARBAGE` 금지 → 다음 명령이 없으면 DUT 출력이 정해지지 않음

---

## 📊 기능 커버리지 — 100 % 의 의미

| covergroup | 무엇을 셌나 | normal test |
|---|---|---|
| `cg_interval` | 프레임 간격 0 ~ 65 값마다 (66 bin) | 100 % |
| `cg_byte` | `/` · CR · LF · 공백 · 소문자 · 대문자 | 100 % |
| `cg_out` | 명령별 handshake 6 종 + error | 100 % |
| `cg_cmd` | valid / invalid × handshake / error, 명령 × 종단 | 100 % |
| `cg_err` | **관측한 오류 종류 10 종 × DUT 결과** | 100 % |

- `cg_err` 는 시퀀스가 정한 오류 종류를 넘겨받지 않고, **DUT 가 실제로 받은 바이트 열을 다시 분류** (`classify_cmd()`) 해서 센다 → "보냈다"가 아니라 "DUT 가 받았다"를 증명
- 오류가 나는 순간의 큐는 첫 번째로 틀린 글자까지만 있어서 종류를 구분할 수 없음 → **명령이 끝날 때까지 모은 뒤** 다음 바이트에서 결과와 함께 확정
- 반대 조합 (valid → error, invalid → handshake) 은 DUT 버그이므로 `ignore_bins`, 스코어보드가 fail 로 잡음

<!-- TODO: 코드 커버리지 (line · cond · FSM · branch · toggle) 수치 — VCS -cm 으로 수집함 (simv.vdb), urg 리포트 수치 넣기 -->

---

## 📐 baud 허용 오차 — 이론 vs 측정

DUT `uart_rx` 는 start 엣지를 tick 때만 확인하고 (최대 1/16 bit 늦음), 8 tick 뒤 중앙 · 이후 16 tick 마다 샘플한다. stop 비트는 검사하지 않으므로 마지막 샘플은 **D7 중앙**이다.

| 방향 | 깨지는 조건 (d = 검출 지연 0 ~ 1/16 bit) | 이론 한계 | UVM 측정 |
|---|---|---|---|
| FASTER (송신 비트가 짧음) | D7 샘플이 D7 끝을 넘음 : `e > (0.5 − d) / 9` | **4.86 %** ~ 5.56 % | 4.5 % 까지 0 fail · **5.0 % 첫 fail** |
| SLOWER (송신 비트가 김) | D7 샘플이 D7 시작보다 앞섬 : `e > (0.5 + d) / 8` | **6.25 %** ~ 7.03 % | 6.0 % 까지 0 fail · **6.5 % 첫 fail** |

![baud 허용 오차 이론 vs 측정](img/baud_tolerance.png)

- 측정 경계가 이론 범위 안에 들어옴 → 설계 시 계산한 margin 이 실제 동작과 맞음을 확인
- 한계를 넘어도 일부 PASS 가 남는 이유 : 이웃 비트 값이 같으면 잘못된 비트를 읽어도 값이 맞음
- FINAL 설계 때 쓴 일반식 (stop 중앙 9.5 bit 기준, 4.61 %) 은 두 측정값보다 작아 **보수적인 설계 기준**이었다

---

## ✅ 결과

| 테스트 | Loopback | 명령 판독 | 결과 |
|---|---|---|---|
| `normal` | 1,239 / 1,239 | 182 (pass 142 · error_pass 40 · **fail 0**) | **PASSED** |
| `burst` (간격 0) | 1,240 / 1,240 | 188 · fail 0 | **PASSED** |
| `fast` · `slow` | 오차별 집계 (위 표) | 허용 오차 측정 모드 | **PASSED** (UVM_ERROR 0) |
| `random` (FASTER · SLOWER 섞음) | 오차별 집계, 같은 경계 (4.5 % · 6.0 %) 재현 | 허용 오차 측정 모드 | **PASSED** (UVM_ERROR 0) |

---

## 🚀 문제 해결 (Troubleshooting)

### 1. 시뮬레이션 시간이 멈추고 로그가 무한 반복 (zero-delay loop)

- **문제** : 첫 handshake 시각에서 시뮬레이션 시간이 멈추고 같은 로그가 약 147 만 번 출력 (`sim.log` 413 MB)
- **원인** : `uart_cmd_monitor` 가 `forever` 안에서 `wait(handshake || error)` 로 **레벨**을 기다림. 1 클럭 펄스가 1 인 동안 `wait` 는 바로 통과하고, 루프 안에 시간이 진행되는 구문이 없어 같은 시각에서 무한 반복
- **해결** : `@(posedge clk); if (handshake || error)` 로 바꿔 클럭마다 한 번만 샘플
- **결과** : 1 클럭 펄스 = write 1 번, 정상 종료. 같은 시각 로그가 반복되면 zero-delay loop 를 먼저 의심하게 됨

### 2. 정상 명령인데 `CMD FAIL` (스코어보드 판독 순서 — TB 버그)

- **문제** : 명령 200 개 실행에서 정상 명령이 `CMD FAIL` 3 ~ 4 건. 파형상 DUT 는 정상
- **원인** : `TERM_MISS` 의 error 는 **다음 명령의 `/`** 때문에 나온다. 스코어보드는 그 `/` 를 먼저 받아 큐를 새로 시작한 뒤 error 를 판독하고 큐를 지움 → 다음 명령의 `/` 가 사라져 다음 정상 명령이 FAIL. 다음 명령이 오류 명령이면 우연히 맞아서 숨어 있었음
- **해결** : `/` 를 받을 때 이전 큐를 `prev_q` 로 보관하고, 그 뒤 오는 error 는 `prev_q` 로 판독
- **결과** : `CMD FAIL` 0 건. **FAIL 이 DUT 버그인지 TB 버그인지 파형으로 먼저 가르는** 습관을 얻음

---

## 📚 배운 점

- **커버리지 100 % 는 "무엇을 세었나"까지 설명해야 의미가 있다** : 보낸 것이 아니라 DUT 가 받은 바이트로 분류한 `cg_err` 를 따로 만든 이유
- **기대값의 출처** : DUT 출력이 아니라 입력 (rx 바이트) 과 정답표로만 판정해야 DUT 버그를 기대값에 섞지 않는다
- **이론 → 측정** : 설계 때 계산한 baud 허용 오차를 UVM 으로 0.5 % 단위 측정해 맞춰 보니, 스펙 숫자가 "추정"에서 "근거"가 됐다
- **TB 버그도 버그** : 두 트러블슈팅 모두 DUT 가 아니라 TB 문제였다. 펄스 샘플링 방식과 이벤트 도착 순서를 설계 단계에서 정해 둬야 한다

---

## 🖥️ 개발 환경

| 항목 | 내용 |
|---|---|
| 언어 | SystemVerilog, UVM 1.2 |
| 시뮬레이터 | Synopsys VCS W-2024.09-SP1 (코드 커버리지 line · cond · FSM · branch · toggle 수집) |
| 파형 · 디버그 | Verdi W-2024.09-SP2 |
| DUT 파라미터 | 100 MHz, 9600 bps 8N1, 16 배 오버샘플링, FIFO RX 4 · TX 4 |
