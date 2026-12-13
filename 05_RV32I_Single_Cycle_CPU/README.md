# RV32I Single-Cycle CPU 설계 · 경계값 검증 · 합성 분석

## 📅 프로젝트 정보
* **진행 기간**: 2026.12 (개인)
* **설계 대상**: 32-bit RISC-V (`RV32I`) Single-Cycle 프로세서 (기본 명령 40개 중 37개 구현)
* **기술 스택**: `SystemVerilog` `RISC-V (RV32I)` `riscv64-unknown-elf-gcc` `Synopsys VCS` `Verdi` `Vivado 2020.2 (Basys-3 / XC7A35T)`
* **검증 스펙 문서**: [RV32I_CPU_Verification_Spec.xlsx](docs/RV32I_CPU_Verification_Spec.xlsx)

---

## 📝 개요
RV32I 기본 명령어 집합(40개 중 시스템·동기화 명령 `FENCE · ECALL · EBREAK` 제외 **37개**)을 **1 cycle에 하나씩 실행(CPI = 1)**하는 32-bit Single-Cycle CPU를 SystemVerilog로 설계했습니다.

검증은 두 단계로 나누어 진행했습니다.
1. **9종 명령어 타입별 경계값 시뮬레이션 (`type_test.c`)**: 값이 1만 달라져도 부호·확장·주소 성질이 바뀌는 경계값을 선정해 자동 비교 테스트벤치로 검증 (**`PASS = 453, FAIL = 0`**).
2. **실제 C 프로그램 전체 동작 검증 (`func.c`)**: `bubble_sort` · `swap` · `lui`로 구성된 22줄 C 코드를 `riscv64-unknown-elf-gcc -march=rv32i (-O0)`로 컴파일해 **449 cycle** 전 구간을 매 명령 `register · memory · PC` 자동 비교(**`FAIL = 0`**)하고 Verdi 파형으로 `ra · sp · s0` 스택 프레임 이동과 배열 정렬 완료를 확인했습니다.

마지막으로 Vivado(`Basys-3`, `XC7A35T`) 합성을 직접 수행해 **합성 이슈 5건**을 분석하고, Data memory를 **byte bank 4개**로 분리했을 때 전체 LUT가 **11,492 → 936 (-92%)**으로 줄어드는 것과 RISC-V `imm` 비트 배치의 MUX 절감 효과(**LUT 43 → 38, -12%**)를 실측으로 확인했습니다.

---

## 🏗️ 하드웨어 사양 및 데이터패스

![RV32I Single-Cycle Datapath](img/rv32i_datapath.png)

| 항목 | 사양 |
|---|---|
| **ISA** | RV32I 37 / 40개 (`R 10 · I 9 · IL 5 · S 3 · B 6 · J/JL 2 · U 2`) |
| **구조** | Single-cycle (`CPI = 1`), 32-bit Little-Endian |
| **Register File** | 32-bit × 32개 (읽기 2 · 쓰기 1 port, `x0 = 0` 고정) |
| **PC** | 비동기 reset → `0x0`, `PC + 4` / `PC + imm` / `(rs1 + imm) & ~1` |
| **Instruction Memory** | ROM 201 word (`804 byte`, Combinational read) |
| **Data Memory** | RAM `256 byte` (`1 · 2 · 4 byte` Load/Store, Combinational read / 상승 에지 쓰기) |
| **미구현 범위** | `FENCE · ECALL · EBREAK`, CSR, Interrupt, Misalign 검사 |

### 지원 명령어 37종
| 타입 | 개수 | 명령어 | 핵심 제어 경로 |
|---|:-:|---|---|
| **R** | 10 | `ADD SUB SLL SLT SLTU XOR SRL SRA OR AND` | `alu_src=0`, `alu_control={f7[5],f3}`, `wb_src=0`, `write_en=1` |
| **I** | 9 | `ADDI SLTI SLTIU XORI ORI ANDI SLLI SRLI SRAI` | `alu_src=1` (12-bit imm 부호 확장), `wb_src=0`, `write_en=1` |
| **IL** | 5 | `LB LH LW LBU LHU` | ALU 주소 계산(`rs1 + imm`), `wb_src=1` (`drdata` 부호/0 확장) |
| **S** | 3 | `SB SH SW` | `dwe=1`, `write_en=0`, `mem_control`로 1/2/4 byte 쓰기 |
| **B** | 6 | `BEQ BNE BLT BGE BLTU BGEU` | `branch=1`, ALU 비교 결과(`b_taken`)로 `PC + imm` 분기 |
| **J · JL** | 2 | `JAL JALR` | `wb_src=4` (`PC + 4` 저장), `JALR`은 bit 0 마스킹(`& ~1`) |
| **U** | 2 | `LUI AUIPC` | `wb_src=2` (`imm << 12`), `wb_src=3` (`PC + (imm << 12)`) |

---

