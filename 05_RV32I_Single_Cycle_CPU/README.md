# RV32I Single-Cycle CPU 설계 · 경계값 검증 · 합성 분석

## 📅 프로젝트 정보
* **진행 기간**: 2026.12.08 ~ 12.14 (개인)
* **설계 대상**: 32-bit RISC-V (`RV32I`) Single-Cycle 프로세서 (기본 정수 명령어 40개 중 37개 구현)
* **기술 스택**: `SystemVerilog` `RISC-V (RV32I)` `riscv64-unknown-elf-gcc` `Synopsys VCS` `Verdi` `Vivado 2020.2 (Basys-3 / XC7A35T)`
* **검증 스펙 문서**: [RV32I_CPU_Verification_Spec.xlsx](docs/RV32I_CPU_Verification_Spec.xlsx)
* **발표 자료**: [5조_정안성_RV32I_SINGLE_CPU_최종.pdf](발표자료/5조_정안성_RV32I_SINGLE_CPU_최종.pdf)

---

## 📝 개요
* **설계 목표**: RV32I 기본 정수 명령어 집합(40개 중 시스템·동기화 명령 `FENCE · ECALL · EBREAK` 제외 **37개**)을 **1 cycle에 1명령 실행(`CPI = 1`)**하는 32-bit Single-Cycle CPU를 SystemVerilog RTL로 설계
* **검증 구성**:
  1. **타입별 경계값 시뮬레이션 (`type_test.c`, Total 9 Case)**: 값이 ±1만 달라져도 부호·확장·주소 성질이 바뀌는 경계 지점을 선정해 자체 Lockstep 자동 비교 테스트벤치(`tb_RV32I_TOP.sv`)와 Verdi 파형으로 전 타입 검증 (**`PASS = 453, FAIL = 0`**)
  2. **실제 C 프로그램 전체 동작 검증 (`func.c`)**: `main` · `bubble_sort` · `swap`으로 구성된 22줄 C 코드를 `riscv64-unknown-elf-gcc -march=rv32i -mabi=ilp32 -O0`로 컴파일해 **449 cycle** 전 구간을 매 명령 `register · memory · PC` 자동 비교(**`FAIL = 0`**) 및 Verdi 파형으로 `ra · sp · s0` 스택 프레임 이동과 배열 정렬 완료 확인
* **FPGA 합성 분석**: Vivado 2020.2(`Basys-3 / XC7A35T`) 실합성을 통해 **합성 이슈 5건** 도출 및 개선 정량 측정 — Data Memory를 **8-bit × 64-byte bank 4개**로 분리 시 전체 LUT **11,492 → 936 (-92%)** 절감, RISC-V 표준 `imm` 비트 배치의 MUX 입력 및 LUT 절감 효과(**후보 98 → 70, LUT 43 → 38, -12%**) 실측 검증

---

## 🏗️ 하드웨어 사양 및 전체 데이터패스

![RV32I Single-Cycle 전체 블록도](img/rv32i_full_datapath.gif)

### 색상별 6개 데이터패스 및 MUX 제어 경로
모든 명령어가 하나의 Datapath를 공유하며, Control Unit이 `opcode · funct3 · funct7`을 디코딩해 MUX 선택 신호로 실행 경로를 결정. (`PC`, `Register File`, `Data Memory` 쓰기만 `clk` 상승 에지 동기, 나머지 전체 조합 회로 구성으로 `CPI = 1` 달성)

| # | 데이터패스 구분 | 신호 흐름 | 역할 |
|:-:|---|---|---|
| **①** | **명령어 인출 · 분배** | `PC → Instruction Memory → instr` | `Control Unit`, `Register File`, `imm_Extend`로 명령어 필드 분배 |
| **②** | **연산 (Execute)** | `RD1`, `(RD2 / imm) → ALU → alu_result` | 산술 · 논리 · Shift · 비교(`b_taken`) 및 메모리 주소 계산 |
| **③** | **메모리 접근 (Memory)** | `alu_result → daddr`, `RD2 → dwdata` | Load 시 `drdata` 읽기, Store 시 `dwdata` 1/2/4 byte 쓰기 |
| **④** | **Write-back** | 5개 후보 중 1개 → `WD → rd` | `alu_result · drdata · imm · PC+imm · PC+4` 선택 후 레지스터 기록 |
| **⑤** | **다음 PC 결정** | `PC + 4` / 목적지 주소 → `PC` | 순차 실행(`PC + 4`), 분기(`PC + imm`), 점프(`JAL`, `JALR`) 경로 선택 |
| **⑥** | **제어 신호** | `opcode · funct3 · funct7 → Control` | MUX 선택(`alu_src · wb_src · jalr · jal · branch`), 쓰기 Enable(`write_en · dwe`) 생성 |

| MUX 위치 | 선택 신호 | 선택 값 매핑 |
|---|---|---|
| **ALU 입력 B** | `alu_src` | `0`: `RD2` · `1`: `imm` |
| **Write-back (`WD`)** | `wb_src` | `0`: `alu_result` · `1`: `drdata` · `2`: `imm` (`LUI`) · `3`: `PC + imm` (`AUIPC`) · `4`: `PC + 4` (`JAL/JALR`) |
| **점프 목적지 주소** | `jalr_src` | `0`: `PC + imm` · `1`: `(rs1 + imm) & ~1` |
| **다음 PC 선택** | `pc_src` (`jal \| (branch & b_taken)`) | `0`: `PC + 4` · `1`: 목적지 주소 |

### 하드웨어 주요 사양
| 항목 | 사양 |
|---|---|
| **지원 ISA** | `RV32I` 기본 정수 명령어 37 / 40개 (`R 10 · I 9 · IL 5 · S 3 · B 6 · J/JL 2 · U 2`) |
| **아키텍처** | Single-Cycle · Harvard 구조 (`CPI = 1`), 32-bit Little-Endian |
| **Harvard 구조 채택 근거** | `LW · SW` 실행 시 명령어 인출과 데이터 접근 동시 수행(충돌 방지 및 `CPI = 1` 유지), 읽기 전용 ROM과 쓰기 RAM 독립 합성 최적화 |
| **Register File** | 32-bit × 32개 (읽기 2 port · 쓰기 1 port, `x0 = 0` 하드와이어드 고정) |
| **PC** | 비동기 reset → `0x0000_0000`, 갱신 경로: `PC + 4` / `PC + imm` / `(rs1 + imm) & ~1` |
| **Instruction Memory** | ROM 201 word (`804 byte`, Combinational read) |
| **Data Memory** | RAM `256 byte` (`1 · 2 · 4 byte` Load/Store, Combinational read / `clk` 상승 에지 쓰기) |
| **미구현 범위** | `FENCE · ECALL · EBREAK`, CSR, Interrupt, Misalign 예외 검사 |

