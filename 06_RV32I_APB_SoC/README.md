# RV32I Multi-Cycle CPU 기반 APB SoC 설계 · 타이밍/면적 개선

## 📅 프로젝트 정보
* **진행 기간**: 2026.12.23 ~ 2026.12.29 (4인 팀)
* **설계 대상**: RV32I Multi-Cycle CPU에 RAM · GPO · GPI · GPIO · FND · UART를 APB로 연결하고 C 펌웨어로 구동하는 SoC
* **담당**: FND 페리페럴 (`APB_FND`) RTL · C 펌웨어 · SoC 통합 검증, CPU 타이밍 · 면적 개선 (v1 → v3), 트러블슈팅
* **기술 스택**: `SystemVerilog` `AMBA 3 APB` `RISC-V (RV32I)` `C` `riscv64-unknown-elf-gcc` `Vivado 2020.2` `XSim` `SVA` `Basys-3 (XC7A35T)`
* **발표 자료**: [5조_RV32I_APB_1229.pdf](발표자료/5조_RV32I_APB_1229.pdf) (담당 부분: 40 ~ 55쪽, 부록 57 ~ 63쪽 · 85 ~ 92쪽)

| WNS (100 MHz) | 최대 주파수 | LUT | FF | SoC 통합 시험 |
|:---:|:---:|:---:|:---:|:---:|
| −1.171 → **+1.023 ns** | 89.5 → **111.4 MHz** | 12,128 → **1,976** (−83.7 %) | 2,867 → **651** (−77.3 %) | **12 / 12 PASS** |

---

## 📝 개요
앞서 만든 [Single-Cycle CPU](../05_RV32I_Single_Cycle_CPU/README.md)에 이어, 팀에서 Multi-Cycle CPU와 APB 버스로 SoC를 구성하고 Basys-3 보드에서 C 코드로 동작시킨 프로젝트입니다.
스위치로 화면을 고르면 FND에 시계 또는 PC에서 보낸 UART 문자가 표시되고, 현재 시각과 받은 문자는 PC 터미널로 다시 전송됩니다.

저는 FND 페리페럴의 RTL과 이를 구동하는 C 펌웨어를 만들었고, 통합 뒤 100 MHz를 만족하지 못하던 CPU의 critical path를 분석해 타이밍과 면적을 개선했습니다.

### 🎬 보드 시연 (1분)

[![보드 시연 영상](demo/demo_poster.png)]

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

<details>
<summary>CPU · APB Requester 상세 블록도 (v3)</summary>

![RV32I_CPU 상세 블록도](img/block/RV32I_CPU_Block_Diagram_Detail.png)

![APB_REQUESTER 상세 블록도](img/block/APB_REQUESTER_Block_Diagram_Detail.png)

</details>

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

## 🔥 트러블슈팅 1: 100 MHz 타이밍 위반과 LUT 58 % 사용

![v1, v2, v3 결과 비교](img/timing/result_chart.png)

| 항목 | v1 | v2 | v3 | v1 → v3 |
|---|---:|---:|---:|---:|
| WNS | −1.171 ns | +0.227 ns | **+1.023 ns** | +2.194 ns |
| 위반 endpoint | 206 | 0 | 0 | 모두 해소 |
| Critical path | 10.697 ns | 9.736 ns | **8.752 ns** | −18.2 % |
| 최대 주파수 | 89.5 MHz | 102.3 MHz | **111.4 MHz** | +24.4 % |
| LUT | 12,128 | 1,964 | **1,976** | −83.7 % |
| FF | 2,867 | 646 | **651** | −77.3 % |

측정 조건: Vivado 2020.2, post-implementation, clock 주기 10 ns. 최대 주파수는 `1 / (10 ns − WNS)`로 환산한 STA 기준값입니다. 명령어당 cycle 수는 세 버전이 모두 같습니다.

### 1) v1 → v2: ROM 출력에 IR 추가
* **원인**: ROM 출력에 register가 없어 `PC → ROM → decode → ALU → WB MUX → Register File`이 한 cycle에 이어짐. 가장 느린 경로 10개가 모두 PC에서 출발해, 특정 경로가 아닌 구조의 문제로 판단

![v1 critical path](img/timing/v1_path_schematic.png)

* **해결**: ROM 출력에 32 bit IR을 두고 FETCH에서 명령어 저장. FETCH cycle을 ROM read에 쓰므로 cycle 수는 늘지 않음

```systemverilog
always_ff @(posedge PCLK, negedge PRESET_n) begin
    if (!PRESET_n)  q_instr <= '0;
    else if (ir_en) q_instr <= instr;      // ir_en = (c_cycle == FETCH)
end
```

