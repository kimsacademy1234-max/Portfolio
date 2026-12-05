# -*- coding: utf-8 -*-
"""
라즈베리파이 5 — 5개 모델 × FP32/INT8 실사용 전력 측정

측정하는 것 (실사용 조건)
    카메라를 켜고 30fps 로 들어오는 영상을 모델이 처리하는 동안의
        - mean Latency : 사진 1장 처리 시간 (전처리 + 추론 + 후처리, ms)
        - 평균 전력    : 보드 소비 전력 (W, vcgencmd pmic_read_adc)
    빠른 모델은 다음 프레임이 올 때까지 쉬므로 평균 전력이 낮아진다 = 실제로 켜 둘 때의 전력.

공정성 장치
    - 10개 모델 순서를 라운드마다 무작위로 섞어 2라운드 반복 (발열이 한 모델에 몰리지 않게)
    - 모델마다 워밍업 10초는 버리고 60초 측정
    - 모델 사이 30초 쿨다운 + CPU 온도가 기준 이하로 내려갈 때까지 대기
    - 시작 전 · 끝난 뒤 유휴 전력(카메라만 켜고 추론 없음)을 재서 배경 작업 오염을 확인
    - 온도 · CPU 클럭 · 쓰로틀링 여부를 함께 기록

실행 (Team10 저장소 폴더에서)
    source ~/work/env/bin/activate
    pip install ai-edge-litert opencv-python        # 처음 한 번
    python3 power_bench.py                            # 기본: 5-model 폴더, 60초 × 2라운드
    python3 power_bench.py --seconds 60 --rounds 2 --cooldown 30
    python3 power_bench.py --only yolo11n,SSDLite320  # 일부 모델만
    python3 power_bench.py --quick                    # 동작 확인용 (10초 × 1라운드)

결과 (results_<날짜_시각>/ 폴더)
    samples.csv   1초마다 전력 표본 (구간 이름 · 라운드 · W · 온도)
    runs.csv      모델 × 라운드별 결과
    summary.csv   모델별 평균 (라운드 평균 ± 흔들림)
    energy_vs_map50-95.png 1시간 사용 에너지(Wh) 대 mAP50-95 — 고성능 모드 모델 고르기
    energy_vs_map50.png    1시간 사용 에너지(Wh) 대 mAP50    — 대기 모드 모델 고르기
    scene_start.jpg / scene_end.jpg   측정 장면 (장면이 바뀌지 않았는지 확인용)
"""
import argparse
import csv
import glob
import os
import random
import re
import subprocess
import sys
import threading
import time

import numpy as np
import cv2

try:
    import ai_edge_litert
    import ai_edge_litert.interpreter as tflite
    ENGINE = "LiteRT %s" % getattr(ai_edge_litert, "__version__", "")
except ImportError:
    print("추론 엔진 LiteRT 가 없습니다 :  pip install ai-edge-litert")
    sys.exit(1)

# ─────────────────────────────────────────────────────────────
#  설정
# ─────────────────────────────────────────────────────────────
ap = argparse.ArgumentParser(description="5개 모델 × FP32/INT8 실사용 전력 측정")
ap.add_argument("--model-dir", default="", help="모델 폴더 (기본: ./5-model 또는 ../5-model)")
ap.add_argument("--seconds", type=float, default=60, help="모델당 측정 시간(초)")
ap.add_argument("--warmup", type=float, default=10, help="측정 전 버리는 시간(초)")
ap.add_argument("--rounds", type=int, default=2, help="라운드 수 (라운드마다 순서를 섞음)")
ap.add_argument("--cooldown", type=float, default=30, help="모델 사이 쉬는 시간(초)")
ap.add_argument("--temp-max", type=float, default=55.0, help="이 온도(°C) 이하로 식을 때까지 대기")
ap.add_argument("--idle", type=float, default=30, help="시작 전 · 끝난 뒤 유휴 전력 측정 시간(초)")
ap.add_argument("--threads", type=int, default=4)
ap.add_argument("--conf", type=float, default=0.40)
ap.add_argument("--iou", type=float, default=0.45)
ap.add_argument("--only", default="", help="쉼표로 구분한 모델 폴더 이름만 측정 (예: yolo11n,SSDLite320)")
ap.add_argument("--power-interval", type=float, default=0.2,
                help="전력 표본 평균 간격(초). 간격을 0.5~1.5배로 무작위로 흔들어 카메라 프레임 주기와 동기화되는 것을 막는다")
