<div align="center">

# 정안성 (Ahnsung Jung)

### RTL 설계 · FPGA 시스템 · UVM 검증

스펙 수치를 계산으로 먼저 확정하고, 시뮬레이션(SystemVerilog · UVM) · 버그 주입 · FPGA 실물 보드로 검증하는 디지털 회로 설계·검증 엔지니어입니다.

</div>

---

## 💼 경력 및 학력

| 구분 | 기관 / 회사 | 기간 · 내용 |
|---|---|---|
| **인턴** | **삼성전자 S.LSI 사업부 IP개발팀** | 4개월 · MIPI D-PHY TX/RX RTL 설계 |
| **인턴** | **다이나믹 디자인** | 1개월 · I2C Master/Slave RTL 설계 |
| **교육** | **대한상공회의소 시스템 반도체 설계 2기** | 7개월 (교육 중) · Verilog · SystemVerilog · UVM · FPGA 프로젝트 |
| **학력** | **한양대학교** | 융합전자공학과 |

---

## 🎯 핵심 역량 및 작업 방식

* **스펙 기반 정량 설계**: UART 오버샘플링 배수, 디바운스 시간, 센서 타임아웃 등을 계산으로 먼저 고정한 뒤 RTL과 테스트벤치 경계값에 일관되게 반영합니다.
* **독립 기대값 & TB 역검증**: DUT 동작이 아닌 스펙 표에서 기대값을 도출하고, 의도적 버그 주입(9/9 검출)으로 테스트벤치 자체의 검증력을 확인합니다.
* **UVM 제약 랜덤 & 이론-측정 대조**: 제약 랜덤 시퀀스와 관측 기반 기능 커버리지(6개 covergroup 100%)를 구축해 이론상 baud 허용 오차와 실측 경계를 비교·검증합니다.
* **AI 툴 활용 검증 자동화**: 스펙과 경계 조건을 직접 정의한 뒤 AI 툴을 활용해 기능·결함 주입 검증 케이스와 문서를 빠르게 확장하고, 모든 시뮬레이션 결과·파형·RTL 수정은 직접 검토해 반영합니다.

---

## ⭐ 대표 프로젝트

### 1. [UART 명령 기반 멀티센서 · 타이머 통합 시스템 (Basys-3)](01_FPGA_Integrated_System/README.md)
> `2026.10.20 ~ 11.02` · 4인 팀 · **담당: UART 디코더/컨트롤러 설계, Top 통합(`merge_final_top`), 그룹 TB(A~L)**

* 스톱워치 · 시계 · 타이머 + HC-SR04 초음파 + DHT11 온습도를 Basys-3 1대에 통합하고 PC UART 명령으로 제어
* 스펙 기반 그룹 TB 12종(92개 시나리오) 구축 → 설계자 TB가 놓친 결함 8건 검출 및 수정(**305 / 305 PASS**, ILA · PC 타임스탬프 보드 확인)
* 의도적 버그 주입 **9 / 9 검출**, 타이밍 개선 **WNS +0.320 → +1.442 ns @ 100 MHz** (LUT 1,476 / FF 738)
* 바로가기: [상세 README](01_FPGA_Integrated_System/README.md) · [Top RTL](01_FPGA_Integrated_System/FPGA_Integrated_System.srcs/sources_1/new/merge_final_top.v) · [UART 컨트롤러](01_FPGA_Integrated_System/FPGA_Integrated_System.srcs/sources_1/new/UART/01_UART_CONTROLLER.sv) · [그룹 TB](01_FPGA_Integrated_System/FPGA_Integrated_System.srcs/sim_1/new/group) · [발표 PDF](01_FPGA_Integrated_System/Team4_Final.pdf)

<p align="center">
  <img src="01_FPGA_Integrated_System/img/top_block.png" width="88%" alt="FPGA 통합 시스템 Top 블록 다이어그램">
</p>

---