* **결과**: WNS −1.171 → +0.227 ns. v2에서는 APB Requester의 요청 신호도 FF 출력으로 바꿨으므로 개선 전체가 IR만의 효과는 아님

### 2) v2 → v3: ALU 제어 신호를 FF에 저장
* **원인**: `alu_src`를 EXECUTE에서 decode하느라 ALU가 늦게 시작 (decode + 입력 MUX 3.015 ns, 전체의 31 %, fan-out 180)
* **해결**: IR 값은 명령어가 끝날 때까지 바뀌지 않으므로, `alu_src` 1 bit와 `alu_control` 4 bit를 DECODE에서 미리 계산해 저장

![v3 CPU 구조](img/timing/v3_ctrl_ff_block.png)

* **결과**: FF 5개, LUT 12개 추가로 WNS +0.227 → +1.023 ns. ALU 입력 준비 시간 3.015 → 1.697 ns (−43.7 %)

### 3) 면적: Data RAM을 4 bank로 분할 (v2)
* **원인**: `SW` 한 번에 주소 4개를 동시에 쓰는 구조라 distributed RAM으로 만들 수 없고, 256 byte가 FF 2,048개와 큰 MUX로 합성됨
* **해결**: 연속된 4 byte는 항상 서로 다른 bank에 들어가므로, 64 × 8 bit bank 4개로 나눠 bank마다 한 번만 쓰도록 변경

![RAM 4 bank 구조](img/timing/ram_bank.png)

* **원인 분리 실험**: v1에서 RAM만 교체해 타이밍과 면적의 원인이 서로 다름을 확인

| 구성 | LUT | FF | WNS | 판정 |
|---|---:|---:|---:|---|
| v1 | 12,128 | 2,867 | −1.171 ns | - |
| v1 + 4 bank RAM | 1,993 | 680 | −1.287 ns | 면적만 개선, 타이밍은 여전히 위반 |

<details>
<summary>v2 · v3 critical path 회로도와 Vivado Report 원본</summary>

v2 critical path

![v2 critical path](img/timing/v2_path_schematic.png)

v3 critical path

![v3 critical path](img/timing/v3_path_schematic.png)

v1 Report (WNS −1.171 ns)

![v1 Vivado Report](img/vivado/v1_report.png)

v2 Report (WNS +0.227 ns)

![v2 Vivado Report](img/vivado/v2_report.png)

v3 Report (WNS +1.023 ns)

![v3 Vivado Report](img/vivado/v3_report.png)

</details>

---

## 🔥 트러블슈팅 2: 보드에서 FND 전체 소등, CPU 정지

회로와 C 코드는 정상이었고, 컴파일 옵션 `-O1`이 SoC 구조와 맞지 않은 문제였습니다.

1. **`-O1`이 점프 표 생성**: 문자를 폰트로 바꾸는 연속된 `if`문을 컴파일러가 점프 표(`.rodata`, 312 byte)로 변환해 ROM에 저장
2. **ROM에는 데이터 읽기 경로가 없음**: CPU가 표를 `lw`로 읽으면 APB로 나가는데, ROM 주소를 담당하는 slave가 없어 `PREADY`가 오지 않고 무한 대기

![ROM 주소로 나간 lw에 응답할 slave가 없는 버스 구조](img/fnd/bus_structure.png)

![PC = 0xEC에서 멈춘 파형](img/fnd/wave_rom_hang.png)

| 컴파일 옵션 | ROM 크기 | `.rodata` | UART 모드 |
|---|---:|---:|---|
| `-O1` | 440 word | 312 byte | 정지 |
| `-O1 -fno-jump-tables -fno-tree-switch-conversion` | 410 word | 없음 | 정상 |
| **`-O0` (채택)** | 807 word | 없음 | 정상 |

현재 ROM은 `-O0` 빌드에 시각 전송 기능을 더한 886 word입니다. 재발 방지를 위해 컴파일할 때마다 `size -A`로 `.rodata`가 없는지 확인합니다.

![보드의 FND에 PUSH, empt, HELP가 표시된 사진](img/fnd/board_result.jpg)

<details>
<summary><code>-O0</code>과 <code>-O1</code>의 기계어 비교, 조치 후 파형</summary>

![-O0과 -O1의 기계어 비교](img/fnd/asm_compare.png)

![조치 후 정상 동작 파형](img/fnd/wave_fixed.png)

</details>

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
| 할당되지 않은 주소에 접근하면 `PREADY` 무한 대기 | `PSLVERR` 응답 또는 timeout 추가 |
| ROM을 데이터로 읽을 수 없어 `const` 배열 · 점프 표 사용 불가 | ROM 데이터 읽기 경로 추가 |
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
└── 발표자료/
```