ap.add_argument("--seed", type=int, default=0, help="순서 섞기 난수 시드 (같으면 같은 순서)")
ap.add_argument("--no-wait", action="store_true", help="시작 전 Enter 대기 없이 바로 시작")
ap.add_argument("--quick", action="store_true", help="동작 확인용: 10초 × 1라운드, 쿨다운 5초")
ap.add_argument("--out", default="", help="결과 폴더 (기본 results_<시각>)")
args = ap.parse_args()
if args.quick:      # 직접 지정한 값은 그대로 두고, 기본값인 것만 짧게 바꾼다
    for k, v in (("seconds", 10), ("warmup", 3), ("rounds", 1), ("cooldown", 5), ("idle", 5)):
        if getattr(args, k) == ap.get_default(k):
            setattr(args, k, v)

# 폴더 이름 -> 발표용 이름 (그래프 · 표에 쓰는 이름)
DISPLAY = {"yolo11n": "YOLO11n", "yolov26n": "YOLO26n", "yolo8vn": "YOLOv8n",
           "yolo10n": "YOLOv10n", "SSDLite320": "SSDLite-MBv3"}
CAM_W, CAM_H, CAM_FPS = 640, 480, 30
# Colab 정확도 (시험 사진 227장, .tflite 기준) — 결과표에 함께 적는다
ACCURACY = {
    ("YOLO11n", "FP32"): (0.979, 0.818), ("YOLO11n", "INT8"): (0.937, 0.709),
    ("YOLO26n", "FP32"): (0.972, 0.811), ("YOLO26n", "INT8"): (0.920, 0.693),
    ("YOLOv8n", "FP32"): (0.977, 0.817), ("YOLOv8n", "INT8"): (0.902, 0.686),
    ("YOLOv10n", "FP32"): (0.977, 0.819), ("YOLOv10n", "INT8"): (0.913, 0.709),
    ("SSDLite-MBv3", "FP32"): (0.984, 0.758), ("SSDLite-MBv3", "INT8"): (0.982, 0.729),
}
TABLE_ORDER = ["YOLO11n", "YOLO26n", "YOLOv8n", "YOLOv10n", "SSDLite-MBv3"]
SUBJECT, DANGER = 0, (2, 3)


# ─────────────────────────────────────────────────────────────
#  모델 찾기  (5-model/<폴더>/<이름>_fp32.tflite, _int8.tflite)
# ─────────────────────────────────────────────────────────────
def find_models():
    cands = [args.model_dir] if args.model_dir else ["5-model", "../5-model", os.path.expanduser("~/Team10/5-model")]
    root = next((c for c in cands if c and os.path.isdir(c)), None)
    if root is None:
        print("모델 폴더를 찾지 못했습니다. --model-dir 로 지정하세요 (찾아본 곳: %s)" % cands)
        sys.exit(1)
    only = {s.strip() for s in args.only.split(",") if s.strip()}
    found = []
    for d in sorted(os.listdir(root)):
        if only and d not in only:
            continue
        for prec in ("fp32", "int8"):
            fs = glob.glob(os.path.join(root, d, "*_%s.tflite" % prec))
            if len(fs) == 1:
                found.append({"folder": d, "name": DISPLAY.get(d, d), "prec": prec.upper(), "path": fs[0]})
            elif len(fs) > 1:
                print("[주의] %s 에 %s 파일이 여러 개라 건너뜁니다: %s" % (d, prec, fs))
    if not found:
        print("측정할 모델이 없습니다 (%s)" % root)
        sys.exit(1)
    return root, found


