# -*- coding: utf-8 -*-
"""에너지 대 정확도 산점도 두 장 — 가로: 1시간 사용 에너지(Wh), 세로: 정확도.

    energy_vs_map50-95.png : 세로 mAP50-95  → 고성능 모드 모델 고르기 (위치 정확도)
    energy_vs_map50.png    : 세로 mAP50     → 대기 모드 모델 고르기 (찾기 성능)

    왼쪽 위 = 전기는 적게 쓰고 정확한 모델 (좋음)
    같은 모델 = 같은 색,  FP32 = 동그라미(●),  INT8 = 세모(▲)
    같은 모델의 FP32 와 INT8 은 가는 선으로 잇는다 (양자화로 어디로 움직였는지 보이게)
    세로 점선 = 유휴 에너지 (카메라만 켜고 추론하지 않을 때)

    에너지(Wh) = 평균 전력(W) × 1시간.
    측정은 모든 모델이 카메라 30fps 에 맞춰 도는 실사용 조건이므로
    '1시간 켜 두면 쓰는 에너지' 가 그대로 모델의 전력 비용이 된다.

단독 실행 (PC 에서 다시 그릴 때)
    python3 plot_power.py results_xxx/summary.csv [idle_W]
"""
import csv
import sys

MODEL_ORDER = ["YOLO11n", "YOLO26n", "YOLOv8n", "YOLOv10n", "SSDLite-MBv3"]
# Performance.ipynb · README 그래프와 같은 색
COLORS = {"YOLO11n": "#1f77b4", "YOLO26n": "#ff7f0e", "YOLOv8n": "#2ca02c",
          "YOLOv10n": "#d62728", "SSDLite-MBv3": "#9467bd"}
MARKERS = {"FP32": "o", "INT8": "^"}
# 라벨 위치 (점 기준 x, y 픽셀). YOLO 4개는 mAP 가 거의 같아서 라벨이 겹치므로 위아래로 엇갈리게 둔다
LABEL_OFFSET = {"YOLO11n": (10, -16), "YOLO26n": (10, 8), "YOLOv8n": (10, 8),
                "YOLOv10n": (10, 10), "SSDLite-MBv3": (10, 8)}
# Colab 정확도 (시험 사진 227장, .tflite 기준) — summary.csv 에 없을 때 쓴다
MAP50 = {("YOLO11n", "FP32"): 0.979, ("YOLO11n", "INT8"): 0.937,
         ("YOLO26n", "FP32"): 0.972, ("YOLO26n", "INT8"): 0.920,
         ("YOLOv8n", "FP32"): 0.977, ("YOLOv8n", "INT8"): 0.902,
         ("YOLOv10n", "FP32"): 0.977, ("YOLOv10n", "INT8"): 0.913,
         ("SSDLite-MBv3", "FP32"): 0.984, ("SSDLite-MBv3", "INT8"): 0.982}
MAP5095 = {("YOLO11n", "FP32"): 0.818, ("YOLO11n", "INT8"): 0.709,
           ("YOLO26n", "FP32"): 0.811, ("YOLO26n", "INT8"): 0.693,
           ("YOLOv8n", "FP32"): 0.817, ("YOLOv8n", "INT8"): 0.686,
           ("YOLOv10n", "FP32"): 0.819, ("YOLOv10n", "INT8"): 0.709,
           ("SSDLite-MBv3", "FP32"): 0.758, ("SSDLite-MBv3", "INT8"): 0.729}


# 지표별 설정 : (summary.csv 열 이름, 기본값 표, 축 이름, 제목)
METRICS = {
    "map50_95": ("map50_95", MAP5095, "mAP50-95 (Colab, test set)  — higher is better",
                 "HIGH-PERFORMANCE mode: accuracy (mAP50-95) vs energy"),
    "map50": ("map50", MAP50, "mAP50 (Colab, test set)  — higher is better",
              "STANDBY mode: detection (mAP50) vs energy"),
}


def _map(r, metric="map50_95"):
    col, table = METRICS[metric][0], METRICS[metric][1]
    v = r.get(col)
    return float(v) if v not in (None, "") else table.get((r["model"], r["precision"]))


def draw(rows, idle, out_png, subtitle="", metric="map50_95"):
    """metric = "map50_95" (고성능 모드 기준) 또는 "map50" (대기 모드 기준)"""
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.lines import Line2D

    fig, ax = plt.subplots(figsize=(11, 7))
    models = [m for m in MODEL_ORDER if any(r["model"] == m for r in rows)] + \
             sorted({r["model"] for r in rows} - set(MODEL_ORDER))
    for m in models:
        c = COLORS.get(m, "#555555")
        pts = {r["precision"]: r for r in rows if r["model"] == m and _map(r, metric) is not None}
        if "FP32" in pts and "INT8" in pts:
            a, b = pts["FP32"], pts["INT8"]
            ax.plot([float(a["mean_power_w"]), float(b["mean_power_w"])], [_map(a, metric), _map(b, metric)],
                    color=c, lw=1, alpha=0.4, zorder=1)
        for prec, r in pts.items():
            x, y = float(r["mean_power_w"]), _map(r, metric)
            xe = float(r.get("power_sd_w") or 0)
            if xe:
                ax.errorbar(x, y, xerr=xe, fmt="none", ecolor=c, alpha=0.5, capsize=3, zorder=2)
            ax.scatter(x, y, s=150, color=c, marker=MARKERS.get(prec, "s"), edgecolor="black", zorder=3)
            dx, dy = LABEL_OFFSET.get(m, (10, 8))
            ax.annotate("%s %s" % (m, prec), (x, y), textcoords="offset points", xytext=(dx, dy), fontsize=9,
                        bbox=dict(boxstyle="round,pad=0.15", fc="white", ec="none", alpha=0.8))
    ax.margins(x=0.18, y=0.08)          # 가장자리 점의 라벨이 잘리거나 범례와 겹치지 않게
    if idle:
        ax.axvline(float(idle), color="gray", ls="--", lw=1)
        ax.text(float(idle), ax.get_ylim()[0], "  idle (camera on, no inference) %.2f Wh" % float(idle),
                rotation=90, va="bottom", ha="right", fontsize=9, color="gray")
    ax.set_xlabel("energy for 1 hour of use (Wh) = mean board power (W)  — lower is better")
    ax.set_ylabel(METRICS[metric][2])
    ax.set_title("%s on Raspberry Pi 5 (camera 30 fps)  — upper-left is better\n%s"
                 % (METRICS[metric][3], subtitle), fontsize=11)
    ax.grid(alpha=0.3)
    handles = [Line2D([], [], marker="o", ls="", color=COLORS.get(m, "#555555"), markeredgecolor="black",
                      markersize=10, label=m) for m in models]
    handles += [Line2D([], [], marker=MARKERS[p], ls="", color="white", markeredgecolor="black",
                       markersize=10, label=p) for p in ("FP32", "INT8")]
    ax.legend(handles=handles, loc="upper left", bbox_to_anchor=(1.02, 1.0), fontsize=10, frameon=False)
    plt.tight_layout()
    fig.savefig(out_png, dpi=150, bbox_inches="tight")
    plt.close(fig)
    print("[그래프] 저장 :", out_png)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    rows = list(csv.DictReader(open(sys.argv[1], encoding="utf-8")))
    idle = float(sys.argv[2]) if len(sys.argv) > 2 else None
    draw(rows, idle, sys.argv[1].replace("summary.csv", "energy_vs_map50-95.png"), metric="map50_95")
    draw(rows, idle, sys.argv[1].replace("summary.csv", "energy_vs_map50.png"), metric="map50")
