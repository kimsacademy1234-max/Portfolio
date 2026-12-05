# UART Loopback + ASCII Command Decoder UVM Verification

## 📅 Project Info
* **Period**: 2026.11.25 ~ 2026.11.30 (individual)
* **DUT**: `uart_loopback_top` (UART RX with 16x oversampling, FIFO, ASCII command decoder, TX echo)
* **Tech Stack**: `SystemVerilog` `UVM 1.2` `Synopsys VCS W-2024.09` `Verdi`

---

## 📝 Overview
I took the UART receive path I designed for the [FPGA integrated system](../01_FPGA_Integrated_System/README.md) (RX, FIFO, ASCII decoder) and verified it again in UVM.
Fixed-scenario testbenches had a hard time covering random format errors, random gaps between frames, and baud mismatch, so I generated those with constrained random and used functional coverage to show what was actually exercised.
I also measured how much baud error the receiver tolerates and compared it with the number I calculated during the design.

---

## 🏗️ Testbench Architecture
![UVM environment](img/uvm_env.png)

| Design choice | Reason |
|---|---|
| seq item = **1 byte** | Driver, monitors and the loopback check stay independent of the command format. Command-level info (keyword, space, CR/LF, error type) lives in the sequence. |
| Expected values from **rx bytes only** | The DUT output is never used as the answer. If the bytes form `"/" + command + " " + CR/LF`, the command is valid and the expected output comes from a lookup table. |
| Command queue driven by **mon_rx** | mon_rx writes at the stop bit center, which is before the handshake pulse. Using mon_tx would be one frame (about 1 ms) late. |
| Sequences override `item_random()` | base, fast, slow and burst only differ in byte attributes (kind, baud_pct, interval). |

---

## 🎯 Verification Goals

| # | Goal | How |
|---|---|---|
| G1 | Every byte on RX comes back on TX unchanged | scoreboard loopback compare |
| G2 | A valid command gives handshake + one command pulse on the same clock | scoreboard command check |
| G3 | A bad command gives only an error pulse | scoreboard command check |
| G4 | G1 ~ G3 hold for frame gaps 0 ~ 65 and back-to-back frames | interval coverage + burst test |
| G5 | Find how much baud error the receiver accepts | fast / slow tests, per-error stats |

---

## 🎲 Stimulus

| Field | Distribution |
|---|---|
| Command | 6 kinds (`/get` `/set` `/btn` `/mod` `/auto` `/off`), uniform |
| Terminator | CR 40 %, LF 40 %, CRLF 20 % |
| Format | valid 70 %, 9 error kinds 30 % |
| Frame gap | 0 ~ 65 (unit 100 ns) |
| Baud error | FASTER / SLOWER, 0 ~ 10 % in 0.5 % steps |

| Error kind | Example | Expected |
|---|---|---|
| `NO_SLASH` | `get \r` | no output |
| `CHAR_MISS`, `CHAR_EXTRA`, `TYPO`, `UPPER` | `/gt`, `/gext`, `/gxt`, `/gEt` | error |
| `SPACE_MISS`, `SPACE_EXTRA` | `/get\r`, `/get  \r` | error |
| `TERM_MISS` | `/get ` then the next `/` | one error, next command still works |
| `GARBAGE` | random 1 ~ 7 bytes | judged by scoreboard |

* Typos and extra characters only use lowercase letters that appear in no command, so a typo can never turn into another valid command by accident.
* The last command of a test is never `TERM_MISS` or `GARBAGE`, because without a following command the DUT output is undefined.

---

## 📊 Functional Coverage

| Covergroup | What it counts | normal test |
|---|---|:-:|
| `cg_interval` | each frame gap 0 ~ 65 (66 bins) | 100 % |
| `cg_byte` | `/`, CR, LF, space, lowercase, uppercase | 100 % |
| `cg_out` | handshake per command (6) + error | 100 % |
| `cg_cmd` | valid/invalid x handshake/error, command x terminator | 100 % |
| `cg_err` | 10 observed error kinds x DUT result | 100 % |

* `cg_err` does not take the error type from the sequence. It re-classifies the bytes the DUT actually received (`classify_cmd()`), so it shows what the DUT got, not what the sequence meant to send.
* At the moment of the error pulse the queue only holds bytes up to the first wrong character, which is not enough to tell the error kind. So the bytes are collected until the command ends and the bin is sampled on the next byte.
* The opposite cases (valid -> error, invalid -> handshake) are DUT bugs, so they are `ignore_bins` and the scoreboard reports them as failures.

<!-- TODO: code coverage numbers (line, cond, FSM, branch, toggle) from simv.vdb / urg -->

---

## 📐 Baud Tolerance: Theory vs Measurement
`uart_rx` checks the start edge only on a tick (up to 1/16 bit late), samples 8 ticks later, then every 16 ticks. It does not check the stop bit, so the last sample that matters is the center of D7.

| Direction | Fails when (d = detect delay, 0 ~ 1/16 bit) | Theory | UVM measured |
|---|---|:-:|---|
| FASTER (TX bits shorter) | D7 sample passes the end of D7: `e > (0.5 - d) / 9` | **4.86 %** ~ 5.56 % | no fail up to 4.5 %, first fail at **5.0 %** |
| SLOWER (TX bits longer) | D7 sample lands before D7 starts: `e > (0.5 + d) / 8` | **6.25 %** ~ 7.03 % | no fail up to 6.0 %, first fail at **6.5 %** |