### 지원 ISA (Instruction Set Architecture)
`ISA (Instruction Set Architecture)`는 소프트웨어(컴파일러·어셈블리)와 하드웨어(CPU RTL) 사이의 명령어 규격 인터페이스를 의미. 본 설계는 RISC-V 32-bit 기본 정수 규격인 `RV32I` 40개 명령어 중 시스템·동기화 명령 3개를 제외한 **37개 명령어** 구현.

| 타입 | 개수 | 구현 명령어 | 핵심 제어 경로 |
|---|:-:|---|---|
| **R** | 10 | `ADD SUB SLL SLT SLTU XOR SRL SRA OR AND` | `alu_src=0`, `alu_control={f7[5],f3}`, `wb_src=0`, `write_en=1` |
| **I** | 9 | `ADDI SLTI SLTIU XORI ORI ANDI SLLI SRLI SRAI` | `alu_src=1` (12-bit `imm` 부호 확장), `wb_src=0`, `write_en=1` |
| **IL** | 5 | `LB LH LW LBU LHU` | ALU 주소 계산(`rs1 + imm`), `wb_src=1` (`drdata` 부호/0 확장) |
| **S** | 3 | `SB SH SW` | `dwe=1`, `write_en=0`, `mem_control` 기반 1/2/4 byte 쓰기 |
| **B** | 6 | `BEQ BNE BLT BGE BLTU BGEU` | `branch=1`, ALU 비교 결과(`b_taken`) 기반 `PC + imm` 분기 |
| **J · JL** | 2 | `JAL JALR` | `wb_src=4` (`PC + 4` 저장), `JALR`은 최하위 비트 마스킹(`& ~1`) |
| **U** | 2 | `LUI AUIPC` | `wb_src=2` (`imm << 12`), `wb_src=3` (`PC + (imm << 12)`) |

---

## 🧪 C Code 시뮬레이션 시나리오 및 검증

### 1. 자동 비교 테스트벤치 구조 (`tb_RV32I_TOP.sv`)

![자동 비교 테스트벤치 구조도](img/tb_architecture.png)

`type_test.c`와 `func.c` 모두 동일한 자가 검증(Self-Checking) Lockstep 테스트벤치([`sim/tb_RV32I_TOP.sv`](sim/tb_RV32I_TOP.sv)) 환경에서 Synopsys VCS 및 Verdi로 검증 수행.

* **클럭 · 리셋 및 초기 상태 정책**:
  * `10 ns` 주기 클럭(`always #5 clk = ~clk`) 구동, 2 cycle 비동기 리셋 후 `negedge clk`에서 리셋 해제해 첫 `posedge clk`에 `inst_rom[0]`이 정확히 1회 실행되도록 타이밍 정렬
  * DUT와 Reference Model(`ref_reg[0:31]`, `ref_mem[0:255]`) 모두 초기 상태를 미초기화(`'x`)로 동일 설정(`x0`만 `0` 고정) → 프로그램이 초기화하지 않은 레지스터·메모리를 읽을 경우 `WARN`으로 즉시 검출
* **독립 Reference Model (Golden Model)**:
  * `ref_alu()`: `R · I` 타입 산술·논리·시프트·부호/무부호 비교 기대값 산출
  * `ref_load()`: DUT의 캐스팅 방식에 의존하지 않고 바이트 직접 슬라이싱·비트 복사(`{{24{b0[7]}}, b0}` 등)로 부호/0 확장 독립 구현
  * `disasm()`: 패키지 열거형과 무관하게 `opcode` 원시 비트를 직접 해석해 사이클별 어셈블리 로그 출력
* **Cycle-by-Cycle Lockstep 비교 흐름 (`negedge → posedge → next negedge`)**:
  1. **`negedge T` (실행 전 캡처)**: 현재 `DUT.pc`, `DUT.instr` 캡처 후 명령어 타입별 기대값(`exp_val`, `exp_pc`) 사전 계산
  2. **`posedge T` (DUT 실행)**: Single-Cycle Datapath가 1 cycle 내 `PC · Register File · Data Memory` 갱신
  3. **`negedge T+1` (자동 비교 및 `report()`)**:
     * 일반 연산/Load/U-Type: `DUT.pc === pc_now + 4` 및 `register[rd] === exp_val` 비교 후 `ref_reg[rd]` 갱신
     * Store(`S`): `data_mem[addr +: st_size] === exp_val` 비교 후 `ref_mem` 갱신
     * Branch(`B`): 분기 조건(`b_tk`)에 따른 `DUT.pc === (taken ? pc+imm : pc+4)` 비교
     * Jump(`JAL / JALR`): 점프 목적지 `DUT.pc === exp_pc` 및 복귀 주소 `register[rd] === pc_now + 4` 동시 비교
     * 최종 `PASS / FAIL / SKIP` 집계, `dump_regs()` 출력 및 Verdi 파형(`novas.fsdb`) 저장

---

### 2. 타입별 경계값 검증 (Total 9 Case, `type_test.c`)

#### 경계값 선정 원칙
임의의 무작위 입력 대신 **값이 ±1만 달라져도 부호 비트(Sign Bit), 확장 방식(Sign vs Zero Extension), 비트 폭 절단, 메모리 끝 주소, 명령어 정렬(`bit 0`) 성질이 전환되는 경계 지점** 선정 → 최소 케이스로 RTL 구현 결함(`$signed` 누락, 12/20-bit 확장 오류, 인접 바이트 침범, 홀수 PC 점프 오류 등) 집중 검출.

#### 사전 초기화 (`XX → 선적재`) 매핑표 (`type_test.dump`)
`register_file`은 별도 reset 없이 시뮬레이션 시작 시 `x1~x31 = XX`(`x0 = 0` 고정) 상태이므로, `main(0x28~0x64)` · `next(0x100~0x10C)` 초반에 `x0` 기준 명령으로 입력 레지스터와 데이터 메모리 패턴 사전 적재.

