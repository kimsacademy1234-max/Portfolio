<div align="center">

# 👋 Hi, I'm Ahnsung Jung
<!-- TODO: confirm the English spelling of your name -->

### RTL Design • Verification • FPGA

</div>

---

## 🚀 About Me
I design digital logic in Verilog / SystemVerilog and verify it with my own testbenches and UVM.
I like to fix spec numbers by calculation first (oversampling ratio, debounce time, sensor timing), then check them in simulation and on the board.
I also test my testbenches by injecting bugs on purpose, to see what they catch and what they miss.
<!-- TODO: one line about how you used AI tools in these projects -->
<!-- TODO: education / training course -->

---

## 🧰 Tech Stack

### HDL / Verification
![Verilog](https://img.shields.io/badge/Verilog-E32029?style=for-the-badge&logoColor=white)
![SystemVerilog](https://img.shields.io/badge/SystemVerilog-0079C1?style=for-the-badge&logoColor=white)
![UVM](https://img.shields.io/badge/UVM_1.2-FF7F00?style=for-the-badge&logoColor=white)

### Programming & Tools
![Vivado](https://img.shields.io/badge/Vivado-D32126?style=for-the-badge&logo=amd&logoColor=white)
![VCS](https://img.shields.io/badge/Synopsys_VCS-000000?style=for-the-badge&logoColor=white)
![Verdi](https://img.shields.io/badge/Verdi-1E1E1E?style=for-the-badge&logoColor=white)
![Python](https://img.shields.io/badge/Python-3776AB?style=for-the-badge&logo=python&logoColor=white)
![Git](https://img.shields.io/badge/Git-F05032?style=for-the-badge&logo=git&logoColor=white)
![Linux](https://img.shields.io/badge/Linux-FCC624?style=for-the-badge&logo=linux&logoColor=black)

### Boards
![Basys3](https://img.shields.io/badge/Basys3_(Artix--7)-0066CC?style=for-the-badge&logoColor=white)
![Raspberry Pi 5](https://img.shields.io/badge/Raspberry_Pi_5-A22846?style=for-the-badge&logo=raspberrypi&logoColor=white)

---

## 🎯 Interests
* RTL design and spec-based verification
* UVM testbench architecture and coverage
* Serial interfaces (UART) and sensor interfacing on FPGA

---

## 📌 Main Projects

| Project | Description | Skills |
|---|---|---|
| [**UART Multi-Sensor & Timer System**](01_FPGA_Integrated_System/README.md) ⭐ | Stopwatch / watch / timer, SR04 and DHT11 on one Basys-3, controlled by UART commands. 12 group TBs, 305 / 305 checks pass, 9 / 9 injected bugs caught | `Verilog` `SystemVerilog` `UART` `FSM` `Vivado` |
| [**UART Loopback UVM Verification**](02_UART_Loopback_UVM/README.md) | UVM re-verification of my UART decoder. Functional coverage 100 %, baud tolerance measured against theory | `SystemVerilog` `UVM` `VCS` `Verdi` |

---

## ✔️ Projects

| Project | Period | Description | Skills |
|---|---|---|---|
| [UART Multi-Sensor & Timer System](01_FPGA_Integrated_System/README.md) | 2026.10.20 ~ 11.02 | UART decoder / controller, top integration, group TBs | `Verilog` `UART` `TB` |
| [UART Loopback UVM](02_UART_Loopback_UVM/README.md) | 2026.11.25 ~ 11.30 | constrained random, coverage, baud tolerance | `UVM` `VCS` |
| [On-Device AI Baby Hazard Alert](03_OnDevice_AI_Baby_Alert/README.md) | 2026.09.22 ~ 09.29 | YOLO on Raspberry Pi 5, 4-state power management, -56 % power | `Python` `YOLO` `LiteRT` |
| [Stopwatch / Watch / Timer (MINI)](04_MINI_Stopwatch_Watch_Timer/README.md) | 2026.10.13 ~ 10.18 | FND blink, per-function 100 Hz tick for exact start | `Verilog` `FSM` `FND` |

---

## 📫 Contact
* GitHub: [kimsacademy1234-max](https://github.com/kimsacademy1234-max)
<!-- TODO: add a public contact (email) if you want one here -->

<div align="center">

**Thanks for visiting 👋**

</div>