## 🧪 1단계: 9종 명령어 타입별 경계값 검증 (`type_test.c`)

임의의 값 대신 **1만 달라져도 결과의 성질이 바뀌는 경계**를 선정해 적은 케이스로 결함이 잦은 지점을 집중 검증했습니다.

| 기준 | 경계값 (hex) | 경계 선정 근거 | 검증 대상 결함 | 타입 |
|---|---|---|---|---|
| **signed 부호** | `7FFFFFFF ↔ 80000000` | 양수 끝에서 1 더하면 음수 끝 | `SLT · BGE`의 `$signed` 비교 | `R · B` |
| **같음 판정** | `FFFFFFFF`, `0` | 0과 모든 bit가 다른 값 / 같은 값 | `BNE · BEQ` 조건 판정 | `B` |
| **shift 크기** | `1F` (`31`) | `shamt` 5 bit 최댓값 | `SRA · SRL` 빈 자리 채우기 | `R · I` |
| **imm 12 bit** | `7FF ↔ 800` | `imm[11]` 부호 bit 경계 | 12-bit imm 부호 확장 | `I` |
| **imm 20 bit** | `7FFFF ↔ 80000`, `FFFFF` | 상위 20 bit 양 끝과 부호 경계 | 하위 12 bit 0 채우기, `PC + imm` | `LUI · AUIPC` |
| **읽기 크기** | `7F ↔ 80`, `8000` | byte bit 7, half bit 15 부호 경계 | `LB · LH` 부호 확장 vs `LBU · LHU` 0 확장 | `IL` |
| **쓰기 크기** | `100`, `10000` | 8 bit / 16 bit 초과 첫 값 | 넘친 bit 버림 · 옆 byte 침범 여부 | `S` |
| **메모리 양 끝** | RAM `00 · FC`, ROM `008 · 320` | 시작 주소와 마지막 word | 주소 계산, 최장 앞뒤 점프 | `IL · S · JAL` |
| **주소 bit 0** | `00C ↔ 00D` | 명령 주소는 홀수 불가 | `JALR`의 `& ~1` 처리 | `JALR` |

![R-Type 경계값 시뮬레이션](img/boundary_r_simulation.png)

* 자동 비교 테스트벤치 실행 결과 ([`sim/type_test_sim.log`](sim/type_test_sim.log)): **`PASS = 453, FAIL = 0`** (`ALL TESTS PASSED`)

---

## 📈 2단계: C 프로그램 전체 동작 검증 (`func.c`)

`main()` · `bubble_sort()` · `swap()` 3개 함수(22줄 C 코드)를 컴파일해 ROM `0x00 ~ 0x1a8` (**107 word, 428 byte**)에 적재하고 전 구간을 검증했습니다.

| 함수 | ROM 주소 | Stack Frame | 동작 및 검증 포인트 |
|---|---|---|---|
| `main` | `0x00 – 0x74` | `M[208..255]` (`48 B`) | `data[6] = {5,3,1,2,4}` · `lui = 0` 초기화, `bubble_sort` 호출, 복귀 후 `lui = 0x12345678` 저장(`LUI+ADDI`), `while(1)` |
| `bubble_sort` | `0x78 – 0x154` | `M[160..207]` (`48 B`) | 이중 `for` 루프(`j: 0→3`, `i: 0→3-j`) 비교 10회, `arr[i] < arr[i+1]`인 4회만 `swap` 호출 |
| `swap` | `0x158 – 0x1a8` | `M[112..159]` (`48 B`) | `a0 · a1` 포인터 주소로 `main` frame의 `data[i] · data[i+1]` 직접 교환, `ra · s0` 복원 후 `ret(jalr)` |

![func.c 전체 실행 파형 (REGISTER · MAIN STACK, 0 ~ 4620 ns)](img/func_c_full_waveform.png)

* **실행 결과**: 총 **449 cycle** (`while(1)` 전까지, `CPI = 1`), 매 명령 `register · memory · PC` 자동 비교 **`FAIL = 0`** ([`sim/func_sim.log`](sim/func_sim.log))
* **파형 확인**: `sp(x2)`와 프레임 포인터 `s0(x8)`가 `main(208/256) → bubble_sort(160/208) → swap(112/160, 4회) → main 복귀(208/256)`로 이동하는 시점이 `MAIN STACK`의 4회 값 교환(`{5,3,1,2,4} → {5,4,3,2,1}`) 및 마지막 `lui = 0x12345678` (`78 56 34 12`, little-endian) 저장과 정확히 일치함을 확인했습니다.

---

## 🛠️ Vivado 합성 분석 및 트러블슈팅 (`Basys-3 / XC7A35T`)

시뮬레이션 통과 RTL을 Vivado 2020.2(`XC7A35T`)로 합성해 SoC 확장 전에 해결해야 할 **5가지 합성 이슈**를 도출하고 개선 효과를 정량 측정했습니다.

![합성 문제와 해결 및 LUT 비교](img/synthesis_lut_analysis.png)