![Baud tolerance](img/baud_tolerance.png)

* Both measured edges fall inside the theoretical range, so the margin I calculated at design time matches the real behavior.
* Some bytes still pass beyond the limit. When neighboring bits have the same value, reading the wrong bit still gives the right answer.
* The general formula I used in the FINAL design (stop bit center at 9.5 bit, 4.61 %) is lower than both measurements, so it was a safe design target.

---

## ✅ Results

| Test | Loopback | Command check | Result |
|---|---|---|:-:|
| `normal` | 1,239 / 1,239 | 182 (pass 142, error_pass 40, fail 0) | ✅ |
| `burst` (gap 0) | 1,240 / 1,240 | 188, fail 0 | ✅ |
| `fast`, `slow` | stats per error step (above) | tolerance mode | ✅ (UVM_ERROR 0) |
| `random` (FASTER and SLOWER mixed) | same edges as above (4.5 %, 6.0 %) | tolerance mode | ✅ (UVM_ERROR 0) |

Logs for every test are in [`uart_loopback_uvm/log/`](uart_loopback_uvm/log).
<!-- TODO: log/05_burst_test.log header says 'Running test uart_slow_test' - rerun uart_burst_test and replace the log -->

---

## 🚀 Troubleshooting

### 1. Simulation time stops and the log repeats forever
* **Problem**: Simulation time froze at the first handshake and the same message printed about 1.47 million times (`sim.log` grew to 413 MB).
* **Cause**: `uart_cmd_monitor` used `wait(handshake || error)` inside `forever`. While the 1-clock pulse is high, `wait` returns immediately, and nothing in the loop advances time.
* **Fix**: Changed it to `@(posedge clk); if (handshake || error)` so it samples once per clock.
* **Result**: One pulse gives one write, and the test finishes. Now when I see the same timestamp repeating, I check for a zero-delay loop first.

### 2. Valid command reported as `CMD FAIL` (TB bug)
* **Problem**: In a 200-command run, 3 ~ 4 valid commands were reported as `CMD FAIL`, but the waveform showed the DUT was fine.
* **Cause**: For `TERM_MISS`, the error pulse is caused by the next command's `/`. The scoreboard had already received that `/`, started a new queue, then judged the error and cleared the queue. The next command lost its `/` and failed. If the next command was a bad one, the result happened to match, which hid the bug.
* **Fix**: Keep the previous queue as `prev_q` when `/` arrives, and judge a following error against `prev_q`.
* **Result**: 0 `CMD FAIL`. Since then I first check the waveform to decide whether a fail is a DUT bug or a TB bug.

---

## 📚 Lessons Learned
**Coverage 100 % only means something if you can say what was counted.** That is why `cg_err` classifies what the DUT received instead of what the sequence sent.

**Where the expected value comes from matters.** Judging only from the input bytes and a lookup table keeps DUT bugs out of the expected values.

**Theory, then measurement.** Measuring the baud tolerance in 0.5 % steps turned a design-time estimate into a number I can back up.

**TB bugs are bugs too.** Both problems above were in the testbench. How a pulse is sampled and in what order events arrive should be decided up front.

---

## 📌 Future Improvements
* Add a stop bit check to `uart_rx` and a framing error test.
* Fill the FIFO to test full / overflow (the current stimulus never fills a depth-4 FIFO).
* Report code coverage together with functional coverage.

---

## 🖥️ Environment

| Item | Detail |
|---|---|
| Language | SystemVerilog, UVM 1.2 |
| Simulator | Synopsys VCS W-2024.09-SP1 (line, cond, FSM, branch, toggle coverage enabled) |
| Waveform | Verdi W-2024.09-SP2 |
| DUT | 100 MHz, 9600 bps 8N1, 16x oversampling, FIFO RX 4 / TX 4 |

### Run
```bash
cd uart_loopback_uvm
vcs -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps -debug_access+all -kdb -lca \
    -cm line+cond+fsm+tgl+branch+assert -f filelist.f -o simv -l comp.log
./simv +UVM_TESTNAME=uart_normal_test -l sim.log   # base_uart_test / uart_fast_test / uart_slow_test / uart_burst_test
```

---

## 📁 File Structure
```
02_UART_Loopback_UVM/
├── uart_loopback_uvm/
│   ├── rtl/
│   │   ├── uart_loopback_top.sv        # DUT top
│   │   ├── uart_rx.sv                  # 16x oversampling receiver
│   │   ├── uart_tx.sv
│   │   ├── fifo.sv
│   │   ├── b_tick_gen.sv               # 9600 x 16 tick
│   │   └── 02_UART_ASCII_DECODER.sv    # command decoder
│   ├── tb/
│   │   ├── uart_package.sv             # parameters, typedefs, analysis imp declarations
│   │   └── tb_uart.sv                  # interface, seq item, sequences, driver, monitors, agents,
│   │                                   # scoreboard, coverage, env, tests, tb_uart (top)
│   ├── log/                            # 01_random ~ 05_burst test logs
│   └── filelist.f
├── img/
└── README.md
```
