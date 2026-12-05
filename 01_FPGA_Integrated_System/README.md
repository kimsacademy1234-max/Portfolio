# UART Command-Based Multi-Sensor & Timer System on Basys-3

## 📅 Project Info
* **Period**: 2026.10.20 ~ 2026.11.02 (2 weeks, team of 4)
* **Target**: Stopwatch / Watch / Timer + HC-SR04 ultrasonic distance + DHT11 temperature & humidity, controlled from a PC over UART
* **My part**: UART ASCII decoder, UART controller, top-level integration (`merge_final_top`), group testbenches
* **Tech Stack**: `Verilog` `SystemVerilog` `Vivado 2022.2` `XSim` `ILA` `Basys-3 (Artix-7)`

---

## 📝 Overview
This project puts three functions on one Basys-3 board: a stopwatch/watch/timer, an ultrasonic distance meter, and a temperature/humidity meter.
The board can be driven by its own switches and buttons, or by text commands typed in a PC terminal.
Sensor values and the current time can be read once with `/get` or streamed every second with `/auto`.
I was in charge of the UART receive side (decoder and controller), merging everyone's modules into one top, and writing the group testbenches used for the final sign-off.

---

## 👥 Team

| Name | Role |
|---|---|
| **정안성 (me)** | UART_ASCII_DECODER, UART_CONTROLLER, top integration, group TBs (A ~ L) |
| 견다혜 | SR04 design & verification, error codes (Err1 ~ 3), spec document |
| 이종혁 | DHT11 design & verification, block diagram, top TB scenarios |
| 정보윤 | UART_SENDER design & verification, board test, troubleshooting |

---

## 🏗️ System Architecture

### Top Block Diagram
![Top block diagram](img/top_block.png)

### UART Block (my part)
![UART block diagram](img/uart_block.png)

---

## 🎯 Modes

| Mode | Switch | UART |
|---|---|---|
| Watch (sec / hour.min) | `sw0 = 0`, `sw1` | `/mod w_ms`, `/mod w_hm` |
| Stopwatch (sec / hour.min) | `sw0 = 1`, `sw1` | `/mod s_ms`, `/mod s_hm` |
| Timer | `sw4 = 1` | `/mod t_ms`, `/mod t_hm` |
| Distance | `sw5 = 1` | `/mod dist` |
| Temp / Humidity | `sw6 = 1` | `/mod temp` |

After reset the switches decide the screen. Once a valid `/mod` arrives, UART keeps control until the next reset.

---

## 🕹️ Input Mapping

### Switch
| Switch | Function |
|---|---|
| `sw0` | watch / stopwatch |
| `sw1` | sec.centisec / hour.min |
| `sw2` | watch time set |
| `sw3` | 12 h / 24 h |
| `sw4` ~ `sw6` | timer / distance / temp-humidity |

### PC Command
| Command | Example | Action |
|---|---|---|
| `/mod` | `/mod dist` | change screen (8 options) |
| `/btn` | `/btn R` | same as pressing a board button |
| `/get` | `/get ⏎` | send the current value once |
| `/auto` | `/auto _sw`, `/auto all` | send every 1 s (`all` cycles through all five) |
| `/set` | `/set w_hm`, `/set 24h` | watch set mode, 24 h display |
| `/off` | `/off w_hm` | leave set mode |

* The option length is fixed per command, so the command runs as soon as the last option character arrives. A shorter option ends with CR or LF.
* A format error (unknown command, missing space, empty option) gets one `ERROR` line back, and the decoder waits for the next `/`.

---

## 📐 Basic Specs and Why

| Item | Value | Reason |
|---|---|---|
| System clock | 100 MHz | Basys-3 on-board oscillator |
| UART | 9600 bps, 8N1, **16x oversampling** | see below |
| Debounce | 4 kHz x 8 samples = 2 ms | a 1.5 ms press is ignored, 2.25 ms passes (checked in TB B3) |
| SR04 | 0 ~ 400 cm, 60 ms period | datasheet 58 us/cm, so 400 cm = 23.2 ms echo; no echo in 30 ms = error |
| DHT11 | 18 ms start, 40 bits, checksum mod 256 | datasheet; wait 1 s after power-up, 2 s between reads |
| FIFO | RX 8, TX 64 | longest reply line is 13 B (`HH:MM:SS.CC` + CR LF) <!-- TODO: add the real reason for these depths --> |

### Why 16x oversampling