| 대상 레지스터 · 메모리 | PC (hex) | 초기 적재 명령어 (`type_test.dump`) | 적재 결과 (`XX → 값`) | 사용 타입 |
|---|---|---|---|---|
| `a4 (x14)` · `min` | `0x28` | `lui a4, 0x80000` | `0x80000000` (signed 최솟값) | `R · I · B` |
| `a3 (x13)` · `max` | `0x2C` | `addi a3, a4, -1` | `0x7FFFFFFF` (signed 최댓값) | `R · B` |
| `a2 (x12)` · `one` | `0x30` | `addi a2, x0, 1` (`li`) | `0x00000001` (`1`) | `R` |
| `a1 (x11)` · `n` | `0x34` | `addi a1, x0, 31` (`li`) | `0x0000001F` (`31`, `shamt` 끝) | `R` |
| `a0 (x10)` · `s0 (x8)` | `0x38 – 0x3C` | `addi a0, x0, 0` / `addi s0, x0, 0` | `0x00000000` (`zero` · RAM 시작) | `I · IL · S · B` |
| `s4 (x20)` · `w` | `0x40` | `addi s4, x0, -1` (`li`) | `0xFFFFFFFF` (`-1`) | `S · B` |
| `s5 (x21)` · `s6 (x22)` | `0x44 – 0x48` | `lui s5, 0x10` / `addi s6, x0, 256` | `0x00010000` (`h`) · `0x00000100` (`b`) | `S` |
| `M[0] · M[16] · M[252]` | `0x4C – 0x64` | `lui + addi + sw` (`a5 → 0 / 16 / 252`) | `AA×4` · `7F 80 00 80` · `00×4` | `S · IL` |
| `s1 (x9)` · `s2 (x18)` | `0x100 – 0x10C` | `auipc + addi` (`-244 / -251`, `next`) | `0x00C` (`even`) · `0x00D` (`odd`) | `JALR` |

#### 테스트 코드 제어 근거표 (`type_test.c`, `-march=rv32i -O1`)
| 제어 기법 | 구현 방식 (`type_test.c`) | 적용 목적 및 근거 |
|---|---|---|
| **레지스터 고정 (`REG`)** | `register int max __asm__("a3")` 등 ABI 레지스터 지정 | 타입 구간 내 불필요한 스택 spill(`lw/sw`) 차단 및 Verdi 파형 추적 가독성 확보 |
| **최적화 차단 (`HIDE / KEEP`)** | `__asm__ volatile("" : "+r"(x))` / `("" : : "r"(x))` | `-O1` 컴파일 시 컴파일러의 상수 폴딩(사전 계산) 및 미사용 연산 삭제 방지 |
| **메모리 순서 고정 (`SYNC`)** | `__asm__ volatile("" : : : "memory")` | `S · IL` 메모리 접근 명령어의 컴파일러 재배치·병합 차단 |
| **섹션 배치 (`CODE`)** | `__attribute__((section(".rom_end"), noipa))` | `last(0x320)` · `first(0x008)` · `leaf(0x00C)`를 ROM 양 끝과 지정 주소에 배치 |
| **인라인 매크로 (`AUIPC`)** | `__asm__ volatile("auipc %0, " #imm : "=r"(p))` | 일반 C 문법만으로 `AUIPC` 단독 생성 불가 → 인라인 어셈블리로 경계값 직접 생성 |
| **마지막 명령 1회 반복** | 각 타입 구간 마지막 테스트 문장 1회 추가 실행 | `posedge` 이후 레지스터·메모리에 반영된 Write-back 결과까지 동일 구간 파형 내 확인 |
| **최대 점프 거리 대체** | ROM 양 끝(`0x008 ↔ 0x320`) 및 음수 offset(`-792`) | `B(±4 KiB)` · `JAL(±1 MiB)` 이론 최대 거리는 ROM 용량(804 B) 제약으로 불가 → ROM 양 끝 최장 전/후방 점프로 대체 검증 |

#### 전체 9개 경계 기준 총괄표
| Case | 타입 | 핵심 검증 기준 | 선정 경계값 (hex) | 경계 선정 근거 | 검출 대상 RTL 결함 |
|:-:|---|---|---|---|---|
| **1** | **R** | Signed 부호 · Shift 끝 | `7FFFFFFF ↔ 80000000`, `1F(31)` | 양수 최댓값+1 = 음수 최솟값, `shamt` 5-bit 끝 | `ADD/SUB` 오버플로우, `SRA` 부호 채움, `SLT/SLTU` `$signed` 비교 |
| **2** | **I** | 12-bit `imm` 부호 · Shift | `7FF ↔ 800`, `31` | `imm[11]` 부호 비트 경계(0 → 1), `imm[10]` 산술/논리 구분 | 12-bit 부호 확장, `SRAI` vs `SRLI` 분기 |
| **3** | **IL** | 읽기 크기 · 부호/0 확장 | `7F ↔ 80`, `8000`, RAM `FC` | byte bit 7 · half bit 15 부호 경계, 256 B 마지막 word | `LB/LH` 부호 확장 vs `LBU/LHU` 0 확장, 끝 주소 읽기 |
| **4** | **S** | 쓰기 크기 초과 · RAM 양 끝 | `100`, `10000`, RAM `00 · FC` | 8-bit / 16-bit 초과 첫 값, RAM 시작·끝 주소 | 상위 비트 미절단, 인접 byte 침범(`AA` 훼손 여부) |
| **5** | **B** | Signed/Unsigned · 같음 판정 | `80000000 ↔ 7FFFFFFF`, `FFFFFFFF`, `0` | 동일 2값의 부호 해석 반전, 0과 전 비트 일치/불일치 | `BGE` vs `BGEU` 분기 방향, `BEQ/BNE` 및 음수 offset 분기 |
| **6** | **JAL** | ROM 양 끝 최장 점프 · `x0` | ROM `008 ↔ 320`, `rd=x0` | 201 word ROM 끝 주소 전방(`+592`)·후방(`-792`) 점프 | `imm_j` 비트 조립·부호 확장, `ra` 저장 및 `x0` 쓰기 보호 |
| **7** | **JALR** | 주소 bit 0 마스킹 · `ret` | `00C ↔ 00D`, `rd=x0` | 명령어 주소는 홀수 불가(`bit 0 = 1` 입력) | `(rs1 + imm) & ~1` 마스킹 및 `ret(jalr x0, 0(ra))` 복귀 |
| **8** | **LUI** | 20-bit `imm` 양 끝 · 조합 | `00001`, `7FFFF ↔ 80000`, `FFFFF`, `6FFFF123` | 0 아닌 최솟값, bit 31 경계, 20-bit 끝, 32-bit 상수 조합 | 상위 20-bit 배치, 하위 12-bit 0 채움, `LUI + ADDI` 연계 |
| **9** | **AUIPC** | PC 기준 20-bit 가산 경계 | `00000`, `7FFFF`, `80000`, `FFFFF` | 0 가산, 양수 끝, 음수 시작, `-1`(`-0x1000`) 랩어라운드 | `PC + (imm << 12)` 전용 Adder 연산 정확도 |

