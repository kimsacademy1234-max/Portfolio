<div align="center">

# 정안성 · RTL Design & Verification Portfolio

### 스펙에서 기대값을 만들고, 숫자로 증명하는 RTL 설계 · 검증 엔지니어
<!-- TODO: 한 줄 자기소개 문구는 본인 표현으로 다듬기 -->

`Verilog` · `SystemVerilog` · `UVM` · `FPGA (Basys-3)` · `UART` · `Sensor Interface`

</div>

---

## 🙋 About Me

- 🛠 **RTL 설계 + 검증** : Verilog / SystemVerilog 로 설계하고, 직접 만든 TB · UVM 환경으로 스펙과 다른 동작을 찾아 고칩니다
- 📐 **근거 있는 스펙** : 오버샘플링 배수, 디바운스 시간, 센서 타이밍을 데이터시트 · 계산으로 정하고 시뮬레이션 · 보드로 다시 확인합니다
- 🔎 **TB 도 검증합니다** : 버그를 일부러 넣어 TB 가 실제로 잡는지 확인합니다 (버그 주입 9 / 9 검출)
- 🤖 **AI 활용** : <!-- TODO: AI 를 어떻게 활용했는지 (예: TB 시나리오 · 문서 · 다이어그램 자동 생성) 본인 경험으로 작성 -->

<!-- TODO: 학력 · 교육 과정 (예: OO대학교 OO학과 / KCCI AI 캠퍼스 온디바이스 AI 반도체 시스템 설계 과정) -->

---

## 🧰 Tech Stack

### HDL / Verification
![Verilog](https://img.shields.io/badge/VERILOG-E32029?style=for-the-badge&logoColor=white)
![SystemVerilog](https://img.shields.io/badge/SYSTEMVERILOG-0079C1?style=for-the-badge&logoColor=white)
![UVM](https://img.shields.io/badge/UVM_1.2-FF7F00?style=for-the-badge&logoColor=white)
![Synopsys VCS](https://img.shields.io/badge/SYNOPSYS_VCS-000000?style=for-the-badge&logoColor=white)
![Verdi](https://img.shields.io/badge/VERDI-1E1E1E?style=for-the-badge&logoColor=white)

### Tools / Language
![Xilinx Vivado](https://img.shields.io/badge/XILINX_VIVADO_2022.2-D32126?style=for-the-badge&logo=amd&logoColor=white)
![Python](https://img.shields.io/badge/PYTHON-3776AB?style=for-the-badge&logo=python&logoColor=white)
![Git](https://img.shields.io/badge/GIT-E34F26?style=for-the-badge&logo=git&logoColor=white)
![Linux](https://img.shields.io/badge/LINUX-F1C40F?style=for-the-badge&logo=linux&logoColor=black)

### Boards
![Basys3](https://img.shields.io/badge/BASYS3_(ARTIX--7)-0066CC?style=for-the-badge&logoColor=white)
![Raspberry Pi 5](https://img.shields.io/badge/RASPBERRY_PI_5-A22846?style=for-the-badge&logo=raspberrypi&logoColor=white)

---

## ⭐ 대표 프로젝트

### [UART 명령 기반 멀티센서 · 타이머 통합 시스템 (Basys-3 FPGA)](01_FPGA_Integrated_System/README.md)

> 시계 · 스톱워치 · 타이머 + 초음파 거리 (SR04) + 온습도 (DHT11) 를 한 보드에 통합하고, PC 에서 UART 명령으로 제어

| 항목 | 내용 |
|---|---|
| 기간 | 2026.10.20 ~ 2026.11.02 (2 주) · 4 인 팀 |
| 내 역할 | **UART 디코더 · 컨트롤러 설계**, **통합 Top**, **그룹 TB 12 개 (시나리오 92)** |
| 검증 | 검사 **305 / 305 PASS** · TB 가 찾은 결함 **8 건 수정** · 버그 주입 **9 / 9 검출** |
| 구현 | LUT 1,476 (7.1 %) · WNS **+1.442 ns** @ 100 MHz |
| 기술 | `Verilog` `SystemVerilog` `UART` `FIFO` `FSM` `Vivado` `ILA` |

---

## 📌 Projects

| # | Project | 기간 | Description | Skills |
|:-:|---|---|---|---|
| 1 | [**FPGA 통합 시스템**](01_FPGA_Integrated_System/README.md) ⭐ | 2026.10.20 ~ 11.02 | UART 명령으로 WTS · SR04 · DHT11 통합 제어, 그룹 TB 305 / 305 PASS | `Verilog` `UART` `FSM` `TB` `Vivado` |
| 2 | [**UART Loopback UVM 검증**](02_UART_Loopback_UVM/README.md) | 2026.11.25 ~ 11.30 | 1 번에서 설계한 ASCII 디코더를 UVM 으로 재검증, 기능 커버리지 100 %, baud 허용 오차 실측 | `SystemVerilog` `UVM` `VCS` `Verdi` |
| 3 | [**온디바이스 AI 영유아 위험 알림**](03_OnDevice_AI_Baby_Alert/README.md) | 2026.09.22 ~ 09.29 | 라즈베리파이 5 에서 YOLO 추론, 4 상태 전력 관리로 **−56 %** | `Python` `YOLO` `LiteRT` `RPi 5` |
| 4 | [**스톱워치 · 시계 · 타이머 (MINI)**](04_MINI_Stopwatch_Watch_Timer/README.md) | 2026.10.13 ~ 10.18 | 1 번의 WTS 모듈이 된 미니 프로젝트, 100 Hz tick 분리로 첫 tick 오차 제거 | `Verilog` `FSM` `FND` `TB` |

---

## 🧭 프로젝트를 관통하는 방식

| 단계 | 하는 일 | 예시 |
|---|---|---|
| ① 스펙 근거 | 숫자마다 출처 · 계산을 남김 | 16 배 오버샘플링 : 오차 0.0064 % · 허용 오차 4.61 % ([계산](01_FPGA_Integrated_System/README.md#-기본-스펙과-근거)) |
| ② 스펙에서 기대값 | DUT 출력이 아니라 **목표 스펙 표**로 판정 | 그룹 TB 가 설계자 TB 가 놓친 결함 8 건을 찾음 |
| ③ TB 검증 | 버그를 넣어 TB 가 잡는지 확인 | 버그 주입 9 / 9, sender 8 / 8 |
| ④ 이론 ↔ 측정 | 계산한 한계를 시뮬레이션으로 확인 | baud 허용 오차 이론 4.86 % ↔ UVM 첫 실패 5.0 % |

---

## 📫 Contact

- 🐙 GitHub : https://github.com/kimsacademy1234-max
<!-- TODO: 공개해도 되는 연락처 (이메일 등) 추가 -->