# ─────────────────────────────────────────────────────────────
#  모델 실행 (detect_baby.py 의 Detector 와 같은 전처리 · 후처리)
# ─────────────────────────────────────────────────────────────
def letterbox(img, size):
    h, w = img.shape[:2]
    r = min(size / w, size / h)
    nw, nh = int(w * r), int(h * r)
    resized = cv2.resize(img, (nw, nh))
    px, py = (size - nw) // 2, (size - nh) // 2
    padded = cv2.copyMakeBorder(resized, py, size - nh - py, px, size - nw - px,
                                cv2.BORDER_CONSTANT, value=(114, 114, 114))
    return padded, r, px, py


class Detector:
    """YOLO(출력 1개) 와 SSDLite(출력 2개: boxes + scores) 를 같은 방식으로 부른다."""

    def __init__(self, path):
        self.itp = tflite.Interpreter(model_path=path, num_threads=args.threads)
        self.itp.allocate_tensors()
        self.inp = self.itp.get_input_details()[0]
        self.outs = self.itp.get_output_details()
        shape = list(self.inp["shape"])
        self.nchw = (shape[1] == 3)
        self.size = shape[2] if self.nchw else shape[1]
        # ssd : 출력 2개(boxes + scores) / e2e : 출력 (1, 300, 6) = NMS 가 모델 안에 들어간 YOLO
        #       (YOLO26n · YOLOv10n FP32) / yolo : 출력 (1, 4+클래스, N) = NMS 필요
        if len(self.outs) >= 2:
            self.kind = "ssd"
        elif list(self.outs[0]["shape"])[-1] == 6:
            self.kind = "e2e"
        else:
            self.kind = "yolo"
        self.in_int = self.inp["dtype"] in (np.int8, np.uint8)
        self.in_q = self.inp.get("quantization", (0.0, 0))
        self.box_idx = None
        self.normalized = None

    def __call__(self, frame):
        H, W = frame.shape[:2]
        rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
        if self.kind == "ssd":                      # SSDLite: letterbox 없이 늘린다 (학습 때와 같게)
            img = cv2.resize(rgb, (self.size, self.size))
            meta = (self.size / W, self.size / H, 0, 0)
        else:
            img, r, px, py = letterbox(rgb, self.size)
            meta = (r, r, px, py)
        x = img.astype(np.float32) / 255.0
        if self.in_int:                             # 입력까지 정수인 모델 (SSDLite INT8)
            s, z = self.in_q
            info = np.iinfo(self.inp["dtype"])
            x = np.clip(np.round(x / (s if s else 1.0) + z), info.min, info.max).astype(self.inp["dtype"])
        x = np.expand_dims(x, 0)
        if self.nchw:
            x = np.transpose(x, (0, 3, 1, 2))
        self.itp.set_tensor(self.inp["index"], np.ascontiguousarray(x))
        self.itp.invoke()
        outs = []
        for d in self.outs:
            o = self.itp.get_tensor(d["index"])
            if d["dtype"] in (np.int8, np.uint8):
                s, z = d.get("quantization", (0.0, 0))
                o = (o.astype(np.float32) - z) * s
            outs.append(o[0])
        return self._post(outs, meta, (H, W))

    def _post(self, outs, meta, hw):
        S = self.size
        if self.kind == "yolo":
            raw = outs[0]
            if raw.shape[0] < raw.shape[1]:
                raw = raw.T
            sc = raw[:, 4:]
            conf, cls = sc.max(axis=1), sc.argmax(axis=1)
            b = raw[:, :4].copy()
            if self.normalized is None and (conf >= args.conf).any():
                self.normalized = bool(np.abs(b[conf >= args.conf]).max() <= 2.0)
            if self.normalized is not False:
                b *= S
            b = np.stack([b[:, 0] - b[:, 2] / 2, b[:, 1] - b[:, 3] / 2,
                          b[:, 0] + b[:, 2] / 2, b[:, 1] + b[:, 3] / 2], axis=1)
        elif self.kind == "e2e":
            o = outs[0]
            conf, cls = o[:, 4], o[:, 5].astype(np.int64)
            b = o[:, :4].copy()
            if self.normalized is None and (conf >= args.conf).any():
                self.normalized = bool(np.abs(b[conf >= args.conf]).max() <= 2.0)
            if self.normalized is not False:
                b *= S
        else:
            if self.box_idx is None:
                ok = [((a[:, 2] >= a[:, 0]) & (a[:, 3] >= a[:, 1])).mean() for a in outs[:2]]
                self.box_idx = int(np.argmax(ok))
            b = outs[self.box_idx] * S
            sc = outs[1 - self.box_idx]
            conf, cls = sc.max(axis=1), sc.argmax(axis=1)
        m = conf > args.conf
        if not m.any():
            return []
        b, conf, cls = b[m], conf[m], cls[m]
        xywh = np.stack([b[:, 0], b[:, 1], b[:, 2] - b[:, 0], b[:, 3] - b[:, 1]], axis=1)
        if self.kind == "e2e":
            return [int(c) for c in cls]
        keep = cv2.dnn.NMSBoxesBatched(xywh.tolist(), conf.tolist(), cls.tolist(), args.conf, args.iou)
        return [int(cls[i]) for i in np.array(keep).flatten()]      # 전력 측정에는 클래스만 쓴다