* **자동 비교 테스트벤치 실행 결과** ([`sim/type_test_sim.log`](sim/type_test_sim.log)): **`PASS = 453, FAIL = 0, SKIP = 7`** (`***** ALL TESTS PASSED *****`)

---

#### Case 1. R-Type (`ADD · SUB · SRA · SLT · SLTU`)
부호가 전환되는 `0x7FFFFFFF ↔ 0x80000000` 경계 및 최대 시프트(`31`)에서 ALU 연산·비교 결과 기대값 일치 확인.

| # | 경계값 및 선정 근거 | 어셈블리 (`asm`) | 시뮬레이션 결과 (`a5 / x15`) |
|:-:|---|---|---|
| ① | 양수 최댓값 + 1 (`1`만 더해도 부호 bit `0 → 1`) | `add a5, a3, a2` (`x13 + x12`) | `0x80000000` (음수 최솟값 전환) |
| ② | 음수 최솟값 - 1 (`1`만 빼도 부호 bit `1 → 0`) | `sub a5, a4, a2` (`x14 - x12`) | `0x7FFFFFFF` (양수 최댓값 전환) |
| ③ | Shift 최댓값 `31` (`shamt` 5-bit 끝 `0x1F`) | `sra a5, a4, a1` (`x14 >>> x11`) | `0xFFFFFFFF` (부호 bit 32개 유지) |
| ④ | `0x80000000`의 Signed vs Unsigned 이중 해석 | `slt a5, a4, a3` / `sltu a5, a4, a3` | `slt → 0x1` / `sltu → 0x0` |

![Case 1: R-Type 경계값 Verdi 파형](img/wave_01_r_type.png)

#### Case 2. I-Type (`ADDI · SRAI · SRLI`)
12-bit `imm` 양 끝(`0x7FF` / `0x800`)에서의 부호 확장 전환 및 `imm[10]` 비트에 따른 산술/논리 우측 시프트 분기 확인.

| # | 경계값 및 선정 근거 | 어셈블리 (`asm`) | 시뮬레이션 결과 (`a5 / x15`) |
|:-:|---|---|---|
| ① | `imm` 최댓값 `0x7FF` (`imm[11] = 0` 마지막 값) | `addi a5, a0, 2047` | `0x000007FF` (상위 20-bit = `0`) |
| ② | `imm` 최솟값 `0x800` (`imm[11] = 1` 첫 음수 값) | `addi a5, a0, -2048` | `0xFFFFF800` (부호 확장: 상위 20-bit = `1`) |
| ③ | Shift `31` 산술 vs 논리 (`imm[10]`만 상이: `0x41F` vs `0x01F`) | `srai a5, a4, 31` / `srli a5, a4, 31` | `srai → 0xFFFFFFFF` / `srli → 0x00000001` |

![Case 2: I-Type 경계값 Verdi 파형](img/wave_02_i_type.png)

#### Case 3. IL-Type — Load (`LB · LBU · LH · LHU · LW`)
부호 비트가 `1`이 되는 `0x80`(byte)과 `0x8000`(half)에서 부호 확장(`LB · LH`)과 0 확장(`LBU · LHU`) 결과 차이 및 RAM 끝 word 읽기 확인. (`M[16..19] = 7F 80 00 80`, `M[252..255] = FF×4`)

| # | 경계값 및 선정 근거 | 어셈블리 (`asm`) | 시뮬레이션 결과 (`a5 / x15`) |
|:-:|---|---|---|
| ① | Byte `0x7F` (`bit 7 = 0` 마지막 양수 값) | `lb a5, 16(s0)` (`M[16]`) | `0x0000007F` (상위 24-bit = `0`) |
| ② | Byte `0x80` (`bit 7 = 1` 첫 음수 경계) | `lb a5, 17(s0)` / `lbu a5, 17(s0)` | `lb → 0xFFFFFF80` / `lbu → 0x00000080` |
| ③ | Half `0x8000` (`bit 15 = 1` 첫 음수 경계) | `lh a5, 18(s0)` / `lhu a5, 18(s0)` | `lh → 0xFFFF8000` / `lhu → 0x00008000` |
| ④ | RAM 마지막 word `252` (`256 B` 끝: `252~255`) | `lw a5, 252(s0)` (`M[252..255]`) | `0xFFFFFFFF` (4 byte 전체 정상 읽기) |

![Case 3: IL-Type 경계값 Verdi 파형](img/wave_03_il_type.png)

#### Case 4. S-Type — Store (`SW · SH · SB`)
저장 폭을 1 초과한 값(`0x10000`, `0x100`) 입력 시 상위 비트 절단 및 인접 바이트(`0xAA`) 비침범, RAM 양 끝 주소(`0`, `252`) 저장 확인.

| # | 경계값 및 선정 근거 | 어셈블리 (`asm`) | 시뮬레이션 결과 (`data_mem`) |
|:-:|---|---|---|
| ① | RAM 마지막 word `252` (`0xFC ~ 0xFF`) | `sw s4, 252(s0)` (`x20 = 0xFFFFFFFF`) | `M[252..255] = FF FF FF FF` |
| ② | Half 최댓값 + 1 (`0x10000`, 16-bit 초과 첫 값) | `sh s5, 2(s0)` (`x21[15:0]`) | `M[2..3] = 00 00` (`bit 16` 절단) |
| ③ | Byte 최댓값 + 1 (`0x100`, 8-bit 초과 첫 값, 첫 주소 `0`) | `sb s6, 0(s0)` (`x22[7:0]`) | `M[0] = 00`만 변경, 인접 `M[1] = AA` 보존 |

![Case 4: S-Type 경계값 Verdi 파형](img/wave_04_s_type.png)

#### Case 5. B-Type — Branch (`BGE · BGEU · BNE · BEQ`)
동일 피연산자(`0x80000000`, `0x7FFFFFFF`)에 대한 Signed/Unsigned 분기 방향 반전 및 양·음수 오프셋 분기 확인.

