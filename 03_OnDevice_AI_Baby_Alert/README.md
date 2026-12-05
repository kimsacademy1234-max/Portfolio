# Low-Power On-Device AI Baby Hazard Alert

## 📅 Project Info
* **Period**: 2026.09.22 ~ 2026.09.29 (team of 4, Team 10)
* **Target**: A single Raspberry Pi 5 that watches how close a baby is to a knife or a power outlet and alerts a parent's phone
* **My part**: training and comparing 5 detection models, the 4-state power management code, power measurement and analysis
* **Tech Stack**: `Python` `YOLO (Ultralytics)` `LiteRT / TFLite` `Raspberry Pi 5` `Google Colab`

<p align="center"><img src="img/hero_baby_outlet.png" width="320"></p>

---

## 📝 Overview
If the baby stays inside the danger radius of a knife or an outlet for 0.5 s, the board decides on its own and sends a photo and a 5 s clip to the parent's phone.
Most of the time nothing is happening, so the board only looks once every 2 s and looks faster as the danger gets closer.
Normal video never leaves the board.
My job was to choose the models, write the state machine that controls how often the model runs, and prove the power saving with measurements on the board.

---

## 🎯 States

![Four states](img/four_states_scene.png)

| State | Condition | Model / rate | CPU clock |
|---|---|---|:-:|
| 1 Idle | no baby | YOLOv8n INT8, 1 frame / 2 s | 1500 MHz |
| 2 Watch | baby, hazard far | YOLO11n FP32, 5 FPS, motion gating | 1500 MHz |
| 3 Caution | distance < radius x 2 | YOLO11n FP32, 15 FPS | 2400 MHz |
| 4 Alert | inside radius for 0.5 s | YOLO11n FP32, 30 FPS, phone alert | 2400 MHz |

---

## 🔑 Key Implementation

### 1. Model Selection (fix the criteria, then compare)

| Step | Changed | Fixed | Result |
|---|---|---|---|
| Epoch | 60, 80, 100, 120 | data, input 320, train settings | **120** (mean mAP50-95 0.873, no overfitting) |
| Rotation aug | ±10, 15, 25, 30° | epoch 80 | **±10°** (best on all 4 classes) |
| Model | YOLO11n, YOLO26n, YOLOv8n, YOLOv10n, SSDLite | 120 epoch, ±10° | idle **YOLOv8n INT8**, alert **YOLO11n FP32** |

* Epoch and rotation do not change the network structure, so speed and power stay the same. I compared them on accuracy only.
* Overfitting check: val loss stayed almost flat (+1.3 %), and val - train loss was negative after warm-up.
* No model won clearly on both accuracy and power, so I split the roles: idle uses the lowest-power model (2.32 W, 29 mJ per inference) and alert uses the one with the best knife accuracy.

### 2. 4-State Power Management
> Power = idle power + camera power + **inferences per second x energy per inference**

| Method | Reduces | How |
|---|---|---|
| State machine | inferences / s | 1 frame per 2 s up to 30 FPS depending on danger |
| Motion gating | inferences / s | if less than 0.6 % of pixels changed, skip inference and reuse the last result (never skipped in danger states; longest gap 0.13 s < 0.5 s alert window) |
| Clock per state | energy / inference | 1500 MHz for idle and watch, 2400 MHz for caution and alert |

![Average power per stage](img/q4_stage_power.png)

| Scene (45 s avg, W) | Two modes | 3 states | 4 states | **Final** | Saving |
|---|---:|---:|---:|---:|---:|
| Baby still | 4.61 | 1.87 | 1.87 | **1.70** | -63 % |
| Baby moving | 4.18 | 2.66 | 2.31 | **2.06** | -51 % |
| Alert near knife | 5.05 | 2.82 | 2.56 | **2.28** | -55 % |
| **Average** | **4.61** | 2.45 | 2.25 | **2.01** | **-56 %** |

* Why 2400 MHz in the danger states: running everything at 1500 MHz saves only 0.06 W (3 %), but 2400 MHz makes inference 26 % faster (33.4 -> 26.5 ms). In danger, speed wins.

![Gating before / after](img/gating_before_after.png)

### 3. Power Measurement
* Read the Pi 5 PMIC with `vcgencmd pmic_read_adc` and summed voltage x current over every rail.
* `power_bench.py` measures each model under real camera load; the 4-stage comparison ran the same scenes for the same time.
* Models run in a random order each round, with warm-up discarded, a cool-down between models, and idle power measured before and after to catch background noise.

---

## 🚀 Troubleshooting

### INT8 used more energy than FP32
![First board test, FP32 vs INT8](img/int8_first_board_0923.png)

* **Problem**: I expected INT8 to save power, but on the first board test (9/23) INT8 was 2.08x slower and used 28 % more energy per inference (FP32 204 mJ, INT8 262 mJ).
* **Cause**: Turning the XNNPACK delegate on and off for the same model showed it sped up FP32 by 2.54x but slowed INT8 by 17 %. The model's tensors were correctly int8, so the problem was how the TFLite 2.15 runtime handled INT8.
* **Fix**: Switched to LiteRT 2.2 with a one-line import change. No retraining, no code change. INT8 inference got 2.3 ~ 2.8x faster.
* **Result**: On the second board test (9/28), INT8 was about 2x faster than FP32, average power dropped 46 %, and energy per inference was about a quarter. That made INT8 usable for the idle model.

---

## 📚 Lessons Learned
**Low power means energy per task, not watts.** INT8 drew less power at any moment, but took twice as long, so it used more energy.

**Check predictions with measurements.** "INT8 saves power" turned out to depend on the runtime. I narrowed it down by changing one variable at a time.

**Change one thing at a time.** Epoch, rotation and model were each changed alone, with the fixed conditions written down.

**Software can be a state machine too.** Only working when needed (states, gating, clock) saved as much power as making the model smaller.

---

## 🖥️ Environment

| Item | Detail |
|---|---|
| Board | Raspberry Pi 5, USB webcam 640 x 480 @ 30 FPS |
| Training | Google Colab (GPU), Ultralytics, input 320 x 320, 4 classes (baby, adult, knife, outlet) |
| Data | 1,111 train / 227 test images (shot and labeled by the team) |
| Inference | LiteRT 2.2 (`.tflite` FP32 / INT8) |
| Alert / UI | ntfy phone push, Flask web dashboard |

---

## 📁 File Structure
```
03_OnDevice_AI_Baby_Alert/
├── code/
│   ├── power_bench.py     # per-model power benchmark on the Pi 5 (PMIC, camera load)
│   └── plot_power.py      # energy vs mAP plots
├── img/
└── README.md
```
The full team code is in a private team repository. Only the scripts I wrote are included here.