# ─────────────────────────────────────────────────────────────
#  보드 상태 읽기 (vcgencmd)
# ─────────────────────────────────────────────────────────────
def _vc(*cmd):
    try:
        return subprocess.run(["vcgencmd", *cmd], capture_output=True, text=True, timeout=3).stdout
    except Exception:
        return ""


def read_power():
    """PMIC 의 레일별 전압 × 전류를 더한 보드 전력(W). 못 읽으면 None."""
    out = _vc("pmic_read_adc")
    amps, volts = {}, {}
    for m in re.finditer(r"(\S+?)_([AV])\s+\w+\(\d+\)=([\d.]+)[AV]", out):
        (amps if m.group(2) == "A" else volts)[m.group(1)] = float(m.group(3))
    w = sum(a * volts[n] for n, a in amps.items() if n in volts)
    return w if w > 0 else None


def cpu_temp():
    try:
        with open("/sys/class/thermal/thermal_zone0/temp") as f:
            return int(f.read().strip()) / 1000.0
    except OSError:
        return None


def arm_clock_mhz():
    m = re.search(r"=(\d+)", _vc("measure_clock", "arm"))
    return int(m.group(1)) / 1e6 if m else None


def throttled():
    m = re.search(r"=(0x[0-9a-fA-F]+)", _vc("get_throttled"))
    return m.group(1) if m else ""


# ─────────────────────────────────────────────────────────────
#  카메라 : 별도 스레드가 30fps 로 계속 읽고 '최신 프레임' 만 남긴다
#    측정 루프는 새 프레임이 올 때마다 한 장 처리한다 = 실사용과 같은 30fps 페이스.
#    모델이 33ms 보다 빠르면 다음 프레임까지 쉬고(전력 ↓), 느리면 중간 프레임을 건너뛴다.
# ─────────────────────────────────────────────────────────────
class Camera:
    def __init__(self):
        self.cap = cv2.VideoCapture(0)
        self.cap.set(cv2.CAP_PROP_FOURCC, cv2.VideoWriter_fourcc(*"MJPG"))
        self.cap.set(cv2.CAP_PROP_FRAME_WIDTH, CAM_W)
        self.cap.set(cv2.CAP_PROP_FRAME_HEIGHT, CAM_H)
        self.cap.set(cv2.CAP_PROP_FPS, CAM_FPS)
        self.cap.set(cv2.CAP_PROP_BUFFERSIZE, 1)
        if not self.cap.isOpened():
            print("카메라를 열 수 없습니다.")
            sys.exit(1)
        self.frame, self.seq, self.stop = None, 0, False
        self.cond = threading.Condition()
        threading.Thread(target=self._run, daemon=True).start()

    def _run(self):
        while not self.stop:
            ok, f = self.cap.read()
            if not ok:
                time.sleep(0.01)
                continue
            with self.cond:
                self.frame, self.seq = f, self.seq + 1
                self.cond.notify_all()

    def next(self, last_seq, timeout=1.0):
        """last_seq 보다 새 프레임이 올 때까지 기다렸다가 (seq, frame) 을 돌려준다."""
        with self.cond:
            self.cond.wait_for(lambda: self.seq > last_seq, timeout=timeout)
            return self.seq, self.frame

    def close(self):
        self.stop = True
        time.sleep(0.1)
        self.cap.release()