| # | 경계값 및 선정 근거 | 어셈블리 (`asm`) | 시뮬레이션 결과 (`PC`) |
|:-:|---|---|---|
| ① | Signed 양 끝값 비교 (`0x80000000 < 0x7FFFFFFF`) | `bge a4, a3, +0x10` (`PC 0xC0`) | `Not Taken → PC = 0xC4` (`PC + 4`) |
| ② | Unsigned 동일 값 비교 (`0x80000000 > 0x7FFFFFFF`) | `bgeu a4, a3, +0x8` (`PC 0xC4`) | `Taken → PC = 0xCC` (전방 분기) |
| ③ | 모든 비트 불일치 (`0xFFFFFFFF ≠ 0`, 음수 offset) | `bne s4, zero, -0x4` (`PC 0xCC`) | `Taken → PC = 0xC8` (후방 분기) |
| ④ | 모든 비트 일치 (`0 == 0`, 32-bit 전원 일치) | `beq a0, zero, +0x8` (`PC 0xC8`) | `Taken → PC = 0xD0` (`END` 이동) |

![Case 5: B-Type 경계값 Verdi 파형](img/wave_05_b_type.png)

#### Case 6. J-Type — `JAL`
ROM 마지막 word(`0x320`)까지 전방 점프 후 다시 앞쪽(`0x008`)으로 음수 offset 후방 점프 및 `rd = x0` 레지스터 보호 확인.

| # | 경계값 및 선정 근거 | 어셈블리 (`asm`) | 시뮬레이션 결과 (`PC`, `ra`) |
|:-:|---|---|---|
| ① | ROM 마지막 word `0x320` (201 word 끝 전방 점프) | `jal ra, +592` (`PC 208 / 0xD0`) | `PC = 800 (0x320)`, `ra = 212 (0xD4)` 저장 |
| ② | ROM 끝 → 앞쪽 `0x008` (`imm` 부호 bit = `1`, 최장 후방 점프) | `jal x0, -792` (`PC 800 / 0x320`) | `PC = 8 (0x008)`, `imm = -792` 정확 반영 |
| ③ | `rd = x0` 점프 (`x0` 쓰기 무시 · 기존 `ra` 유지 확인) | `jal x0, +232` (`PC 8 / 0x008`) | `PC = 240 (0x0F0)`, `ra = 212 (0xD4)` 유지 |

![Case 6: JAL 경계값 Verdi 파형](img/wave_06_jal_type.png)

#### Case 7. JL-Type — `JALR`
함수 포인터에 홀수 주소(`0x00D`) 전달 시 최하위 비트 마스킹(`& ~1`)으로 `0x00C` 정상 점프 및 `ret` 복귀 확인.

| # | 경계값 및 선정 근거 | 어셈블리 (`asm`) | 시뮬레이션 결과 (`PC`, `ra`) |
|:-:|---|---|---|
| ① | 짝수 주소 `0x00C` (`s1/x9 = 12`, `bit 0 = 0`) | `jalr ra, 0(s1)` (`PC 272 / 0x110`) | `PC = 12 (0x00C)`, `ra = 276 (0x114)` 저장 |
| ② | 홀수 주소 `0x00D` (`s2/x18 = 13`, `bit 0 = 1` 비정렬) | `jalr ra, 0(s2)` (`PC 276 / 0x114`) | `13 & ~1 = 12 (0x00C)` 점프, `ra = 280 (0x118)` |
| ③ | `rd = x0` (`ret` 복귀, `PC + 4` 미저장) | `jalr x0, 0(ra)` (`PC 12`, 2회) | `PC = 276 (0x114) → 280 (0x118)` 복귀 |

![Case 7: JALR 경계값 Verdi 파형](img/wave_07_jalr_type.png)

#### Case 8. U-Type — `LUI`
상위 20-bit `imm` 경계값(`0x00001`, `0x7FFFF`, `0x80000`, `0xFFFFF`)의 하위 12-bit 0 채움 및 `LUI + ADDI` 32-bit 상수 조합 확인.

| # | 경계값 및 선정 근거 | 어셈블리 (`asm`) | 시뮬레이션 결과 (`a5 / x15`) |
|:-:|---|---|---|
| ① | `imm = 0x00001` (0이 아닌 최솟값) | `lui a5, 0x00001` | `0x00001000` (하위 12-bit = `0`) |
| ② | `imm = 0x7FFFF` (`bit 31 = 0` 마지막 값) | `lui a5, 0x7FFFF` | `0x7FFFF000` |
| ③ | `imm = 0x80000` (`bit 31 = 1` 첫 값) | `lui a5, 0x80000` | `0x80000000` |
| ④ | `imm = 0xFFFFF` (20-bit 최댓값) | `lui a5, 0xFFFFF` | `0xFFFFF000` (하위 12-bit = `0`) |
| ⑤ | 32-bit 상수 `0x6FFFF123` (하위 12-bit 비영 조합) | `lui a5, 0x6FFFF` + `addi a5, a5, 0x123` | `0x6FFFF000 → 0x6FFFF123` 완성 |

![Case 8: LUI 경계값 Verdi 파형](img/wave_08_lui_type.png)

#### Case 9. U-Type — `AUIPC`
20-bit `imm` 양 끝 및 부호 경계에서 전용 가산기의 `PC + (imm << 12)` 연산 일치 확인. (C 단독 생성 불가로 인라인 `AUIPC` 매크로 사용)

| # | 경계값 및 선정 근거 | 어셈블리 (`asm`) | 시뮬레이션 결과 (`a5 / x15`) |
|:-:|---|---|---|
| ① | `imm = 0x00000` (가산값 없는 최솟값) | `auipc a5, 0x00000` (`PC 0x130`) | `0x00000130` (`PC` 그대로 저장) |
| ② | `imm = 0x7FFFF` (가장 큰 양수, `bit 31 = 0`) | `auipc a5, 0x7FFFF` (`PC 0x134`) | `0x7FFFF134` (`0x134 + 0x7FFFF000`) |
| ③ | `imm = 0x80000` (가장 작은 음수, `bit 31 = 1`) | `auipc a5, 0x80000` (`PC 0x138`) | `0x80000138` (`0x138 + 0x80000000`) |
| ④ | `imm = 0xFFFFF` (전 비트 `1`, `-0x1000` 랩어라운드) | `auipc a5, 0xFFFFF` (`PC 0x13C`) | `0xFFFFF13C` (`0x13C - 0x1000`) |

![Case 9: AUIPC 경계값 Verdi 파형](img/wave_09_auipc_type.png)