### 2. [UART Loopback + ASCII 명령 디코더 UVM 검증](02_UART_Loopback_UVM/README.md)
> `2026.11.25 ~ 11.30` · 개인 · **담당: UVM 1.2 환경 설계 · 구현, 커버리지 · baud 오차 정량 분석**

* 직접 설계한 16배 오버샘플링 UART RX · FIFO · ASCII 디코더 · TX 에코 경로를 Synopsys VCS + UVM 1.2로 재검증
* 1바이트 트랜잭션 기반 모듈형 환경(`seq / agent / env / tests`) 및 6개 covergroup 구축 → **기능 커버리지 100% 달성**, `UVM_ERROR 0`
* 이론상 허용 baud 오차(FASTER 4.86%, SLOWER 6.25%)를 0.5% 단위 스윕으로 실측(4.5% / 6.0% 무결함, 5.0% / 6.5% 첫 fail)해 설계 마진 입증
* 바로가기: [상세 README](02_UART_Loopback_UVM/README.md) · [Scoreboard](02_UART_Loopback_UVM/uart_loopback_uvm/tb/env/uart_scoreboard.svh) · [Coverage](02_UART_Loopback_UVM/uart_loopback_uvm/tb/env/uart_coverage.svh) · [Makefile](02_UART_Loopback_UVM/uart_loopback_uvm/Makefile) · [결과 요약](02_UART_Loopback_UVM/uart_loopback_uvm/log/SUMMARY.md) · [발표 PDF](02_UART_Loopback_UVM/UART_Loopback_UVM_Presentation.pdf)

<p align="center">
  <img src="02_UART_Loopback_UVM/img/baud_tolerance.png" width="82%" alt="UART RX Baud 허용 오차 이론 vs UVM 실측">
</p>

---

### 3. [RV32I Single-Cycle CPU 설계 · 경계값 검증 · 합성 분석](05_RV32I_Single_Cycle_CPU/README.md)
> `2026.12.08 ~ 12.14` · 개인 · **담당: RV32I 37개 명령 RTL 설계, 경계값 · C 프로그램 자동 비교 검증, Vivado 합성 분석**

* RV32I 기본 명령 40개 중 **37개**를 Single-Cycle(`CPI = 1`) 32-bit 데이터패스(`RV32I_CPU`, `INSTRUCTION_MEM`, `DATA_MEMORY`)로 구현
* 9종 명령어 타입 경계값 테스트(`type_test.c`, **PASS 453 / FAIL 0**) + 실제 C 프로그램(`func.c` `bubble_sort · swap · lui`, **449 cycle / FAIL 0**) 매 명령 `register · memory · PC` 자동 비교 및 Verdi 파형 검증
* Vivado(`Basys-3 / XC7A35T`) 합성 트러블슈팅 5건 분석: Data memory 4-byte bank 분리로 전체 LUT **11,492 → 936 (-92%)** 절감, RISC-V `imm` 비트 배치의 MUX 입력 절감(**98 → 70, LUT 43 → 38, -12%**) 실측 검증
* 바로가기: [상세 README](05_RV32I_Single_Cycle_CPU/README.md) · [CPU RTL](05_RV32I_Single_Cycle_CPU/rtl/RV32I_CPU.sv) · [자동 비교 TB](05_RV32I_Single_Cycle_CPU/sim/tb_RV32I_TOP.sv) · [func.c](05_RV32I_Single_Cycle_CPU/sw/func/func.c) · [경계값 로그](05_RV32I_Single_Cycle_CPU/sim/type_test_sim.log) · [검증 스펙](05_RV32I_Single_Cycle_CPU/docs/RV32I_CPU_Verification_Spec.xlsx)

<p align="center">
  <img src="05_RV32I_Single_Cycle_CPU/img/func_c_full_waveform.png" width="88%" alt="RV32I func.c 전체 실행 파형 (ra/sp/s0 및 MAIN STACK)">
</p>

---