# ─────────────────────────────────────────────────────────────
#  전력 스레드 : 약 0.2초(무작위)마다 읽어 '지금 구간' 이름과 함께 기록
# ─────────────────────────────────────────────────────────────
_power_rng = random.Random()     # 순서 섞기 시드와 분리


class PowerLogger:
    def __init__(self, csv_path):
        self.phase, self.round, self.recording = "setup", 0, False
        self.samples = []        # (time, phase, round, W, temp) — recording 중인 것만
        self.stop = False
        self.f = open(csv_path, "w", newline="", encoding="utf-8")
        self.wr = csv.writer(self.f)
        self.wr.writerow(["timestamp", "elapsed_s", "phase", "round", "recording", "power_w", "cpu_temp_c"])
        self.t0 = time.time()
        threading.Thread(target=self._run, daemon=True).start()

    def _run(self):
        while not self.stop:
            t = time.time()
            w = read_power()
            if w is not None:
                temp = cpu_temp()
                self.wr.writerow([time.strftime("%Y-%m-%d %H:%M:%S"), round(t - self.t0, 2), self.phase,
                                  self.round, int(self.recording), round(w, 4), temp])
                self.f.flush()
                if self.recording:
                    self.samples.append((t, self.phase, self.round, w, temp))
            # 고정 1초 간격은 20fps(50ms) 프레임 주기의 정확한 배수라 표본이 늘 같은 위상(추론 중 / 쉬는 중)에만
            # 찍혀 평균이 크게 치우친다. 간격을 짧게, 무작위로 흔들어 위상을 고르게 섞는다.
            iv = args.power_interval * _power_rng.uniform(0.5, 1.5)
            time.sleep(max(0.0, iv - (time.time() - t)))

    def window(self, phase, rnd):
        return [s[3] for s in self.samples if s[1] == phase and s[2] == rnd]

    def close(self):
        self.stop = True
        time.sleep(0.2)
        self.f.close()


# ─────────────────────────────────────────────────────────────
#  측정 구간들
# ─────────────────────────────────────────────────────────────
def measure_idle(cam, pw, label, seconds):
    """카메라만 켜고(프레임은 계속 받음) 추론하지 않는 상태의 전력."""
    print("\n[유휴] %s — %.0f초 (카메라만 켜고 추론 없음)" % (label, seconds))
    pw.phase, pw.round, pw.recording = label, 0, True
    seq, t_end = 0, time.time() + seconds
    while time.time() < t_end:
        seq, _ = cam.next(seq)
    pw.recording = False
    ws = pw.window(label, 0)
    mean = float(np.mean(ws)) if ws else None
    print("       평균 %s W (표본 %d)" % ("%.3f" % mean if mean else "-", len(ws)))
    return mean, len(ws)


def cool_down(sec):
    t_end = time.time() + sec
    while time.time() < t_end:
        time.sleep(0.5)
    t_wait = time.time()
    while (cpu_temp() or 0) > args.temp_max and time.time() - t_wait < 180:
        time.sleep(2)
    t = cpu_temp()
    print("       쿨다운 끝  온도 %s°C" % ("%.1f" % t if t else "-"))