---

### 3. 실제 C 프로그램 동작 검증 (`func.c`)

#### 개요 및 검증 목적
* **개요**: `main()` · `bubble_sort()` · `swap()` 3개 함수(22줄)로 구성된 배열 내림차순 정렬(`{5, 3, 1, 2, 4} → {5, 4, 3, 2, 1}`) 및 32-bit 상수(`0x12345678`) 저장 C 프로그램
* **검증 목적**:
  * 개별 명령어 경계값 테스트(`type_test.c`)를 넘어, 실제 RISC-V GCC 컴파일러가 생성한 기계어(ROM `0x00 ~ 0x1a8`, **107 word / 428 byte**)가 단일 사이클 데이터패스 위에서 정상 실행되는지 종단간(End-to-End) 검증
  * 함수 중첩 호출(`main → bubble_sort → swap`)에 따른 **Stack Frame 생성·해제(`sp`, `s0`), 복귀 주소 백업/복원(`ra`, `jal`, `ret`), Call-by-Pointer 간접 메모리 접근, 이중 `for` 조건 분기, 32-bit 상수 조합(`LUI + ADDI`) 및 Little-Endian 저장** 동작 통합 확인
* **컴파일 옵션**: `riscv64-unknown-elf-gcc -march=rv32i -mabi=ilp32 -O0` (`M · C` 확장 제외 순수 기본 정수 명령어만 생성, `-O0`로 최적화 비활성화해 C 문장·어셈블리·스택 프레임(`s0`) 변화를 1:1 추적)

#### C 소스 코드 ([`sw/func/func.c`](sw/func/func.c))
```c
int bubble_sort(int *arr, int num);
void swap(int *a, int *b);

void main(void) {
    int data[6] = {5, 3, 1, 2, 4};  // 요소당 4 byte (M[212..232])
    int lui = 0;                    // M[236]

    bubble_sort(data, 5);           // 배열 시작 주소(Call by Pointer) + 크기 전달
    lui = 0x12345678;               // LUI + ADDI 32-bit 상수 조합 및 Little-Endian 저장
    while (1);                      // 종료 후 PC 고정
}

int bubble_sort(int *arr, int num) {
    for (int j = 0; j < num - 1; j++) {
        for (int i = 0; i < (num - 1 - j); i++) {
            if (arr[i] < arr[i + 1]) {
                swap(&arr[i], &arr[i + 1]);
            }
        }
    }
    return 0;
}

void swap(int *a, int *b) {
    int temp;
    temp = *a;
    *a   = *b;
    *b   = temp;
}
```

#### 컴파일된 RV32I 어셈블리어 ([`sw/func/func.dump`](sw/func/func.dump))
```asm
; === Startup & main (0x00 ~ 0x74, Stack Frame: M[208..255], 48 B) ===
000: 10000113   li    sp, 256              ; Stack Pointer 초기화 (RAM 끝 256)
004: fd010113   addi  sp, sp, -48          ; main Stack Frame 48 B 확보
008: 02112623   sw    ra, 44(sp)           ; ra 백업 (M[252])
00c: 02812423   sw    s0, 40(sp)           ; s0 백업 (M[248])
010: 03010413   addi  s0, sp, 48           ; Frame Pointer s0 = 256
014~028:        sw    zero, -44..-24(s0)   ; data[0..5] = 0 초기화 (M[212..232])
02c~050:        li    a5, {5,3,1,2,4}      ; data[0..4] = {5, 3, 1, 2, 4} 저장
                sw    a5, -44..-28(s0)
054: fe042623   sw    zero, -20(s0)        ; lui = 0 초기화 (M[236])
058: fd440793   addi  a5, s0, -44          ; a5 = &data[0] (212)
05c: 00500593   li    a1, 5                ; 인자2: num = 5
060: 00078513   mv    a0, a5               ; 인자1: arr = &data[0]
064: 014000ef   jal   78 <bubble_sort>     ; bubble_sort 호출 (ra = 0x68 저장)
068: 123457b7   lui   a5, 0x12345          ; 상위 20-bit 적재 (0x12345000)
06c: 67878793   addi  a5, a5, 1656         ; 하위 12-bit 가산 → 0x12345678
070: fef42623   sw    a5, -20(s0)          ; lui 저장 (M[236..239] = 78 56 34 12)
074: 0000006f   j     74 <main+0x70>       ; while(1) 무한 루프

; === bubble_sort (0x78 ~ 0x154, Stack Frame: M[160..207], 48 B) ===
078~08c:        addi  sp, sp, -48          ; Frame 확보, ra·s0 백업, a0(arr)·a1(num) 저장
090~094:        sw    zero, -20(s0); j 130 ; j = 0 → 바깥 루프 조건 검사(0x130)
098~09c:        sw    zero, -24(s0); j 10c ; i = 0 → 안쪽 루프 조건 검사(0x10c)
0a0~0cc:        lw/slli/add/lw ...         ; arr[i](a4) · arr[i+1](a5) 로드
                bge   a4, a5, 100          ; arr[i] >= arr[i+1]이면 swap 생략 → i++
0d0~0fc:        ...; mv a0/a1; jal 158     ; &arr[i], &arr[i+1] 전달 후 swap 호출
100~120:        i++; blt i, num-1-j, a0    ; 안쪽 루프 갱신 및 조건 분기
124~13c:        j++; blt j, num-1, 98      ; 바깥 루프 갱신 및 조건 분기
140~154:        li a5, 0; mv a0, a5        ; return 0, ra·s0 복원, sp += 48, ret(jalr)

; === swap (0x158 ~ 0x1a8, Stack Frame: M[112..159], 48 B) ===
158~16c:        addi  sp, sp, -48          ; Frame 확보, ra·s0 백업, 포인터 a·b 저장
170~178:        lw a5, -36(s0); lw a5, 0(a5); sw a5, -20(s0)  ; temp = *a
17c~188:        lw a5, -40(s0); lw a4, 0(a5); lw a5, -36(s0); sw a4, 0(a5) ; *a = *b
18c~194:        lw a5, -40(s0); lw a4, -20(s0); sw a4, 0(a5)  ; *b = temp
198~1a8:        nop; lw ra/s0; addi sp, sp, 48; ret           ; Frame 해제 및 복귀
```