| N | Counter | Real baud | Rate error | Data margin | Allowed baud error |
|:-:|:-:|:-:|:-:|:-:|:-:|
| 8 | 1302 | 9600.61 | 0.0064 % | 0.375 bit | 3.95 % |
| **16** | **651** | **9600.61** | **0.0064 %** | **0.4375 bit** | **4.61 %** |
| 32 | 325 | 9615.38 | 0.16 % | 0.469 bit | 4.93 % |
| 64 | 162 | 9645.06 | 0.47 % | 0.484 bit | 5.10 % |

* The tick counter is `100_000_000 / (9600 * N)` with integer division, so 32x and 64x lose accuracy from truncation.
* `uart_rx` only looks at the start edge on a tick, so it can be up to 1/N bit late. That leaves a margin of 0.5 - 1/N.
* 16x has the same small rate error as 8x but a wider margin. Going higher only adds about 0.03 bit.
* I later measured this limit in simulation in the [UVM project](../02_UART_Loopback_UVM/README.md#-baud-tolerance-theory-vs-measurement).

![Allowed baud error](img/baud_tolerance_calc.png)

---

## 🔑 Key Implementation

### 1. UART ASCII Decoder
* **Format**: `/` + command + one space + option.
* **Early execute**: each command has a fixed option length, so there is no need to wait for Enter.
* **Error recovery**: on a format error it sends `ERROR` once and goes back to IDLE. If the wrong character is `/`, a new command starts from there (`/ge/get` gives one ERROR, then runs `/get`).
* **Leftover characters**: anything other than `/` in IDLE is ignored.

### 2. UART Controller
* **Control ownership**: switches own the screen after reset. A valid `/mod` hands it to UART.
* **Button priority**: if a board button and `/btn` land on the same clock, the board button goes first and `/btn` is held for the next clock.
* **Send requests**: `/get` and `/auto` requests that arrive while the sender is busy are counted, not dropped (fixed in v3, see H9 below).
* **Send priority**: `ERROR` first, then `/get` and `/auto`. The 1 Hz auto send waits its turn if a line is already going out.

### 3. Top Integration (`merge_final_top`)
* **Port naming**: inputs `i_*`, outputs `o_*`, top-level wires `w_*`, switches `*_swN`, so a signal keeps the same body name from output to input.
* **Shared IP**: reset sync, debounce, 1 us tick (SR04, DHT11), baud tick and FIFO are one copy each instead of one per module.
* **Pin conflict**: DHT11 DATA moved from JA1 to JXADC3 (M2) because it collided with SR04 trig.

---

## ✅ Verification

### TB Structure
```
tb_merge_harness.sv          # shared harness
 ├─ DUT : merge_final_top
 ├─ pin models : button (with bounce), switch, PC UART,
 │               SR04 (distance -> echo width, no echo, stuck), DHT11 (40 bit, checksum, cut line)
 ├─ monitors   : FND string, received UART line, LED
 └─ scoreboard : OK / FAIL count -> [SUMMARY]
tb_A_reset.sv ~ tb_L_integration.sv   # scenarios only, harness unchanged
```

* Expected values come from the spec tables (command table, LED table, datasheet timing), not from what the DUT happens to output.
* `FAST = 1` shrinks only the time parameters. The checkers use the same parameters, so the pass/fail logic does not change. Real-time runs were done separately.

### Group TB Results

| TB | Area | Scenarios | Checks | Result |
|---|---|:-:|:-:|:-:|
| A | Reset | 2 | 14 | ✅ |
| B | Button / debounce | 5 | 14 | ✅ |
| C | Mode select | 8 | 30 | ✅ |
| D | Stopwatch | 7 | 15 | ✅ |
| E | Watch | 6 | 23 | ✅ |
| F | Timer | 6 | 16 | ✅ |
| G | UART RX / decoder | 9 | 52 | ✅ |
| H | UART controller / send | 12 | 31 | ✅ |
| I | SR04 | 11 | 26 | ✅ |
| J | DHT11 | 14 | 30 | ✅ |
| K | FND / LED | 6 | 28 | ✅ |
| L | Integration | 6 | 26 | ✅ |
| **Total** | | **92** | **305** | **305 / 305 PASS** |

Full scenario list: [docs/tb_scenario.md](docs/tb_scenario.md), results: [docs/TB_RESULT_SUMMARY_1031.md](docs/TB_RESULT_SUMMARY_1031.md) (Korean).

### Testing the Testbench (bug injection)

| Injected bug | Caught by | Result |
|---|---|:-:|
| Debounce AND of 8 samples changed to OR | B | ✅ |
| Mode MUX ignores `/mod` | C | ✅ |
| Stopwatch tick 1 clock short | F (D missed it) | ✅ |
| DHT11 checksum check removed | J | ✅ |
| Wrong hundreds digit in UART distance | I (H missed it) | ✅ |
| 12 h hour 0, SR04 limit, FND dot, LED wiring | various | ✅ |

9 of 9 bugs were caught. Two were missed by the TB I aimed them at but caught by another group TB.

---

## 🚀 Troubleshooting

### 1. FND shows an error but the PC gets a normal value (v1 -> v2)

| Case | FND | PC (v1) | PC (v2) |
|---|---|---|---|
| SR04 out of range | `Err2` | `400cm` | `Err 2` |
| DHT11 line unplugged | `Err1` | `32%24C` (old value) | `Err 1` |
| DHT11 before first read | `----` | `00%00C` | `--%--C` |

* **Problem**: During the board demo, the FND and the PC terminal disagreed when a sensor failed.
* **Cause**: The sensor status lines only went to the FND MUX. The send MUX got the value alone.
* **Fix**: Kept the 24-bit port width and put the status in the unused upper bits of the send data, so the sender picks the right characters. Two places changed.
* **Result**: No mismatch in simulation, and the board shows the same thing on both sides.

### 2. Eight bugs found by spec-based TBs (v2 -> v3)

| ID | Symptom | Cause | Fix |
|---|---|---|---|
| H9 | `/get` x20 in a row, only 15 lines back | pending request stored in 1 bit | count requests |
| L6 | `/get` on a second boundary returns a value 1 s old | carry one clock late | carry on the same clock |
| H7 | `/auto` off then on, first line after 0.54 s | 1 s counter not cleared on off | clear on off |
| G7 | after a typo in `/off`, a correct `/off` still gives ERROR | one register not cleared on error | clear on error |
| G3, D7, E6, J14 | `/set` option not compared, lap value sent, hidden digit editable, humidity 100 shown | | fixed each |

* **Problem**: The designers' own integration TB passed everything, but the group TBs written from the spec failed 8 times.
* **Cause**: Those cases simply were not in the designers' scenarios.
* **Fix**: Changed 8 spots in 5 files. Checked before/after on the board with ILA (L6) and a PC-side UART timestamp logger (H7, H9).
* **Result**: 297 -> 305 / 305 PASS, WNS +0.320 -> +1.442 ns, LUT 1,489 -> 1,476.

---

## ⚙️ Implementation Result

| Item | Value |
|---|---|
| LUT | 1,476 (7.1 %) |
| FF | 738 |
| WNS | +1.442 ns @ 100 MHz |

---

## 📚 Lessons Learned
**Expected values must come from the spec.** The designer TB missed all 8 bugs because it was written around how the DUT already behaved. The group TBs started from the spec tables and caught them.

**If there are two outputs, check both.** I only looked at the FND for sensor errors and missed that the PC output was wrong.

**The testbench needs testing too.** Injecting bugs showed which TB misses what, and let me split scenarios so the TBs cover each other.

**Numbers first.** Fixing the oversampling ratio, debounce time and sensor limits by calculation gave me the TB boundary values (1.5 / 2.25 ms, 23.2 ms) for free.

---

## 📌 Future Improvements
* Collect code coverage for the group TBs, not just pass/fail counts.
* Check the stop bit in `uart_rx` and report a framing error.
* Move the group TBs to a UVM environment (started in the [UVM project](../02_UART_Loopback_UVM/README.md)).

---

## 🖥️ Environment

| Item | Detail |
|---|---|
| HDL | Verilog, SystemVerilog |
| Tool | Vivado 2022.2, XSim, ILA |
| Board | Digilent Basys-3 (Artix-7 XC7A35T) |
| Sensor | HC-SR04 (JA1, JA2), DHT11 (JXADC3, pull-up) |
| UART | 9600 bps, 8N1, 16x oversampling |

---

## 📁 File Structure
```
01_FPGA_Integrated_System/
├── FPGA_Integrated_System.srcs/
│   ├── sources_1/new/
│   │   ├── merge_final_top.v        # top
│   │   ├── UART/                    # decoder, controller, rx, tx, sender
│   │   ├── WTS/                     # stopwatch / watch / timer
│   │   ├── SR04/                    # ultrasonic
│   │   ├── DHT11/                   # temperature / humidity
│   │   ├── FND_LED/                 # FND controller, LED output
│   │   └── IP/                      # shared: baud tick, debounce, FIFO, reset sync ...
│   ├── constrs_1/new/
│   │   └── merge_final_top.xdc
│   └── sim_1/new/
│       ├── tb_merge_harness.sv      # shared harness
│       ├── group/                   # tb_A_reset ~ tb_L_integration
│       └── module_tb/               # UART unit TBs
├── wcfg/                            # waveform config for each group TB
├── docs/                            # TB scenarios, results, block diagram (Korean)
├── img/
├── Team4_Final.pdf                  # final presentation (Korean)
└── README.md
```