| # | 문제 | 원인 | 해결 방안 | 측정 결과 |
|:-:|---|---|---|---|
| **01** | 합성 중단 (`string type not supported`) | 시뮬레이션 전용 `string`, `$value$plusargs` 포함 | `` `ifndef SYNTHESIS ``로 합성 코드와 분리 | 합성 정상 진행 |
| **02** | ROM이 빈 채로 합성 (`CPU LUT 1개`) | ROM 배열이 `union` 타입이라 Vivado가 `$readmemh` 무시 | `logic [31:0]` 배열로 선언 후 읽기 뒤 디코딩 | LUT ROM **58개** |
| **03** | Data memory가 FF로 합성 (**LUT 10,669 + FF 2,048**) | 한 cycle에 비정렬 주소 4곳(`daddr ~ daddr+3`) 동시 쓰기 | **8 bit × 64 byte bank 4개**로 분리 (정렬 주소 지원) | Data mem **LUT 113, FF 0** / 전체 LUT **11,492 → 936 (-92%)** |
| **04** | TOP 합성 시 회로 삭제 (`LUT 0, FF 0`) | TOP 모듈에 외부 출력 포트 부재 | SoC 단계에서 Bus + GPIO · UART 출력 연결 | SoC 확장 예정 |
| **05** | 100 MHz 미달 (**Critical path 14.8 ns**) | `lw`가 1 cycle 안에 `ROM → ALU → RAM → Reg` 전체 통과 | 50 MHz 클럭 하향 또는 근본적으로 **Pipeline 전환** | bank 분리 후에도 `14.2 ns` → Pipeline 필요 |

### 부록 실험: RISC-V `imm` 비트 배치의 실제 LUT 절감 검증
RISC-V가 `B · J` 타입의 `imm` 비트를 순서대로 넣지 않고 흩어 배치한 이유를 직접 합성으로 검증했습니다.

![imm 생성기 MUX 입력과 합성 결과](img/imm_mux_synthesis.png)

* 32개 `imm` bit 각각의 MUX 입력 후보 수 합계: 순차 배치 **98개 → RISC-V 배치 70개**
* `imm` 생성기 단독 합성(`Vivado 2020.2, XC7A35T`): **43 LUT → 38 LUT (-12%)**

---

## 💡 고찰 및 향후 과제

| 항목 | 현재 분석 결과 | 향후 개선 방향 |
|---|---|---|
| **메모리 접근 비중** | `func.c` 449 cycle 중 **55%**가 메모리 접근 (Load 180 + Store 66) — `-O0`로 변수를 매번 stack에 읽기/쓰기 | `-O1 / -O2` 컴파일 최적화로 레지스터 활용 극대화 |
| **동작 주파수 한계** | `lw` critical path **14.8 ns** (bank 분리 후 14.2 ns)로 100 MHz 불가, BRAM은 synchronous read만 지원 | **5-stage Pipeline** 전환(BRAM 적용 + Hazard 처리 + 100 MHz 달성) |
| **예외·안전성** | Misalign 주소 접근 · Stack overflow (256 B 중 최대 144 B 사용) 검출 로직 부재 | 주소 정렬 및 스택 경계 검사 flag 추가 |
| **명령어 커버리지** | 두 C 프로그램이 구현 37개 중 26개만 실행 (11개 미실행) | `AND · OR · XOR · SLL · SRL · BLTU` 등 나머지 11개 전용 테스트 추가 |

---

## 📁 디렉토리 구조

```text
05_RV32I_Single_Cycle_CPU/
├── README.md
├── docs/
│   └── RV32I_CPU_Verification_Spec.xlsx   # 명령어별 제어 신호 · 검증 스펙표
├── img/
│   ├── rv32i_datapath.png                 # RV32I Single-Cycle 데이터패스 도식
│   ├── boundary_r_simulation.png          # R-Type 경계값 시뮬레이션 (코드 · 표 · 파형)
│   ├── func_c_full_waveform.png           # func.c 전체 실행 파형 (ra/sp/s0 + MAIN STACK)
│   ├── synthesis_lut_analysis.png         # Vivado 합성 이슈 5건 및 LUT 92% 절감 분석
│   └── imm_mux_synthesis.png              # RISC-V imm 배치 vs 순차 배치 LUT 합성 비교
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
│   └── type_test_sim.log                  # 9종 경계값 시뮬레이션 로그 (PASS 453, FAIL 0)
└── sw/
    ├── func/                              # bubble_sort + swap + lui 검증용 C 코드 · 덤프 · ROM
    │   ├── func.c
    │   ├── func.dump
    │   └── rv32i_inst.rom
    └── type_test/                         # 9종 명령어 경계값 테스트 C 코드 · 빌드 스크립트
        ├── type_test.c
        ├── type_test.dump
        ├── type_test.rom
        ├── start.S
        ├── link.ld
        └── build.sh
```