#### 함수별 메모리 배치 및 검증 포인트
| 함수 | ROM 주소 | Stack Frame | 동작 및 검증 포인트 |
|---|---|---|---|
| `main` | `0x00 – 0x74` | `M[208..255]` (`48 B`) | `data[6] = {5,3,1,2,4}` · `lui = 0` 초기화, `bubble_sort` 호출, 복귀 후 `lui = 0x12345678` 저장(`LUI+ADDI`), `while(1)` |
| `bubble_sort` | `0x78 – 0x154` | `M[160..207]` (`48 B`) | 이중 `for` 루프(`j: 0→3`, `i: 0→3-j`) 비교 10회, `arr[i] < arr[i+1]`인 4회만 `swap` 호출 |
| `swap` | `0x158 – 0x1a8` | `M[112..159]` (`48 B`) | `a0 · a1` 포인터 주소로 `main` frame의 `data[i] · data[i+1]` 직접 교환, `ra · s0` 복원 후 `ret(jalr)` 복귀 |

![func.c 전체 실행 파형 (REGISTER · MAIN STACK, 0 ~ 4620 ns)](img/func_c_full_waveform.png)

* **자동 비교 결과**: 총 **449 cycle** (`while(1)` 진입 전까지, `CPI = 1`), 매 명령 `register · memory · PC` 자동 비교 **`FAIL = 0`** ([`sim/func_sim.log`](sim/func_sim.log))
* **파형 검증 결과**:
  * `sp(x2)` · `s0(x8)`가 `main(208/256) → bubble_sort(160/208) → swap(112/160, 4회) → main 복귀(208/256)`로 이동하며 최대 Stack `144 B`(`48 B × 3`) 사용 확인
  * `MAIN STACK`의 4회 교환(`{5,3,1,2,4} → {5,3,2,4,1} → {5,3,4,2,1} → {5,4,3,2,1}`) 및 최종 `lui = 0x12345678`의 Little-Endian 저장(`M[236..239] = 78 56 34 12`) 일치 확인

---

## 🛠️ Vivado 합성 결과 및 트러블슈팅 (`Basys-3 / XC7A35T`)

시뮬레이션 통과 RTL을 Vivado 2020.2(`Basys-3 / XC7A35T`)로 실합성해 자원 점유·타이밍 병목을 진단하고, SoC 확장 전 해결해야 할 **합성 이슈 5건** 도출 및 개선 효과 정량 측정.

### 실제 Vivado Post-Synthesis 결과 캡처 (`100 MHz` 제약 기준)

**1) 계층별 자원 사용량 테이블 (`Utilization - Hierarchy`)**
![Vivado 계층별 LUT 및 FF 자원 사용량 테이블](img/vivado_util_hierarchy.png)

* 전체 **Slice LUTs `10,896 / 20,800` (52%)**, **Slice Registers `2,080 / 41,600` (5%)** (`Data Memory 2,048 FF + PC 32 FF`), **F7 Muxes `308`**, **F8 Muxes `27`**
* 기본 계층 최적화 시 Data Memory 쓰기 선택 회로 일부가 `U_RV32I_CPU`(LUT `8,001`)로 집계되며, 계층 유지(`keep_hierarchy`) 합성 시 모듈별 LUT는 **`DATA_MEMORY 10,669` · `RV32I_CPU 765` · `INSTRUCTION_MEM 58`** (총 `11,492 LUT`)

**2) Post-Synthesis 자원 사용률 그래프 (`Estimated Utilization`)**
![Vivado Post-Synthesis 자원 사용률 그래프](img/vivado_util_graph.png)

**3) Timing Summary (`100 MHz` / 주기 `10 ns` 제약)**
![Vivado 100 MHz 타이밍 리포트 (WNS -7.071 ns)](img/vivado_timing_summary.png)

* **Setup**: `WNS = -7.071 ns`, `TNS = -7946.729 ns`, Failing Endpoints `2,144 / 4,768` → 100 MHz 동작 불가, 최소 필요 주기 약 **`17.1 ns` (≈ 58 MHz)**
* **Hold / Pulse Width**: `WHS = +0.296 ns` (위반 0건), `WPWS = +3.750 ns` (위반 0건)