### 4. [RV32I Multi-Cycle CPU 기반 APB SoC · 타이밍/면적 개선 (Basys-3)](06_RV32I_APB_SoC/README.md)
> `2026.12.23 ~ 12.29` · 4인 팀 · **담당: FND 페리페럴(`APB_FND`) RTL · C 펌웨어 · SoC 통합 검증, CPU 타이밍 · 면적 개선**

* RV32I Multi-Cycle CPU에 RAM · GPO · GPI · GPIO · FND · UART를 APB로 연결하고, C 펌웨어로 스위치 화면 제어 · 시계 · PC UART 통신을 보드에서 동작
* critical path 분석으로 IR과 ALU 제어 신호 FF를 추가해 **WNS −1.171 → +1.023 ns @ 100 MHz**(최대 89.5 → 111.4 MHz), Data RAM 4 bank 분할로 **LUT 12,128 → 1,976 (-84%)** 절감
* SoC 전체를 실행하는 자동 판정 TB(SVA 5종) **12 / 12 PASS**, 의도적 오류 주입 **4 / 4 검출**, `-O1`이 만든 Jump Table로 인한 CPU 정지 원인 규명 및 해결(`-fno-jump-tables`로 ROM **922 → 471 word, -49%**, 시뮬레이션)
* 바로가기: [상세 README](06_RV32I_APB_SoC/README.md) · [FND RTL](06_RV32I_APB_SoC/rtl/APB_FND.sv) · [CPU RTL](06_RV32I_APB_SoC/rtl/RV32I_CPU.sv) · [C 펌웨어](06_RV32I_APB_SoC/sw/rv32i_soc.c) · [통합 TB](06_RV32I_APB_SoC/sim/tb_FND_FLOW.sv) · [시연 영상](06_RV32I_APB_SoC/demo/APB_FND_Demo_1min.mp4) · [발표 PDF](06_RV32I_APB_SoC/발표자료/5조_RV32I_APB_1229.pdf)

<p align="center">
  <img src="06_RV32I_APB_SoC/img/timing/result_chart.png" width="88%" alt="RV32I APB SoC v1 · v2 · v3 타이밍 및 면적 개선 결과">
</p>

---

## 📂 추가 프로젝트

| 프로젝트 | 기간 | 담당 및 핵심 성과 | 기술 스택 |
|---|---|---|---|
| [**저전력 온디바이스 AI 영유아 위험 알림**](03_OnDevice_AI_Baby_Alert/README.md) | 2026.09.22 ~ 09.29 | 모델 5종 비교, 4상태 전력 관리 FSM · 움직임 게이팅 · DVFS 구현, PMIC 실측 평균 전력 **4.61 → 2.01 W (-56%)** · TFLite → LiteRT 전환으로 INT8 에너지 **1/4 절감** | `Python` `YOLO` `LiteRT` `Raspberry Pi 5` |
| [**스톱워치 · 시계 · 타이머 (MINI)**](04_MINI_Stopwatch_Watch_Timer/README.md) | 2026.10.13 ~ 10.18 | FND 컨트롤러 점멸 설계(`SW2_FND_CONTROLLER`), AI 툴 활용 기능·결함 주입 TB(21종) 작성, 기능별 100 Hz tick 분리로 첫 tick 오차(최대 10 ms) 제거 | `Verilog` `SystemVerilog` `FSM` `Vivado` `Basys-3` |

---

## 🧰 기술 스택

**HDL & Verification**

