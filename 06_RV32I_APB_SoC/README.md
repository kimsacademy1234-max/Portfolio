# RV32I Multi-Cycle CPU 기반 APB SoC 설계 · 타이밍/면적 개선

## 📅 프로젝트 정보
* **진행 기간**: 2026.12.23 ~ 2026.12.29 (4인 팀)
* **설계 대상**: RV32I Multi-Cycle CPU에 RAM · GPO · GPI · GPIO · FND · UART를 APB로 연결하고 C 펌웨어로 구동하는 SoC
* **담당**: FND 페리페럴 (`APB_FND`) RTL · C 펌웨어 · SoC 통합 검증, CPU 타이밍 · 면적 개선 (v1 → v3), 트러블슈팅
* **기술 스택**: `SystemVerilog` `AMBA 3 APB` `RISC-V (RV32I)` `C` `riscv64-unknown-elf-gcc` `Vivado 2020.2` `XSim` `SVA` `Basys-3 (XC7A35T)`
* **발표 자료**: [5조_RV32I_APB_1229.pdf](발표자료/5조_RV32I_APB_1229.pdf) (담당 부분: 40 ~ 75쪽, 부록 77 ~ 95쪽 · 118 ~ 130쪽) · [Troubleshooting_CPU_Timing_Area.pdf](발표자료/Troubleshooting_CPU_Timing_Area.pdf) · [Troubleshooting_FND_O1_ROM.pdf](발표자료/Troubleshooting_FND_O1_ROM.pdf) · [Troubleshooting_Compile_Option_Jump_Table.pdf](발표자료/Troubleshooting_Compile_Option_Jump_Table.pdf)
* **바로가기**: [트러블슈팅 요약](#ts) · [1. 타이밍 위반](#ts1) · [2. LUT 58 % 사용](#ts2) · [3. FND 소등 · CPU 정지](#ts3)

| WNS (100 MHz) | 최대 주파수 | LUT | FF | SoC 통합 시험 |
|:---:|:---:|:---:|:---:|:---:|
| −1.171 → **+1.023 ns** | 89.5 → **111.4 MHz** | 12,128 → **1,976** (−83.7 %) | 2,867 → **651** (−77.3 %) | **12 / 12 PASS** |

---

## 📝 개요
앞서 만든 [Single-Cycle CPU](../05_RV32I_Single_Cycle_CPU/README.md)에 이어, 팀에서 Multi-Cycle CPU와 APB 버스로 SoC를 구성하고 Basys-3 보드에서 C 코드로 동작시킨 프로젝트입니다.
스위치로 화면을 고르면 FND에 시계 또는 PC에서 보낸 UART 문자가 표시되고, 현재 시각과 받은 문자는 PC 터미널로 다시 전송됩니다.

저는 FND 페리페럴의 RTL과 이를 구동하는 C 펌웨어를 만들었고, 통합 뒤 100 MHz를 만족하지 못하던 CPU의 critical path를 분석해 타이밍과 면적을 개선했습니다.

### 🎬 보드 시연 (1분)


https://github.com/user-attachments/assets/9b90b589-42e5-48a2-8da5-1a0e0beaa75b



| 시간 | 내용 |
|:---:|---|
| 0:00 | 스위치로 자리별 / 전체 화면 끄고 켜기, UART 문자 ↔ 시계 전환 |
| 0:17 | UART 모드 진입 시 `PUSH` → `empt` 표시, PC에서 보낸 문자를 FND에 표시 |
| 0:33 | FND에 시계를 표시하면서 1초마다 PC 터미널로 시각 전송 |
| 0:44 | 시계 모드에서 받은 문자를 RX FIFO에 보관했다가 UART 모드에서 표시 |

---

## 👥 팀 구성

| 이름 | 담당 |
|---|---|
| **정안성 (본인)** | **FND 페리페럴 · C 펌웨어, 타이밍 · 면적 개선, 트러블슈팅** |
| 곽지균 | CPU · APB Requester · RAM 통합, ISA 검증 (C + UVM) |
| 신동호 | GPO · GPI · GPIO |
| 서은랑 | UART TX / RX · FIFO |

---

## 🏗️ 시스템 구조

![RV32I_TOP 전체 블록도](img/block/RV32I_SOC_Block_Diagram.png)

* CPU의 load / store 요청을 APB Requester가 `IDLE → SETUP → ACCESS` 전송으로 변환
* 주소를 해석해 `PSELx[5:0]` 중 하나를 선택하고, 해당 장치의 `PRDATA` · `PREADY`를 CPU로 전달
* CPU는 `FETCH → DECODE → EXECUTE → MEM → WB` FSM으로 동작하며 `PREADY = 0`이면 MEM에서 대기
* 명령어당 cycle: 연산 · 분기 · 점프 3, store 6, load 7 (추가 대기 0 기준)

| Slave | 장치 | 베이스 주소 | 기능 |
|:---:|---|---|---|
| 0 | RAM | `0x1000_0000` | 256 byte, byte / halfword / word 접근 |
| 1 | GPO | `0x2000_0000` | 8 bit 출력 (LED) |
| 2 | GPI | `0x2000_1000` | 8 bit 입력 (스위치) |
| 3 | GPIO | `0x2000_2000` | 입력 4 bit + 출력 4 bit |
| **4** | **FND (담당)** | `0x2000_3000` | 4자리 7-segment |
| 5 | UART | `0x2000_4000` | 송수신, FIFO 각 32 byte, 9600 baud |

### RV32I CPU (v3)

![RV32I_CPU 상세 블록도](img/block/RV32I_CPU_Block_Diagram_Detail.png)

<details>
<summary>APB Requester 상세 블록도</summary>

![APB_REQUESTER 상세 블록도](img/block/APB_REQUESTER_Block_Diagram_Detail.png)

</details>

---

<a id="ts"></a>

## 🔥 트러블슈팅 (담당 파트)

| # | 문제 | 원인 | 해결 | 결과 |
|:---:|---|---|---|---|
| [1](#ts1) | 100 MHz setup 위반 206건 | ROM read부터 write-back까지 한 cycle에 연결, ALU 제어 신호를 EXECUTE에서 생성 | ROM 출력에 IR 추가, ALU 제어 신호를 DECODE에서 FF에 저장 | WNS −1.171 → **+1.023 ns** |
| [2](#ts2) | LUT 58.3 % 사용 | 256 byte Data RAM이 FF 2,048개와 큰 MUX로 합성 | byte 단위 4 bank로 분할해 LUTRAM으로 전환 | LUT 12,128 → **1,964** (v2) |
| [3](#ts3) | 보드에서 FND 전체 소등, CPU 정지 | `-O1`이 만든 Jump Table을 ROM에서 `lw`로 읽으려다 무한 대기 | `-O0`으로 ROM과 비트스트림 재생성, 이후 `-O1 -fno-jump-tables`로 개선 | 보드 정상 표시 (`-O0`), 시뮬레이션 **16개 항목 통과** · ROM 922 → **471 word** (−48.9 %, 시뮬레이션) |

리포트: CPU 타이밍 · 면적은 [발표 PDF 발췌 (22쪽)](발표자료/Troubleshooting_CPU_Timing_Area.pdf), FND 소등은 [별도 리포트 (3쪽)](발표자료/Troubleshooting_FND_O1_ROM.pdf), 컴파일 옵션 개선은 [발표 PDF 발췌 (6쪽)](발표자료/Troubleshooting_Compile_Option_Jump_Table.pdf)

### 버전별 결과 (v1 → v3)

![v1, v2, v3 결과 비교](img/timing/result_chart.png)

| 항목 | v1 | v2 (IR · RAM 4 bank) | v3 (제어 신호 FF) | v1 → v2 | v2 → v3 | v1 → v3 |
|---|---:|---:|---:|---:|---:|---:|
| WNS | −1.171 ns | +0.227 ns | **+1.023 ns** | +1.398 ns | +0.796 ns | **+2.194 ns** |
| TNS | −67.963 ns | 0 | 0 | - | - | 모두 해소 |
| 위반 / 전체 endpoint | 206 / 6,265 | 0 / 2,106 | 0 / 2,111 | - | - | 모두 해소 |
| Critical path | 10.697 ns | 9.736 ns | **8.752 ns** | −9.0 % | −10.1 % | **−18.2 %** |
| 최대 주파수 | 89.5 MHz | 102.3 MHz | **111.4 MHz** | +14.3 % | +8.9 % | **+24.4 %** |
| LUT | 12,128 | 1,964 | **1,976** | −83.8 % | +0.6 % | **−83.7 %** |
| FF | 2,867 | 646 | **651** | −77.5 % | +0.8 % | **−77.3 %** |
| 전력 (추정) | 0.133 W | 0.106 W | 0.104 W | −20.3 % | −1.9 % | −21.8 % |
| 명령어당 cycle | 3 / 6 / 7 | 3 / 6 / 7 | 3 / 6 / 7 | 동일 | 동일 | 동일 |

* 측정 조건: Basys-3 (XC7A35T), Vivado 2020.2, post-implementation, clock 주기 10 ns
* 최대 주파수는 `1 / (10 ns − WNS)`로 환산한 STA 기준값이며 보드 실측값이 아닙니다.
* 전력은 Vivado 추정치이고 Confidence level이 Low라 참고용입니다.
* 명령어당 cycle은 연산 · 분기 · 점프 / store / load 순서입니다.

---

<a id="ts1"></a>

## 🔥 트러블슈팅 1: 100 MHz 타이밍 위반

### 1-1. 문제: 206개 endpoint에서 setup 위반

![v1 타이밍 위반과 LUT 58 % 사용을 보여 주는 Vivado 결과](img/timing/v1_problem.png)

| v1 critical path | 값 |
|---|---|
| 출발 → 도착 | `U_PC/pc_q_reg[6]` → Register File |
| Data path delay | 10.697 ns |
| Logic / 배선 | 2.763 ns (25.8 %) / **7.934 ns (74.2 %)** |
| Logic level | 13 (LUT 9, MUXF 4) |
| Slack | 10 − 10.697 − 0.474 (setup · skew · uncertainty) = **−1.171 ns** |

### 1-2. v1 원인: ROM read부터 write-back까지 이어진 단일 경로

ROM은 비동기 read인데 출력에 register가 없어 `PC → ROM → decode → ALU → WB MUX → Register File`이 하나의 조합 경로가 됩니다.

![v1 critical path 회로도](img/timing/v1_path_schematic.png)

![v1 critical path를 표시한 CPU 블록도](img/timing/v1_path_block.png)

| 구간 | ① ROM read | ② decode | ③ ALU 입력 MUX | ④ ALU | ⑤ WB MUX | 합계 |
|---|---:|---:|---:|---:|---:|---:|
| 지연 (ns) | 3.125 | 1.020 | 0.822 | 3.772 | 1.958 | **10.697** |

가장 느린 경로 10개가 모두 PC에서 출발했습니다. 특정 경로 하나가 아니라 **구조의 문제**로 판단해, 개별 경로를 줄이는 대신 경로를 register로 나누기로 했습니다.

![v1 가장 느린 경로 10개](img/evidence/v1_worst10.png)

### 1-3. v2 해결: ROM 출력에 IR 추가

v1의 FETCH는 `EXEPC`에 임시 저장한 다음 PC를 `PC`로 옮기기만 하는 cycle이었습니다. `EXEPC`를 없애고 다음 PC를 명령어의 마지막 cycle에 바로 저장하면 FETCH가 비므로, 이 cycle을 ROM read에 쓰고 결과를 32 bit IR에 저장했습니다.

![IR을 추가하고 EXEPC를 제거한 v2 CPU 구조](img/timing/v2_ir_block.png)

```systemverilog
always_ff @(posedge PCLK, negedge PRESET_n) begin
    if (!PRESET_n)  q_instr <= '0;
    else if (ir_en) q_instr <= instr;
end

assign ir_en = (c_cycle==FETCH)? 1 : 0;
```

**동작 확인:** 같은 `LW`를 v1과 v2에서 실행했습니다. PC가 바뀌는 시점은 FETCH에서 WB로 옮겨졌고, 실행은 똑같이 7 cycle입니다.

![v1과 v2의 LW 실행 파형 비교](img/evidence/wave_v1_v2_ir.png)

**결과:** WNS −1.171 → **+0.227 ns**, 위반 206 → 0건. 새로 생긴 FETCH 경로(`PC → ROM → IR`)도 7.000 ns로 slack이 3.003 ns입니다.

> v2에서는 APB Requester의 요청 신호를 FF 출력으로 바꾸고 `JALR` 목적지도 저장된 `q_RD1`로 계산하도록 고쳤습니다. 따라서 WNS 개선 전체가 IR만의 효과는 아닙니다.

<details>
<summary>명령어 type별 <code>pc_en</code> 시점 확인 (12개 명령 실행)</summary>

PC를 바꾸는 시점을 옮겼으므로 모든 type에서 `pc_en`이 마지막 cycle에 한 번만 켜지는지 확인했습니다. store는 `PREADY`를 조건에 넣어 APB 응답 전에 PC가 바뀌지 않습니다.

| 명령어 type | 실행 명령 | `ir_en` | `pc_en` | 조건 | cycle |
|---|---|:---:|:---:|---|:---:|
| 연산 · 분기 · 점프 | ADD SUB ADDI LUI AUIPC BEQ BNE JAL JALR | FETCH | EXECUTE | `c_cycle==EXCUTE` | 3 |
| 저장 | SW | FETCH | MEM | `PREADY && c_cycle==MEM` | 6 |
| 읽기 | LW | FETCH | WB | `c_cycle==WB` | 7 |

![ADD, SW, LW의 pc_en 파형](img/evidence/wave_v2_pc_en.png)

분기와 점프는 EXECUTE에서 선택된 next PC가 저장됩니다.

| 명령 | 선택 조건 | next PC | PC 변화 |
|---|---|---|---|
| BEQ (taken) | `b_taken = 1` | PC + imm | `0x1C → 0x24` |
| BNE (not taken) | `b_taken = 0` | PC + 4 | `0x24 → 0x28` |
| AUIPC | - | PC + 4 | `0x28 → 0x2C` |
| JAL | `jal_src = 1` | PC + imm | `0x2C → 0x34` |
| JALR | `jal_src = 1` | rs1 + imm | `0x34 → 0x3C` |

![분기와 점프의 pc_en 파형](img/evidence/wave_v2_branch.png)

</details>

### 1-4. v2 원인: EXECUTE에서 만드는 `alu_src`

100 MHz는 만족했지만 여유가 0.227 ns뿐이라 다시 분석했습니다. 가장 느린 경로의 출발점이 PC에서 IR로 바뀌어 IR의 효과는 확인됐고, 이번에는 `alu_src`를 EXECUTE에서 decode하느라 ALU가 늦게 시작하는 것이 문제였습니다.

![v2 critical path 회로도](img/timing/v2_path_schematic.png)

![v2 critical path를 표시한 CPU 블록도](img/timing/v2_path_block.png)

| 구간 | ① `alu_src` decode | ② ALU 입력 MUX | ③ ALU 비교 | ④ 분기 판단 · PC MUX | 합계 |
|---|---:|---:|---:|---:|---:|
| 지연 (ns) | 1.763 | 1.252 | 2.044 | 4.678 | **9.737** |

ALU가 계산을 시작하기 전(① + ②)에 3.015 ns, 전체의 31 %를 씁니다. `alu_src`는 fan-out이 180이라 배선 하나에만 1.128 ns가 걸립니다.

### 1-5. v3 해결: ALU 제어 신호를 DECODE에서 FF에 저장

IR 값은 명령어가 끝날 때까지 바뀌지 않으므로 `alu_src` 1 bit와 `alu_control` 4 bit는 DECODE에서 미리 확정할 수 있습니다. 이 5 bit를 FF에 저장하고 EXECUTE에서는 FF 출력을 사용합니다.

![제어 신호 FF를 추가한 v3 CPU 구조](img/timing/v3_ctrl_ff_block.png)

```systemverilog
q_alu_src     <= alu_src;       // DECODE에서 계산한 값을 저장
q_alu_control <= alu_control;   // EXECUTE의 ALU와 입력 MUX가 사용
```

**동작 확인:** `SUB → SW`를 v2와 v3에서 실행해 EXECUTE의 `alu_result`와 cycle 수가 같은 것을 확인했습니다.

![v2와 v3의 ALU 제어 신호 파형 비교](img/evidence/wave_v2_v3_alu_src.png)

**결과:** FF 5개와 LUT 12개를 추가해 WNS +0.227 → **+1.023 ns**, 최대 주파수 102.3 → **111.4 MHz**

### 1-6. v3 확인: decode가 critical path에서 제거됨

![v3 critical path 회로도](img/timing/v3_path_schematic.png)

![v3 critical path를 표시한 CPU 블록도](img/timing/v3_path_block.png)

| 구간 | ① ALU 입력 MUX | ② ALU 비교 | ③ ALU 결과 선택 | ④ WB MUX | 합계 |
|---|---:|---:|---:|---:|---:|
| 지연 (ns) | 1.697 | 3.279 | 2.364 | 1.413 | **8.753** |

| Path 1 비교 | v2 | v3 |
|---|---:|---:|
| 출발 FF | IR | `q_imm` |
| ALU 입력 준비 시간 | 3.015 ns | **1.697 ns (−43.7 %)** |
| 최대 fan-out | 180 | 104 |
| Slack | +0.227 ns | **+1.023 ns** |

남은 병목은 ALU 연산 자체입니다. 더 줄이려면 ALU 결과에 FF를 넣어야 하고 명령어당 cycle 수가 늘어납니다. 100 MHz 기준으로는 1.023 ns의 여유가 있습니다.

### 1-7. 설계 판단

| 고민한 점 | 판단 | 이유 |
|---|---|---|
| multicycle path 제약으로 위반을 없앨 수 있지 않은가 | 사용하지 않음 | 제약은 STA의 판정 기준만 바꿈. 작은 비용으로 경로 자체를 나눌 수 있어 구조를 수정 |
| IR을 넣으면 cycle이 늘지 않는가 | 늘지 않음 | `EXEPC`를 없애 비워진 FETCH cycle에 ROM read를 배치 |
| `pc_en`, `write_en`도 FF에 저장하면 어떤가 | 제외 | `c_cycle`로 만드는 신호라 저장하면 1 cycle 늦어짐 |
| `wb_src`, `jal_src`도 FF에 저장하면 어떤가 | 제외 | 경로 끝쪽 MUX의 select라 효과가 작음 |

<details>
<summary>구간별 지연 계산 근거 (Vivado Data Path 원본)</summary>

구간 지연은 구간 끝의 누적 시간에서 앞 구간 끝의 누적 시간을 뺀 값입니다. 합계가 Vivado 값과 일치합니다. v2와 v3의 0.001 ns 차이는 반올림 때문입니다.

v1 (합계 10.697 ns)

![v1 구간별 지연 근거](img/evidence/v1_delay.png)

v2 (합계 9.737 ns, Vivado 9.736 ns)

![v2 구간별 지연 근거](img/evidence/v2_delay.png)

v3 (합계 8.753 ns, Vivado 8.752 ns)

![v3 구간별 지연 근거](img/evidence/v3_delay.png)

버전별 critical path의 cell 단위 지연

![버전별 critical path의 cell 단위 지연](img/evidence/critical_path_cells.png)

</details>

<details>
<summary>v2 · v3에서 가장 느린 경로 10개</summary>

v2: 10개 모두 IR에서 출발, fan-out 180

![v2 가장 느린 경로 10개](img/evidence/v2_worst10.png)

v3: 10개 모두 `q_imm`에서 출발

![v3 가장 느린 경로 10개](img/evidence/v3_worst10.png)

</details>

<details>
<summary>v1 · v2 · v3 Vivado Report 원본</summary>

v1 (WNS −1.171 ns)

![v1 Vivado Report](img/vivado/v1_report.png)

v2 (WNS +0.227 ns)

![v2 Vivado Report](img/vivado/v2_report.png)

v3 (WNS +1.023 ns)

![v3 Vivado Report](img/vivado/v3_report.png)

</details>

---

<a id="ts2"></a>

## 🔥 트러블슈팅 2: LUT 58 % 사용

### 2-1. 문제: 256 byte RAM에 LUT 1만 개

v1은 LUT 12,128개(20,800개 중 58.3 %)를 사용했고, 대부분이 RAM과 APB Requester에 몰려 있었습니다.

| v1 모듈 | LUT | FF |
|---|---:|---:|
| APB Requester | **8,200** | 215 |
| Data RAM (256 byte) | 2,192 | **2,048** |
| CPU | 961 | 265 |

### 2-2. 원인: `SW` 한 번에 주소 4개를 동시에 쓰는 구조

```systemverilog
// v1: 배열 1개에 write port 4개가 필요
data_ram[PADDR+3] <= PWDATA[31:24];
data_ram[PADDR+2] <= PWDATA[23:16];
data_ram[PADDR+1] <= PWDATA[15:8];
data_ram[PADDR]   <= PWDATA[7:0];
```

* Distributed RAM은 write port가 1개라 이 구조를 만들 수 없어, 256 byte 전체가 FF 2,048개로 합성됩니다.
* FF 배열을 비동기로 읽으려면 256 : 1 MUX가 4 byte만큼 필요합니다. 이 논리가 계층 보고서에서 Requester 쪽으로 집계되어 **Requester의 LUT가 8,200개로 보였습니다.** 원인은 Requester가 아니라 RAM이었습니다.

### 2-3. 해결: byte 단위 4 bank로 분할

연속된 4 byte는 항상 서로 다른 bank에 들어갑니다. 64 × 8 bit bank 4개로 나누면 `SW`에서도 bank마다 한 번만 쓰므로 LUTRAM으로 합성됩니다.

![RAM 4 bank 구조](img/timing/ram_bank.png)

```systemverilog
(* ram_style = "distributed" *) logic [7:0] data_mem [0:63];   // bank 1개, write port 1개

// 비정렬 주소: 시작 byte보다 앞쪽 bank는 다음 word를 접근
assign bank_daddr0 = daddr[7:2] + 6'(daddr[1:0] > 2'd0);
assign bank_daddr1 = daddr[7:2] + 6'(daddr[1:0] > 2'd1);
assign bank_daddr2 = daddr[7:2] + 6'(daddr[1:0] > 2'd2);
assign bank_daddr3 = daddr[7:2];
```

비정렬 접근도 v1처럼 동작하도록, 데이터는 `daddr[1:0]`만큼 회전시켜 각 bank에 연결했습니다.

**동작 확인:** 같은 `SW`를 실행한 결과 v1은 한 배열의 주소 4개를, v2는 bank마다 1개씩 쓰며 저장된 값은 같습니다.

![v1과 v2의 Data RAM write 파형 비교](img/evidence/wave_v1_v2_ram.png)

### 2-4. 원인 분리 실험: v1에서 RAM만 교체

v2에는 IR과 RAM 변경이 함께 들어가므로, 각각의 효과를 나누기 위해 v1에서 RAM만 바꿔 다시 구현했습니다.

| 구성 | LUT | Requester LUT | FF | WNS | 판정 |
|---|---:|---:|---:|---:|---|
| v1 | 12,128 | 8,200 | 2,867 | −1.171 ns | - |
| v1 + 4 bank RAM | **1,993** (−83.6 %) | **207** (−97.5 %) | **680** (−76.3 %) | −1.287 ns | 면적만 개선 |

* Requester 코드는 그대로인데 LUT가 8,200 → 207개로 줄어, 면적의 원인이 RAM이었음을 확인했습니다.
* 면적이 줄어도 타이밍은 여전히 위반입니다. 타이밍의 원인은 CPU 경로이므로 IR 추가가 따로 필요했습니다.
* WNS −1.171과 −1.287 ns의 차이는 배치 결과에 따라 달라질 수 있는 수준입니다.

**결과:** RAM + Requester LUT 10,392 → **311**, 전체 LUT 12,128 → **1,964** (v2)

---

<a id="ts3"></a>

## 🔥 트러블슈팅 3: 보드에서 FND 전체 소등, CPU 정지

### 3-1. 증상

* 스위치로 UART 모드에 들어가면 `PUSH`가 표시되어야 하는데 FND의 모든 자리가 꺼짐
* 스위치를 시계 모드로 되돌려도 복구되지 않고 리셋해야 다시 동작

### 3-2. 범위 좁히기: 회로가 아닌 ROM 내용의 문제

| 확인 항목 | 확인 결과 | 판단 |
|---|---|---|
| ROM 파일 읽기 | 합성 로그에 `read successfully` | 정상 |
| 타이밍 (당시 빌드) | setup 위반 0건 | 정상 |
| 핀 배치 (xdc) | `fnd_font`, `fnd_com`, `clk`, `rst` 모두 배치 | 정상 |
| ROM 크기 | 같은 C 코드의 `-O0` 결과는 807 word, 보드의 ROM은 **440 word** | **다른 옵션으로 생성** |
| ELF의 컴파일 기록 | `GNU C17 13.2.0 … -march=rv32i -g -O1` | **최적화 옵션 사용** |
| ELF 구성 | `.text` 1,448 byte + **`.rodata` 312 byte** | **ROM에 데이터 표 존재** |

C 코드에는 상수 배열도 문자열도 없으므로 `.rodata`는 컴파일러가 만든 것입니다.

### 3-3. 원인 1: `-O1`이 `if`문을 Jump Table로 변환

문자를 폰트로 바꾸는 `app_ASCII_Decoder`의 연속된 `if`문을 컴파일러가 Jump Table(78칸 × 4 byte = 312 byte)로 바꿔 ROM의 `0x5A8`부터 저장했습니다.

![-O0과 -O1의 기계어 비교](img/fnd/asm_compare.png)

### 3-4. 원인 2: ROM에 데이터 읽기 경로가 없음

이 SoC의 ROM은 명령어 전용이고 `lw`는 모두 APB로 나갑니다. ROM 주소를 담당하는 slave가 없어 `PREADY`가 오지 않습니다.

![ROM 주소로 나간 lw에 응답할 slave가 없는 버스 구조](img/fnd/bus_structure.png)

첫 글자 `'p'`를 변환할 때 정지하는 과정입니다.

1. 표 번호 계산: `'p'(0x70) − '-'(0x2D) = 0x43`
2. 읽을 주소 계산: `0x5A8 + 0x43 × 4 = 0x6B4` (ROM 영역)
3. `lw`가 APB로 전달되지만 `0x6B4`를 담당하는 slave가 없어 `PSELx = 000000`
4. `PREADY`를 올릴 slave가 없어 APB FSM이 ACCESS에, CPU가 MEM에 머무름

### 3-5. 재현: 보드와 같은 ROM으로 정지 지점 확인

보드에 넣은 440 word ROM을 그대로 시뮬레이션해 `PC = 0xEC`에서 멈추는 것을 확인했습니다. Verilator와 XSim의 결과가 같습니다.

![PC = 0xEC에서 멈춘 파형](img/fnd/wave_rom_hang.png)

| 신호 | 정지 시점 값 | 의미 |
|---|:---:|---|
| `pc` | `0x000000EC` | Jump Table을 읽는 `lw`에서 고정 |
| `PADDR` | `0x000006B4` | ROM 영역 주소 |
| `PSELx` | `000000` | 선택된 slave 없음 |
| `PENABLE` / `PREADY` | `1` / `0` | 응답을 계속 대기 |
| `CTR` | `0xFC` | 소프트웨어 폰트 화면으로 전환 완료 |
| `DDR_SW` | `0xFFFFFFFF` | 폰트를 쓰기 전 초기값, 모든 세그먼트 소등 |

이 값으로 증상이 모두 설명됩니다.

* **화면이 꺼진 이유:** 소프트웨어 폰트 화면으로 바꾼 직후, 폰트를 쓰기 전에 정지
* **스위치가 듣지 않은 이유:** CPU가 멈춰 스위치 값을 다시 읽지 못함

<details>
<summary>전체 파형과 RAM 정상 접근 비교</summary>

UART 모드 진입 직후 정지하고, 스위치를 되돌려도 복구되지 않습니다.

![UART 모드 진입 직후 CPU가 멈춘 전체 파형](img/fnd/wave_overall.png)

같은 구조에서 RAM 주소에 접근하면 `PREADY`가 바로 응답해 다음 명령어로 넘어갑니다.

![RAM 정상 접근 파형](img/fnd/wave_ram_ok.png)

</details>

### 3-6. 조치: 옵션별 비교 후 `-O0`으로 재생성

| 컴파일 옵션 | ROM 크기 | `.rodata` | UART 모드 |
|---|---:|---:|---|
| `-O1` | 440 word | 312 byte | 정지 |
| `-O1 -fno-jump-tables -fno-tree-switch-conversion` | 410 word | 없음 | 정상 |
| **`-O0` (채택)** | 807 word | 없음 | 정상 |

표 생성만 막아도 정상 동작하는 것으로 원인이 Jump Table임을 다시 확인했습니다. `-O0` 결과도 ROM 용량(1,024 word) 안에 들어가며, 현재 ROM은 여기에 시각 전송 기능을 더한 886 word입니다.

![조치 후 정상 동작 파형](img/fnd/wave_fixed.png)

### 3-7. 결과: 보드에서 `PUSH` → `empt` → `HELP` 표시

![보드의 FND에 PUSH, empt, HELP가 표시된 사진](img/fnd/board_result.jpg)

### 3-8. 개선: Jump Table만 금지해 ROM 48.9 % 절감 (시뮬레이션)

`-O0`은 정상 동작하지만 ROM을 많이 씁니다. 시각 전송 기능까지 넣은 현재 C 코드는 `-O0`에서 922 word로, ROM(1,024 word)의 90.0 %를 차지합니다. 문제는 최적화 전체가 아니라 Jump Table 하나이므로, `-O1`을 유지하면서 표 생성만 막는 방법을 다시 검증했습니다.

> 이 절의 수치는 현재 C 코드를 GCC 14.2.0으로 컴파일한 결과입니다. 앞 절(GCC 13.2.0, 시각 전송 기능 추가 전)과 코드 · 컴파일러가 달라 ROM 크기와 정지 주소가 다르지만 원인은 같습니다. 보드의 ROM(886 word)도 GCC 13.2.0의 `-O0` 결과입니다.

**① 문제:** `-O1`은 ROM을 501 word로 줄이지만 `PC = 0xC4`의 `lw`에서 멈춥니다. 읽으려는 `0x7A8`을 담당하는 slave가 없어 `PREADY`가 0에 머뭅니다.

![-O1 ROM이 PC = 0xC4에서 멈춘 파형](img/fnd/jt_wave_hang.png)

**② C 코드와 기계어 대조:** 멈춘 `lw`는 `app_ASCII_Decoder`의 `if`문 36개가 바뀐 명령어 9개 중 하나입니다. C 코드에는 없던 메모리 읽기가 생겼습니다.

![C 코드의 if문과 -O1 기계어 대조](img/fnd/jt_c_to_asm.png)

**③ 원인:** 비교 횟수를 줄이려고 만든 표가 상수 데이터라서 ROM에 저장되고, ROM은 APB에 연결되어 있지 않아 `lw`로 읽을 수 없습니다.

![if문이 Jump Table로 바뀌고 ROM에 저장되어 정지하는 과정](img/fnd/jt_cause.png)

**④ 해결:** `-fno-jump-tables`를 추가하면 `if`문이 분기 명령어로 처리되어 ROM을 데이터로 읽지 않습니다. 같은 자리에서 `DDR_SW`에 `PUSH` 폰트(`0x8CC19289`)가 저장되고 다음 명령어로 넘어갑니다.

```bash
riscv64-unknown-elf-gcc -march=rv32i -mabi=ilp32 -ffreestanding -O1 -fno-jump-tables ...
```

![-O1 -fno-jump-tables ROM의 정상 동작 파형](img/fnd/jt_wave_fixed.png)

**⑤ 옵션별 비교**

| 컴파일 옵션 | 명령어 (word) | ROM의 표 (byte) | ROM 합계 (word) | `PUSH` 표시 | 이유 |
|---|---:|---:|---:|:---:|---|
| `-O0` (현재 보드 옵션) | 922 | 없음 | 922 | 정상 | `if`문 순차 비교 |
| `-O1` | 423 | 312 | 501 | **정지** | `lw`로 Jump Table 읽기 |
| `-O2` | 480 | 78 | 500 | **정지** | `lbu`로 폰트 표 읽기 |
| `-O3` | 538 | 78 | 558 | 정상 | `'push'` 변환 결과를 컴파일할 때 미리 계산 |
| `-Os` | 322 | 78 | 342 | **정지** | `lbu`로 폰트 표 읽기 |
| **`-O1 -fno-jump-tables`** | **471** | 없음 | **471** (46.0 %) | 정상 | `if`문 순차 비교 |

* 정지 여부는 ROM 크기가 아니라 **ROM에 있는 표를 읽는지**로 갈립니다. 가장 작은 `-Os`도 멈춥니다.
* `-O3`는 `PUSH`만 정상입니다. 표가 ROM에 남아 있어 다른 문자를 실행 중에 변환하면 멈출 수 있으므로 해결책이 아닙니다.
* v3 RTL과 Vivado 시뮬레이션으로 확인했으며, **보드에는 아직 적용하지 않았습니다.** 시뮬레이션에서는 `delay` 인자만 줄였고 ROM 크기는 원본 C 코드 기준입니다.

### 3-9. 재발 방지와 배운 점

```bash
riscv64-unknown-elf-size -A rv32i_soc.elf | grep rodata   # 아무것도 나오지 않아야 정상
```

* 컴파일할 때마다 `.rodata`를 확인하고, `const` 배열과 큰따옴표 문자열은 사용하지 않습니다.
* C 코드가 맞아도 컴파일 옵션에 따라 메모리 접근 방식이 바뀌므로, 옵션도 하드웨어 구조에 맞춰 골라야 합니다.
* 응답할 slave가 없는 주소 하나로 시스템 전체가 멈출 수 있습니다. 에러 응답과 ROM 데이터 읽기 경로는 아직 RTL에 반영하지 않은 과제입니다.

> 보드의 정지 지점은 직접 측정한 값이 아니라 같은 ROM의 시뮬레이션으로 확인한 값입니다. 시뮬레이션에서는 시간을 줄이기 위해 delay, UART 속도, 4 kHz tick을 빠르게 설정했습니다.

---

## 🔧 FND 페리페럴 (담당 파트)

![APB_FND 상세 블록도](img/block/APB_FND_Block_Diagram_Detail_v2.png)

내부 시계, UART로 받은 문자, 소프트웨어가 직접 만든 폰트 중 하나를 골라 표시합니다. 시계는 어떤 화면을 표시하든 계속 동작합니다.

### 레지스터

| Offset | 이름 | 접근 | 설명 |
|:---:|---|:---:|---|
| `0x00` | DDR_UART | W | 표시할 ASCII 문자, 쓸 때마다 1글자 추가 |
| `0x04` | DDR_UART_STATUS | W | UART FIFO 상태 (`[2]` EMPTY) |
| `0x08` | CTR | W | 화면 선택, 자리별 점등, 전체 ON / OFF |
| `0x0C` | IDR | R | 현재 시각 또는 최근 문자 4개 |
| `0x10` | DDR_SW | W | 소프트웨어 폰트 4자리 |

| CTR 비트 | 이름 | 0 | 1 |
|:---:|---|---|---|
| `[0]` | `UART_SEL` | 시계 | UART 문자 |
| `[1]` | `WATCH_SEL` | 초 . 1/100초 | 시 . 분 |
| `[2]` | `DISPLAY_EN` | 전체 꺼짐 | 켜짐 |
| `[3]` | `SW_SEL` | `[0]`에 따라 선택 | `DDR_SW` 폰트 |
| `[7:4]` | `ANODE_SEL` | 해당 자리 꺼짐 | 해당 자리 켜짐 |

### 설계 포인트: write 1회에 문자 1회만 추가
`DDR_UART`는 쓰는 동작 자체가 문자를 추가하는 명령이라, 전송 한 번에 두 번 추가되거나 빠지면 안 됩니다.
FND는 ACCESS를 2 clk (wait state 1개)로 응답합니다. 첫 clk에 데이터를 저장하고 둘째 clk에만 `UART_EN`이 나오므로, 확정된 문자가 정확히 한 번 추가됩니다.

![FND APB 프로토콜 파형](img/fnd/wave_protocol.png)

### C 펌웨어
레지스터를 구조체로 묶어 HAL 함수로 접근하고, 애플리케이션(`app_uart_fnd`)은 HAL만 호출하도록 계층을 나눴습니다. 스위치 값을 `CTR`에 그대로 넘겨 스위치로 표시 모드를 바꿉니다.

![app_uart_fnd 전체 흐름](img/fnd/app_flow.png)

---

## 🧪 FND · SoC 통합 검증 (담당 파트)

FND 단품이 아니라 `RV32I_TOP` 전체를 실행하고, TB는 스위치(`gpi`)와 UART(`rx`)만 구동합니다. `force`는 쓰지 않습니다.

![Testbench 구성](img/fnd/tb_structure.png)

### 데이터 흐름: SW0 ON → UART 수신 `H` → FND 출력
읽은 값이 다음 write 값으로 이어지는 전송 7회의 주소 · 데이터 · ACCESS 길이를 자동으로 판정합니다.

![GPI · UART · FND 동작 흐름 파형](img/fnd/wave_flow.png)

| 검사 항목 | 기대값의 근거 | 결과 |
|---|---|:---:|
| APB 규칙 (SVA 5개, 매 clk) | AMBA 3 APB 규격 | 위반 0 |
| 전송 7회의 주소 · 데이터 · ACCESS clk 수 | 주소 맵, C 코드 접근 순서, FND 동작 사양 | 7 / 7 |
| `fnd_com` · `fnd_font` · 4자리 `HELP` 표시 | Basys-3 Reference Manual | 3 / 3 |
| 문자 추가 횟수 (1글자 → 1회, 4글자 → 4회) | FND 동작 사양 | 2 / 2 |
| **합계** | | **12 / 12 PASS** |

### 테스트벤치 신뢰성 확인
RTL 복사본에 오류를 1종씩 넣고 같은 TB로 실행해, 4종 모두 FAIL로 검출되는 것을 확인했습니다.

| 주입한 오류 | PASS / FAIL | 검출 내용 |
|---|:---:|---|
| `UART_EN`에서 `FND_READY` 조건 제거 | 8 / 4 | 문자가 2회 추가됨 |
| `PREADY = 1`에서 `PWDATA`를 0으로 변경 | 0 / 13 | APB 유지 규칙 위반 |
| FND의 wait state 제거 | 4 / 8 | ACCESS 1 clk, 문자 추가 0회 |
| `H` 폰트 `0x89` → `0x88` | 10 / 2 | `fnd_font` 불일치 |

실제 C 코드 ROM을 실행한 시험(`tb_SOC_UART_FND`)에서도 시계 → `PUSH` → `empt` → `1234` 수신 → 시계 복귀까지 정상 동작했습니다.
로그: [`tb_FND_FLOW_xsim.log`](sim/tb_FND_FLOW_xsim.log) · [`tb_SOC_UART_FND_verilator.log`](sim/tb_SOC_UART_FND_verilator.log)

---

## ✅ 팀 검증 결과 (팀원 담당)

| 대상 | 담당 | 결과 |
|---|---|---|
| CPU · APB · RAM | 곽지균 | RV32I 37종 + NOP **8,840 / 8,840 PASS**, functional coverage 10,487 / 10,487 bin |
| GPO · GPI · GPIO | 신동호 | GPO, GPI 각 256 / 256 PASS, 보드 LED 동작 |
| UART | 서은랑 | `7` `A` `a` `!` 송수신 값 일치, 보드 PC 송수신 일치 |

> CPU · APB · RAM 결과는 **별도의 검증용 RTL 기준이며 이 폴더의 v3 결과가 아닙니다.** v3는 CPU와 RAM 구조가 달라 ISA 전체 회귀 검증이 남아 있습니다.

---

## 🔭 한계와 개선 방향

| 한계 | 개선 방향 |
|---|---|
| 정의되지 않은 opcode를 검출하지 않아 다음 명령어로 진행하거나 MEM에서 정지 | Control Unit에 illegal opcode 검출 추가, APB 요청 차단 |
| 할당되지 않은 주소에 접근하면 `PREADY` 무한 대기 | `PSLVERR` 응답 또는 timeout 추가 |
| ROM을 데이터로 읽을 수 없어 `const` 배열 · Jump Table 사용 불가 | ROM 데이터 읽기 경로 추가 |
| RAM이 APB에 연결되어 load 7 · store 6 cycle 소요 | RAM을 CPU에 직접 연결, APB는 주변장치 전용 |
| 시계 화면에서는 수신 문자를 읽지 않아 32 byte 초과분 유실 | 수신 interrupt와 overrun flag 추가 |
| ISA 전체 검증이 검증용 RTL에 한정 | v3 대상 회귀 검증 수행 |

---

## ▶️ 시뮬레이션 실행

**C 코드 ROM 전체 실행 (Verilator 5.x)**

```bash
cd sim
verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style \
  --top-module tb_SOC_UART_FND -f filelist.f tb_SOC_UART_FND.sv
./obj_dir/Vtb_SOC_UART_FND
```

`INSTRUCTION_MEM`의 ROM 경로 경고가 한 번 나오지만, TB가 `../rtl/rv32i_instr.rom`을 다시 읽으므로 결과에는 영향이 없습니다.

**전송 흐름 자동 판정 (`tb_FND_FLOW`, Vivado XSim 2020.2)**

XSim은 enum 포트에 `logic` 신호를 연결하면 오류를 내므로, 실행 전에 `rtl/RV32I_CPU.sv`의 선언 1줄을 바꿔야 합니다. 비트 폭과 동작은 같습니다.

```systemverilog
logic [3:0]q_alu_control;   // 원본
alu_op_t q_alu_control;     // XSim 실행용
```

---

## 📂 폴더 구조

```text
06_RV32I_APB_SoC/
├── rtl/                  # 최종 RTL (v3)
│   ├── RV32I_TOP.sv      # 최상위
│   ├── RV32I_CPU.sv      # Multi-Cycle CPU (IR · ALU 제어 신호 FF)
│   ├── APB_REQUESTER.sv  # APB FSM, 주소 디코더, 읽기 MUX
│   ├── APB_RAM.sv        # Slave 0 (4 bank)
│   ├── GPO.sv · GPI.sv · APB_GPIO/
│   ├── APB_FND.sv        # Slave 4 (담당)
│   ├── watch_datapath.v  # FND 시계 카운터
│   ├── APB_UART/         # Slave 5
│   └── rv32i_instr.rom   # sw/rv32i_soc.elf의 기계어
├── sw/                   # C 펌웨어와 ELF
├── sim/                  # FND · SoC 통합 TB, 파형 설정, 로그
├── xdc/                  # Basys-3 핀 배치
├── demo/                 # 보드 시연 영상
├── img/
│   ├── block/ · fnd/     # 블록도, FND 파형과 보드 사진
│   ├── timing/ · vivado/ # critical path, 버전별 구조, Vivado Report
│   └── evidence/         # 구간별 지연 근거, 버전별 비교 파형
└── 발표자료/             # 발표 PDF, CPU · FND 트러블슈팅 리포트
```