def measure_model(cam, pw, m, rnd):
    label = "%s %s" % (m["name"], m["prec"])
    det = Detector(m["path"])
    # 워밍업 : 버리는 구간 (클럭 · 캐시 안정)
    pw.phase, pw.round, pw.recording = label, rnd, False
    seq, t_end = 0, time.time() + args.warmup
    while time.time() < t_end:
        seq, f = cam.next(seq)
        det(f)
    # 측정
    temp0, clk_list, lat, n_det, n_sub, n_dng = cpu_temp(), [], [], 0, 0, 0
    pw.recording = True
    t0 = time.time()
    t_end = t0 + args.seconds
    n_clk_next = t0
    while time.time() < t_end:
        seq, f = cam.next(seq)
        s = time.perf_counter()
        cls = det(f)
        lat.append((time.perf_counter() - s) * 1000.0)
        n_det += len(cls)
        n_sub += any(c == SUBJECT for c in cls)
        n_dng += any(c in DANGER for c in cls)
        if time.time() >= n_clk_next:              # 클럭은 5초마다 (vcgencmd 도 CPU 를 조금 쓴다)
            clk_list.append(arm_clock_mhz())
            n_clk_next += 5
    dur = time.time() - t0
    pw.recording = False
    ws = pw.window(label, rnd)
    lat = np.array(lat)
    n = len(lat)
    r = {
        "round": rnd, "model": m["name"], "precision": m["prec"], "file": os.path.basename(m["path"]),
        "kind": det.kind,
        "frames": n, "proc_fps": round(n / dur, 2) if dur else 0,
        "mean_latency_ms": round(float(lat.mean()), 2) if n else None,
        "median_latency_ms": round(float(np.median(lat)), 2) if n else None,
        "p95_latency_ms": round(float(np.percentile(lat, 95)), 2) if n else None,
        "busy_pct": round(100.0 * float(lat.sum()) / 1000.0 / dur, 1) if dur else None,
        "mean_power_w": round(float(np.mean(ws)), 4) if ws else None,
        "std_power_w": round(float(np.std(ws)), 4) if ws else None,
        "power_samples": len(ws),
        "energy_per_frame_mJ": round(float(np.mean(ws)) * 1000.0 / (n / dur), 1) if ws and n else None,
        "dets_per_frame": round(n_det / n, 2) if n else None,
        "baby_frame_pct": round(100.0 * n_sub / n, 1) if n else None,
        "danger_frame_pct": round(100.0 * n_dng / n, 1) if n else None,
        "temp_start_c": temp0, "temp_end_c": cpu_temp(),
        "arm_clock_min_mhz": min(c for c in clk_list if c) if any(clk_list) else None,
        "throttled": throttled(),
    }
    print("  %-22s  %6.1f ms  %5.1f fps  CPU %4.0f%%  %s W  (표본 %d, 온도 %s→%s°C, 검출 %.1f/장, %s)" % (
        label, r["mean_latency_ms"] or 0, r["proc_fps"], r["busy_pct"] or 0,
        "%.3f" % r["mean_power_w"] if r["mean_power_w"] else "-", r["power_samples"],
        r["temp_start_c"], r["temp_end_c"], r["dets_per_frame"] or 0, r["throttled"]))
    del det
    return r


# ─────────────────────────────────────────────────────────────
#  요약 · 그래프
# ─────────────────────────────────────────────────────────────
def summarize(runs, idle, out_dir):
    keys = []
    for r in runs:
        k = (r["model"], r["precision"])
        if k not in keys:
            keys.append(k)
    rows = []
    for k in keys:
        rs = [r for r in runs if (r["model"], r["precision"]) == k]
        def mean_sd(f):
            v = [r[f] for r in rs if r[f] is not None]
            return (float(np.mean(v)), float(np.std(v))) if v else (None, None)
        lat, lat_sd = mean_sd("mean_latency_ms")
        pw, pw_sd = mean_sd("mean_power_w")
        fps, _ = mean_sd("proc_fps")
        busy, _ = mean_sd("busy_pct")
        mj, _ = mean_sd("energy_per_frame_mJ")
        rows.append({"model": k[0], "precision": k[1], "rounds": len(rs),
                     "mean_latency_ms": round(lat, 2) if lat else None,
                     "latency_sd_ms": round(lat_sd, 2) if lat_sd is not None else None,
                     "mean_power_w": round(pw, 4) if pw else None,
                     "power_sd_w": round(pw_sd, 4) if pw_sd is not None else None,
                     "power_over_idle_w": round(pw - idle, 4) if (pw and idle) else None,
                     "proc_fps": round(fps, 2) if fps else None,
                     "busy_pct": round(busy, 1) if busy else None,
                     "energy_per_frame_mJ": round(mj, 1) if mj else None,
                     "energy_wh_per_hour": round(pw, 4) if pw else None,     # 1시간 켜 둘 때 Wh = 평균 W
                     "map50": ACCURACY.get(k, (None, None))[0],
                     "map50_95": ACCURACY.get(k, (None, None))[1]})
    with open(os.path.join(out_dir, "summary.csv"), "w", newline="", encoding="utf-8") as f:
        wr = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        wr.writeheader()
        wr.writerows(rows)
    return rows