![Verilog](https://img.shields.io/badge/Verilog-E32029?style=for-the-badge&logoColor=white)
![SystemVerilog](https://img.shields.io/badge/SystemVerilog-0079C1?style=for-the-badge&logoColor=white)
![UVM 1.2](https://img.shields.io/badge/UVM_1.2-FF7F00?style=for-the-badge&logoColor=white)

**EDA Tools & Programming**

![Vivado](https://img.shields.io/badge/Vivado-D32126?style=for-the-badge&logo=amd&logoColor=white)
![Synopsys VCS](https://img.shields.io/badge/Synopsys_VCS-000000?style=for-the-badge&logoColor=white)
![Verdi](https://img.shields.io/badge/Verdi-1E1E1E?style=for-the-badge&logoColor=white)
![Python](https://img.shields.io/badge/Python-3776AB?style=for-the-badge&logo=python&logoColor=white)
![Git](https://img.shields.io/badge/Git-F05032?style=for-the-badge&logo=git&logoColor=white)
![Linux](https://img.shields.io/badge/Linux-FCC624?style=for-the-badge&logo=linux&logoColor=black)

**Hardware & Interfaces**

![RISC-V RV32I](https://img.shields.io/badge/RISC--V_(RV32I)-283272?style=for-the-badge&logoColor=white)
![Basys-3](https://img.shields.io/badge/Basys3_(Artix--7)-0066CC?style=for-the-badge&logoColor=white)
![Raspberry Pi 5](https://img.shields.io/badge/Raspberry_Pi_5-A22846?style=for-the-badge&logo=raspberrypi&logoColor=white)
![UART](https://img.shields.io/badge/UART-4B5563?style=for-the-badge&logoColor=white)
![AMBA APB](https://img.shields.io/badge/AMBA_APB-4B5563?style=for-the-badge&logoColor=white)
![I2C](https://img.shields.io/badge/I2C-4B5563?style=for-the-badge&logoColor=white)
![MIPI D-PHY](https://img.shields.io/badge/MIPI_D--PHY-4B5563?style=for-the-badge&logoColor=white)

---

## 📫 Contact

* **Email**: [kimsacademy1234@gmail.com](mailto:kimsacademy1234@gmail.com)
* **GitHub**: [kimsacademy1234-max](https://github.com/kimsacademy1234-max)

---

<details>
<summary>📎 별첨: 추후 보강 자료 체크리스트 (반영 후 이 블록 삭제)</summary>

### 1. `01_FPGA_Integrated_System`
- [ ] **Basys-3 실물 동작 사진 / GIF** (FND 표시, SR04·DHT11 연결 모습) → `01_FPGA_Integrated_System/img/` 추가 후 README 삽입
- [ ] **ILA 파형 캡처** (v2 → v3 `L6` 캐리 경계 스냅샷 수정 전/후 등) → `01_FPGA_Integrated_System/img/` 추가 후 트러블슈팅 섹션 삽입
- [ ] **XSim 대표 파형 캡처** (`.wcfg`만으로는 GitHub에서 미리보기 불가하므로 핵심 시나리오 1~2장 `.png` 추가)

### 2. `02_UART_Loopback_UVM`
- [ ] **VCS 환경 재컴파일 및 전체 테스트 확인**:
  ```bash
  cd 02_UART_Loopback_UVM/uart_loopback_uvm
  make comp
  make run_all
  ```
- [ ] **`05_burst_test.log` 갱신**: `uart_burst_test`로 재실행한 로그로 교체 후 `uart_loopback_uvm/log/SUMMARY.md` 각주 제거
- [ ] **코드 커버리지 수치 및 캡처 추가**: `make cov_report` 실행 후 URG 리포트(line / cond / FSM / branch / toggle) 수치와 Verdi 파형·커버리지 캡처를 `02_UART_Loopback_UVM/img/` 및 README에 반영

### 3. `04_MINI_Stopwatch_Watch_Timer`
- [ ] **XSim 대표 파형 캡처** (100 Hz tick 분리 전/후 첫 10 ms 측정 또는 FND 커서 점멸 파형) → `04_MINI_Stopwatch_Watch_Timer/img/` 추가 후 README 삽입

### 4. 공통 (선택)
- [ ] LinkedIn 또는 기술 블로그가 있다면 Contact 섹션에 추가
- [ ] 위 보강 작업 완료 후 이 `<details>` 별첨 블록 삭제

</details>
