# Stopwatch / Watch / Timer on Basys-3 (MINI Project)

## 📅 Project Info
* **Period**: 2026.10.13 ~ 2026.10.18 (1 week, team of 4)
* **Target**: A switch-selectable stopwatch, watch and timer on the 4-digit FND. This design later became the `WTS` block of the [FPGA integrated system](../01_FPGA_Integrated_System/README.md).
* **My part**: FND controller blink (`SW2_FND_CONTROLLER`) <!-- TODO: add verification work if it was mine -->
* **Tech Stack**: `Verilog` `SystemVerilog` `Vivado 2022.2` `XSim` `Basys-3 (Artix-7)`

---

## 📝 Overview
Three time functions share one board, one set of buttons and one 4-digit display.
`sw0` picks watch or stopwatch, and `sw4` switches to the timer on top of that.
In watch set mode the digit under the cursor blinks every 0.5 s, which is the part I built in the FND controller.
The main issue we found was that the first 1/100 s of the stopwatch and timer could come up to 10 ms early, and we fixed it by giving each function its own 100 Hz tick.

---

## 🏗️ System Architecture

### Top Block Diagram
![Top block diagram](img/top_block.png)

### FND Controller (my part)
![FND controller](img/fnd_block.png)

---

## 🕹️ Input Mapping

### Switch
| Switch | 0 | 1 |
|---|---|---|
| `sw0` | watch | stopwatch |
| `sw1` | sec.centisec | hour.min |
| `sw2` | normal | watch time set (cursor digit blinks) |
| `sw3` | 12 h | 24 h |
| `sw4` | | timer (overrides `sw0`) |

### Button
| Button | Stopwatch | Watch (set mode) | Timer |
|---|---|---|---|
| R | run / stop | cursor right | +1 min |
| L | clear, release lap | cursor left | start / cancel |
| U | count up / down | digit + | +10 s |
| D | lap | digit - | +10 min |

---

## 🔑 Key Implementation

### 1. Button Gating
* **One button set, three users**: the debounced buttons are ANDed with `sel_sw`, `sel_wt`, `sel_tm`, so only the active function sees a press.
* **Timer first**: `sel_tm = sw4`, `sel_sw = ~sw4 & sw0`, `sel_wt = ~sw4 & ~sw0`.

### 2. Control Unit + Datapath
* Each function is split into an FSM control unit (SystemVerilog `enum`) and a counting datapath.
* The watch has an extra `Hour_12_24` block, so the counter always runs in 24 h and only the display changes.

### 3. FND Controller Blink (my part)
* **Scan**: a 4 kHz counter walks through 8 slots (digits and dots), so each digit is refreshed every 2 ms.
* **Blink**: in set mode, the cursor digit is blanked while the watch centisecond is 50 or more, which gives a 0.5 s on / 0.5 s off blink without a separate timer.
* **Display select**: a 2:1 MUX picks sec.centisec or hour.min after the digit MUXes.

---

## ✅ Verification

| Folder | TBs | What it checks |
|---|:-:|---|
| `top` | 2 | debounce (press length, bounce), FND scan per digit |
| `01_stopwatch` | 3 | run / stop / clear, carry and borrow edges, lap |
| `02_timer` | 3 | 59:59 cap, real 10 s countdown and alarm, cancel |
| `03_watch` | 9 | set UI, cursor FSM, button priority, 1 s accuracy, minute / midnight carry, 12/24 h, blink |
| `defect_1 ~ 4` | 4 | fault injection: FND com skew (ghosting), switch chatter, press timing, reset glitch |

* Simulated at the real 100 MHz clock without scaling time down. For boundary cases the counter is preloaded just before the edge, then real ticks carry it over.
* Each folder has an `fnd_monitor.sv`. It turns the `fnd_com` / `fnd_font` pins back into a string like `12.34`, compares them with a reference model, and measures ghosting time per digit.

---

## 🚀 Troubleshooting

### First 1/100 s comes up to 10 ms early
* **Problem**: A 10 s timer ended at 9,998 ms (`tb_tm_2`).
* **Cause**: One 100 Hz tick was shared by the watch, stopwatch and timer. Depending on where in the 10 ms period you press start, the first tick can come anywhere from 0 to 10 ms later.
* **Fix**: Added `tick_gen_100hz_run` (with run and clear inputs) for the stopwatch and the timer. The watch keeps the free-running tick. The 4 kHz clock (debounce, FND scan) stays shared because its phase does not matter.
* **Two more fixes**: the timer tick now also clears on alarm (after an alarm, the first tick was 20 ns early), and a duplicate AND in the stopwatch datapath was removed (a STOP on the same clock as a tick lost the last 10 ms).
* **Result**: The first tick is exactly 10,000,000 ns after reset, after an alarm, and after cancel.

| Version | Tick structure | LUT | FF | WNS | Start to first tick |
|---|---|---:|---:|---:|---|
| Before | one 4 kHz + one shared 100 Hz | 327 | 186 | +3.22 ns | up to 10 ms early |
| **After** | shared 4 kHz + 100 Hz per function | **356** | **228** | **+3.63 ns** | **always 10 ms** |

The team agreed to spend 42 FFs (two extra tick generators) for exact timing.

---

## 📚 Lessons Learned
**Sharing has a hidden cost.** The shared tick saved a few FFs but broke the "starts from zero" behavior. Some clocks can be shared (4 kHz scan) and some cannot (100 Hz count start).

**Small errors show up in real-time TBs.** 20 ns and 10 ms offsets were invisible on the board but clear as numbers in a 100 MHz simulation.

---

## 🖥️ Environment

| Item | Detail |
|---|---|
| HDL | Verilog, SystemVerilog (FSM enum) |
| Tool | Vivado 2022.2, XSim |
| Board | Digilent Basys-3 (Artix-7 XC7A35T) |

---

## 📁 File Structure
```
04_MINI_Stopwatch_Watch_Timer/
├── Stopwatch_Watch_Timer.srcs/
│   ├── sources_1/new/
│   │   ├── stopwatch_watch.v           # top
│   │   ├── *_control_unit.sv           # stopwatch / watch / timer FSM
│   │   ├── *_datapath.v                # counters
│   │   ├── tick_gen_100hz(_run).v      # 100 Hz ticks
│   │   ├── SW2_FND_CONTROLLER.v        # FND scan + blink
│   │   └── ...                         # debounce, decoder, mux, digit splitter
│   ├── constrs_1/new/
│   │   └── stopwatch_watch.xdc
│   └── sim_1/new/
│       ├── top/                        # debounce, FND scan
│       ├── 01_stopwatch/
│       ├── 02_timer/
│       ├── 03_watch/
│       └── defect_1 ~ defect_4/        # fault injection
├── wcfg/                               # waveform configs
├── img/
├── block_diagram.pdf
├── control_unit_fsm.pdf
└── README.md
```