def write_table(rows, idle0, idle1, out_dir):
    """README 에 그대로 붙일 수 있는 결과표 (results_table.md)."""
    by = {(r["model"], r["precision"]): r for r in rows}
    base = by.get(("YOLO11n", "FP32"), {}).get("mean_latency_ms")
    models = [m for m in TABLE_ORDER if any(k[0] == m for k in by)] + \
             sorted({k[0] for k in by} - set(TABLE_ORDER))
    L = ["| 모델 | 정밀도 | mAP50 | mAP50-95 | mean Latency | 평균 전력 | YOLO11n 대비 시간 |",
         "|:---|:---:|---:|---:|---:|---:|---:|"]
    for m in models:
        for prec in ("FP32", "INT8"):
            r = by.get((m, prec))
            if not r:
                continue
            a50, a95 = ACCURACY.get((m, prec), (None, None))
            lat, pw = r["mean_latency_ms"], r["mean_power_w"]
            rel = ("1.00 (기준)" if (m, prec) == ("YOLO11n", "FP32")
                   else ("%.2f" % (lat / base)) if (lat and base) else "")
            L.append("| %s | %s | %s | %s | %s | %s | %s |" % (
                m, prec, "%.3f" % a50 if a50 else "", "%.3f" % a95 if a95 else "",
                "%.1f ms" % lat if lat else "", "%.3f W" % pw if pw else "", rel))
    L.append("")
    L.append("+ 유휴 전력 (카메라만 켜고 추론 없음) : 시작 %s W / 끝 %s W"
             % ("%.3f" % idle0 if idle0 else "-", "%.3f" % idle1 if idle1 else "-"))
    L.append("+ 측정 : 라즈베리파이 5, LiteRT %d스레드, 카메라 %dx%d@%dfps, 모델당 %.0f초 × %d라운드 평균"
             % (args.threads, CAM_W, CAM_H, CAM_FPS, args.seconds, args.rounds))
    path = os.path.join(out_dir, "results_table.md")
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(L) + "\n")
    print("\n".join(L))
    print("[결과표] 저장 :", path)


def plot(rows, idle, out_dir):
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
    except ImportError:
        print("[그래프] matplotlib 이 없어 건너뜁니다. PC 에서 plot_power.py summary.csv 로 그리세요.")
        return
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from plot_power import draw
    sub = ("LiteRT · %d threads · camera %dx%d@%dfps · %.0fs x %d rounds"
           % (args.threads, CAM_W, CAM_H, CAM_FPS, args.seconds, args.rounds))
    draw(rows, idle, os.path.join(out_dir, "energy_vs_map50-95.png"), sub, metric="map50_95")  # 고성능 모드
    draw(rows, idle, os.path.join(out_dir, "energy_vs_map50.png"), sub, metric="map50")        # 대기 모드