### 합성 트러블슈팅 5건 및 개선 효과
| # | 문제 현상 | 근본 원인 | 해결 방안 | 측정 결과 |
|:-:|---|---|---|---|
| **01** | 합성 중단 (`string type not supported`) | 시뮬레이션 전용 `string`, `$value$plusargs` 포함 | `` `ifndef SYNTHESIS ``로 시뮬레이션 코드 분리 | 합성 정상 진행 |
| **02** | ROM 초기값 누락 (`CPU LUT 1개`) | ROM 배열이 `union` 타입이라 Vivado가 `$readmemh` 무시 | `logic [31:0]` 배열로 선언 후 읽기 이후 디코딩 | LUT ROM **58개** 정상 합성 |
| **03** | Data Memory FF 분해 (**LUT `10,669` + FF `2,048`**) | `SW` 1회에 비정렬 주소 4곳(`daddr ~ daddr+3`) 동시 쓰기 (`RAM has multiple writes`) | **8-bit × 64-byte bank 4개**로 분리 (정렬 주소 지원) | Data RAM **LUT `113`, FF `0`** / 전체 LUT **`11,492 → 936 (-92%)`** |
| **04** | TOP 단독 합성 시 회로 삭제 (`LUT 0, FF 0`) | TOP 모듈에 외부 출력 포트 부재(미사용 회로로 최적화 제거) | SoC 단계에서 Bus + GPIO · UART 출력 포트 연결 | 출력 연결 후 합성 정상 완료 |
| **05** | 100 MHz 타이밍 미달 (`WNS -7.071 ns`) | `LW`가 1 cycle 내 `ROM → ALU → RAM → Reg` 전 경로 통과 | 50 MHz 클럭 하향 또는 **Pipeline 구조 전환** | Bank 분리 후에도 `14.2 ns` → **Pipeline 전환 필요** |

### 부록 실험: RISC-V `imm` 비트 배치의 MUX 입력 및 LUT 절감 실측 검증
RISC-V 규격이 `B · J` 타입의 `imm` 비트를 순차 배치하지 않고 흩어 배치한 설계 의도를 Vivado 2020.2(`XC7A35T`) 단독 합성으로 정량 비교. (공통 조건: `rs1 · rs2 · rd · 부호 bit[31]` 위치 동일, 대조군: `B/J` 타입의 `imm`을 상위부터 순차 배치)

| `imm` 비트 구간 | 비트 수 | RISC-V 배치 내 추출 위치 | RISC-V 후보 수 | 순차 배치 후보 수 |
|---|:-:|---|:-:|:-:|
| `[31]` | 1 | `[31]` 고정 | `1` | `1` |
| `[30:20]` | 11 | `[31]`, `U`는 `[30:20]` | `2` | `2` |
| `[19:12]` | 8 | `[31]`, `U · J`는 `[19:12]` | **`2`** | `3` |
| `[11]` | 1 | `[31]`, `B[7]`, `J[20]`, `U`는 `0` | `4` | `4` |
| `[10:5]` | 6 | `[30:25]`, `U`는 `0` | **`2`** | `4` |
| `[4:1]` | 4 | `[24:21]`, `S · B[11:8]`, `U`는 `0` | **`3`** | `5` |
| `[0]` | 1 | `I[20]`, `S[7]`, 나머지 `0` | `3` | `3` |
| **합계 (32-bit)** | **32** | **비트별 후보 수 × 비트 수 총합** | **`70` (-28.6%)** | **`98`** |

![Data Memory 4-Bank 최적화 및 RISC-V imm 비트 배치 LUT 비교](img/lut_optimization_chart.png)

* **결론**: `opcode` 제어 로직은 동일하나, 각 `imm` 비트에 연결되는 MUX 입력 후보 총합이 **98개 → 70개(-28.6%)**로 축소되며 `imm` 생성기 단독 실합성에서도 **`43 LUT → 38 LUT (-11.6%)`** 절감 확인

---

## 💡 고찰 및 향후 과제

| 항목 | 현재 분석 결과 | 향후 개선 방향 |
|---|---|---|
| **메모리 접근 비중** | `func.c` 449 cycle 중 **55%**가 메모리 접근(`Load 180 + Store 66`) — `-O0`로 지역 변수를 매번 Stack에 읽기/쓰기 | `-O1 / -O2` 컴파일 최적화 적용으로 레지스터 활용 극대화 및 메모리 트래픽 축소 |
| **동작 주파수 한계** | `LW` Critical Path로 `WNS -7.071 ns`(bank 분리 후에도 `14.2 ns`) 발생해 100 MHz 불가, BRAM은 동기 읽기만 지원 | **5-stage Pipeline** 전환(BRAM 적용 · Data/Control Hazard 처리 · 100 MHz 달성) |
| **예외 · 안전성** | Misalign 주소 접근 및 Stack Overflow(RAM `256 B` 중 최대 `144 B` 사용) 검출 로직 부재 | 주소 정렬 위반 및 스택 경계 초과 검출 Exception Flag 추가 |
| **명령어 커버리지** | 두 C 프로그램이 구현 37개 명령어 중 26개만 실행(11개 미실행) | `AND · OR · XOR · SLL · SRL · BLTU` 등 미실행 11개 전용 테스트 케이스 보강 |

---

## 📁 디렉토리 구조

```text
05_RV32I_Single_Cycle_CPU/
├── README.md
├── docs/
│   └── RV32I_CPU_Verification_Spec.xlsx   # 명령어별 제어 신호 · 검증 스펙표
├── 발표자료/
│   └── 5조_정안성_RV32I_SINGLE_CPU_최종.pdf  # 최종 발표 자료 (PDF)
├── img/
│   ├── rv32i_full_datapath.gif            # RV32I Single-Cycle 전체 블록도 (6개 색상별 경로)
│   ├── tb_architecture.png                # 자가 검증 Lockstep 테스트벤치 구조도
│   ├── wave_01_r_type.png                 # Case 1: R-Type 경계값 Verdi 파형
│   ├── wave_02_i_type.png                 # Case 2: I-Type 경계값 Verdi 파형
│   ├── wave_03_il_type.png                # Case 3: IL-Type 경계값 Verdi 파형
│   ├── wave_04_s_type.png                 # Case 4: S-Type 경계값 Verdi 파형
│   ├── wave_05_b_type.png                 # Case 5: B-Type 경계값 Verdi 파형
│   ├── wave_06_jal_type.png               # Case 6: J-Type (JAL) 경계값 Verdi 파형
│   ├── wave_07_jalr_type.png              # Case 7: JL-Type (JALR) 경계값 Verdi 파형
│   ├── wave_08_lui_type.png               # Case 8: U-Type (LUI) 경계값 Verdi 파형
│   ├── wave_09_auipc_type.png             # Case 9: U-Type (AUIPC) 경계값 Verdi 파형
│   ├── func_c_full_waveform.png           # func.c 전체 실행 파형 (ra/sp/s0 + MAIN STACK)
│   ├── vivado_util_hierarchy.png          # Vivado 계층별 LUT · FF · MUX 자원 사용량 캡처
│   ├── vivado_util_graph.png              # Vivado Post-Synthesis 자원 사용률 그래프 캡처
│   ├── vivado_timing_summary.png          # Vivado 100 MHz 타이밍 리포트 캡처 (WNS -7.071 ns)
│   └── lut_optimization_chart.png         # Data RAM 4-Bank 및 RISC-V imm LUT 절감 비교 차트
├── rtl/
│   ├── RV32I_TOP.sv                       # Top 모듈 (CPU + Instruction ROM + Data RAM)
│   ├── RV32I_CPU.sv                       # Control Unit · RegFile · ImmGen · ALU · PC
│   ├── INSTRUCTION_MEM.sv                 # Instruction ROM (201 word)
│   ├── DATA_MEMORY.sv                     # Data RAM (256 byte, 1/2/4B Load/Store)
│   ├── rv32i_pkg.sv                       # opcode · funct3 · ALU/MEM 제어 열거형 패키지
│   └── filelist.f                         # VCS 컴파일 파일 리스트
├── sim/
│   ├── tb_RV32I_TOP.sv                    # 매 명령 register · memory · PC 자동 비교 TB
│   ├── func_sim.log                       # func.c 449 cycle 자동 비교 시뮬레이션 로그 (FAIL 0)
│   └── type_test_sim.log                  # 타입별 경계값(Total 9 Case) 시뮬레이션 로그 (PASS 453, FAIL 0)
└── sw/
    ├── func/                              # bubble_sort + swap + lui 검증용 C 코드 · 덤프 · ROM
    │   ├── func.c
    │   ├── func.dump
    │   └── rv32i_inst.rom
    └── type_test/                         # 타입별 경계값(Total 9 Case) 테스트 C 코드 · 빌드 스크립트
        ├── type_test.c
        ├── type_test.dump
        ├── type_test.rom
        ├── start.S
        ├── link.ld
        └── build.sh
```