# ─────────────────────────────────────────────────────────────
#  메인
# ─────────────────────────────────────────────────────────────
def main():
    root, models = find_models()
    if read_power() is None:
        print("vcgencmd 로 전력을 읽지 못했습니다 (라즈베리파이 5 에서만 됩니다).")
        sys.exit(1)
    out_dir = args.out or time.strftime("results_%Y%m%d_%H%M%S")
    os.makedirs(out_dir, exist_ok=True)

    n_run = len(models) * args.rounds
    est = n_run * (args.warmup + args.seconds + args.cooldown) + 2 * args.idle
    print("추론 엔진 : %s (XNNPACK 자동) / 스레드 %d" % (ENGINE, args.threads))
    print("모델      : %d개 (%s)" % (len(models), root))
    for m in models:
        print("            %-14s %s  %s" % (m["name"], m["prec"], m["path"]))
    print("측정      : 모델당 워밍업 %.0f초 + 측정 %.0f초, %d라운드, 쿨다운 %.0f초 (%.0f°C 이하)"
          % (args.warmup, args.seconds, args.rounds, args.cooldown, args.temp_max))
    print("예상 시간 : 약 %.0f분" % (est / 60))
    print("결과 폴더 :", out_dir)

    cam = Camera()
    _, f = cam.next(0, timeout=5.0)            # 첫 프레임이 오는지 확인
    if f is None:
        print("카메라에서 영상이 오지 않습니다. 연결(USB)과 /dev/video0 을 확인하세요.")
        cam.close()
        sys.exit(1)
    if not args.no_wait:
        print("\n카메라 앞에 아기 인형 · 칼 · 콘센트를 놓고, 측정 중에는 움직이지 마세요.")
        print("데스크톱 화면은 끄고(SSH 권장), 다른 프로그램은 닫아 주세요.")
        input("준비되면 Enter ... ")
    _, f = cam.next(0)
    cv2.imwrite(os.path.join(out_dir, "scene_start.jpg"), f)

    pw = PowerLogger(os.path.join(out_dir, "samples.csv"))
    idle0, _ = measure_idle(cam, pw, "idle_before", args.idle)

    runs = []
    rng = random.Random(args.seed)
    try:
        for rnd in range(1, args.rounds + 1):
            order = models[:]
            rng.shuffle(order)
            print("\n══ 라운드 %d / %d  순서: %s" % (rnd, args.rounds,
                                                  ", ".join("%s %s" % (m["name"], m["prec"]) for m in order)))
            for i, m in enumerate(order):
                runs.append(measure_model(cam, pw, m, rnd))
                with open(os.path.join(out_dir, "runs.csv"), "w", newline="", encoding="utf-8") as fo:
                    wr = csv.DictWriter(fo, fieldnames=list(runs[0].keys()))
                    wr.writeheader()
                    wr.writerows(runs)          # 모델 하나 끝날 때마다 저장 (중간에 멈춰도 남음)
                if not (rnd == args.rounds and i == len(order) - 1):
                    cool_down(args.cooldown)
    except KeyboardInterrupt:
        print("\n중단했습니다. 여기까지의 결과로 요약합니다.")

    idle1, _ = measure_idle(cam, pw, "idle_after", args.idle)
    _, f = cam.next(0)
    cv2.imwrite(os.path.join(out_dir, "scene_end.jpg"), f)
    pw.close()
    cam.close()
    if not runs:
        return

    idle = np.mean([v for v in (idle0, idle1) if v]) if (idle0 or idle1) else None
    rows = summarize(runs, idle, out_dir)

    print("\n" + "=" * 78)
    print(" 결과 요약 (라운드 평균)   유휴 전력: 시작 %s W / 끝 %s W"
          % ("%.3f" % idle0 if idle0 else "-", "%.3f" % idle1 if idle1 else "-"))
    if idle0 and idle1 and abs(idle1 - idle0) / idle0 > 0.10:
        print("  !! 시작과 끝의 유휴 전력이 10% 넘게 다릅니다. 배경 작업이 바뀌었을 수 있습니다.")
    print("=" * 78)
    print("  %-14s %-5s %12s %11s %11s %8s %7s" % ("모델", "정밀도", "Latency(ms)", "평균 W", "유휴 대비", "FPS", "CPU%"))
    for r in sorted(rows, key=lambda x: (x["mean_power_w"] or 0)):
        print("  %-14s %-5s %8.1f±%-4.1f %7.3f±%.3f %+10.3f %8.1f %7.0f" % (
            r["model"], r["precision"], r["mean_latency_ms"] or 0, r["latency_sd_ms"] or 0,
            r["mean_power_w"] or 0, r["power_sd_w"] or 0, r["power_over_idle_w"] or 0,
            r["proc_fps"] or 0, r["busy_pct"] or 0))
    thr = sorted({r["throttled"] for r in runs})
    print("  쓰로틀링 플래그 : %s  (0x0 이면 정상)" % ", ".join(thr))
    print("  결과 폴더       :", out_dir)
    print()
    write_table(rows, idle0, idle1, out_dir)
    plot(rows, idle, out_dir)


if __name__ == "__main__":
    main()
