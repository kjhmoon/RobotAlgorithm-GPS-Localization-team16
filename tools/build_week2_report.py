"""Build the week 2 report (figures + PDF) from star_log.csv. Run from the repository root.

    python tools/build_week2_report.py

Only relative paths (pathlib) are used, so it works right after cloning.
"""

from html import escape
from pathlib import Path
import csv
import json
import math
import re

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import font_manager
import numpy as np
from PIL import Image as PILImage
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (
    Image, KeepTogether, PageBreak, Paragraph, Preformatted,
    SimpleDocTemplate, Spacer, Table, TableStyle,
)

WEEK = Path("week2")
SRC = WEEK / "src"
REPORT_DIR = WEEK / "reports"
FIGURES = REPORT_DIR / "figures"
LOG = SRC / "star_log.csv"
MAP = SRC / "campus.geojson"
FONTS = Path("assets") / "fonts"
REGULAR = FONTS / "NanumGothic-Regular.ttf"
BOLD = FONTS / "NanumGothic-Bold.ttf"
SOURCE = REPORT_DIR / "team16_week2.md"
OUTPUT = REPORT_DIR / "team16_week2.pdf"
STATS = REPORT_DIR / "star_stats.txt"
INK = "#172C40"
BLUE = "#1A657A"
PALE = "#F2F6F8"
C_GPS = "#404040"
C_SENSOR = "#1F78B4"
C_KF = "#E31A1C"

CHI2_95_2D = 5.991          # main.m 의 95% 범위 원과 같은 값


# ----------------------------------------------------------------------------- data
def map_origin():
    """load_campus_map.m 과 같은 방법으로 지도 중심(lat0, lon0)을 구한다."""
    geo = json.loads(MAP.read_text(encoding="utf-8"))
    if "bbox" in geo:
        w, s, e, n = geo["bbox"][:4]
    else:
        pts = []

        def walk(c):
            if c and isinstance(c[0], (int, float)):
                pts.append(c[:2])
            else:
                for sub in c:
                    walk(sub)

        for feat in geo["features"]:
            if feat.get("geometry"):
                walk(feat["geometry"]["coordinates"])
        lons = [p[0] for p in pts]
        lats = [p[1] for p in pts]
        w, s, e, n = min(lons), min(lats), max(lons), max(lats)
    return (s + n) / 2, (w + e) / 2


def to_xy(lat, lon, lat0, lon0):
    """latlon_to_xy.m 과 같은 식 (WGS84, 지도 중심 기준 동/북 m)."""
    a, e2 = 6378137.0, 6.69437999014e-3
    s = math.sin(math.radians(lat0))
    w = math.sqrt(1 - e2 * s * s)
    north = math.pi / 180 * a * (1 - e2) / w ** 3
    east = math.pi / 180 * a / w * math.cos(math.radians(lat0))
    return (np.asarray(lon) - lon0) * east, (np.asarray(lat) - lat0) * north


def load_log():
    with LOG.open(encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    num = {k: np.array([float(r[k]) for r in rows])
           for k in rows[0] if k != "time"}
    t = []
    for r in rows:
        h, m, s = map(int, r["time"].split(":"))
        t.append(h * 3600 + m * 60 + s)
    t = np.array(t, dtype=float)
    lat0, lon0 = map_origin()
    d = {"time": [r["time"] for r in rows], "t": t - t[0]}
    d["gx"], d["gy"] = to_xy(num["gps_lat"], num["gps_lon"], lat0, lon0)
    d["sx"], d["sy"] = to_xy(num["sensor_lat"], num["sensor_lon"], lat0, lon0)
    d["kx"], d["ky"] = to_xy(num["kf_lat"], num["kf_lon"], lat0, lon0)
    d["sd"] = num["kf_std_m"]
    d["fix"] = ~np.isnan(num["gps_lat"])
    return d


def find_stops(gx, gy, t, speed_max=0.45, min_len=3):
    """원래 GPS 속도가 느린 구간(꼭짓점에서 멈춘 구간)을 찾는다."""
    v = np.hypot(np.diff(gx), np.diff(gy)) / np.maximum(np.diff(t), 1)
    v = np.convolve(v, np.ones(3) / 3, mode="same")      # 1초 흔들림을 줄임
    slow = np.concatenate([[False], v < speed_max])
    stops, i = [], 0
    while i < len(slow):
        if slow[i]:
            j = i
            while j < len(slow) and slow[j]:
                j += 1
            if j - i >= min_len:
                stops.append((i, j))
            i = j
        else:
            i += 1
    return stops


def find_tips(gx, gy, n=5, exclude=15.0):
    """별의 꼭짓점: 궤적 중심에서 가장 먼 점을 고르고, 주변 exclude m를 빼고 반복한다.
    걸은 순서(시간 순)로 정렬해 돌려준다."""
    cx, cy = (gx.max() + gx.min()) / 2, (gy.max() + gy.min()) / 2
    r = np.hypot(gx - cx, gy - cy)
    alive = np.ones(len(gx), bool)
    tips = []
    for _ in range(n):
        k = int(np.argmax(np.where(alive, r, -1)))
        tips.append(k)
        alive &= np.hypot(gx - gx[k], gy - gy[k]) > exclude
    # 시작점 근처 꼭짓점은 처음과 끝에 두 번 지나가므로, 처음 지나간 시각을 쓴다
    first = [int(np.flatnonzero(np.hypot(gx - gx[k], gy - gy[k]) < 4)[0]) for k in tips]
    return [tips[i] for i in np.argsort(first)]


def analyse(d):
    ok = d["fix"]
    es = np.hypot(d["sx"] - d["gx"], d["sy"] - d["gy"])[ok]
    ek = np.hypot(d["kx"] - d["gx"], d["ky"] - d["gy"])[ok]
    r95 = d["sd"][ok] * math.sqrt(CHI2_95_2D)
    gx, gy = d["gx"][ok], d["gy"][ok]
    path = float(np.sum(np.hypot(np.diff(gx), np.diff(gy))))
    stops = find_stops(gx, gy, d["t"][ok])
    merged = []                                   # 8 m 안의 이어진 정지는 같은 꼭짓점
    for a, b in stops:
        if merged:
            pa, pb = merged[-1]
            if math.dist((gx[pa:pb].mean(), gy[pa:pb].mean()),
                         (gx[a:b].mean(), gy[a:b].mean())) < 8:
                merged[-1] = (pa, b)
                continue
        merged.append((a, b))
    centers = [(float(gx[a:b].mean()), float(gy[a:b].mean()), a, b) for a, b in merged]
    tips = find_tips(gx, gy)
    loop = tips + tips[:1]                        # 걸은 순서대로 꼭짓점 -> 별의 직선 5개
    sides = [math.dist((gx[loop[i]], gy[loop[i]]), (gx[loop[i + 1]], gy[loop[i + 1]]))
             for i in range(5)]
    rms = lambda v: float(np.sqrt(np.mean(v ** 2)))
    return {
        "rows": len(d["t"]), "fix": int(ok.sum()),
        "start": d["time"][0], "end": d["time"][-1],
        "duration": int(d["t"][-1]) + 1,
        "rmse_s": rms(es), "rmse_k": rms(ek),
        "mean_s": float(es.mean()), "mean_k": float(ek.mean()),
        "max_s": float(es.max()), "max_k": float(ek.max()),
        "p95_s": float(np.percentile(es, 95)), "p95_k": float(np.percentile(ek, 95)),
        "kf_better": float(np.mean(ek < es)),
        "in95": float(np.mean(ek <= r95)),
        "sd_final": float(d["sd"][ok][-1]), "sd_mean": float(d["sd"][ok][5:].mean()),
        "extent_e": float(gx.max() - gx.min()), "extent_n": float(gy.max() - gy.min()),
        "path": path, "close": math.dist((gx[0], gy[0]), (gx[-1], gy[-1])),
        "stops": centers, "tips": tips, "sides": sides,
        "es": es, "ek": ek, "r95": r95,
    }


# ----------------------------------------------------------------------------- figures
def setup_fonts():
    for p in (REGULAR, BOLD):
        font_manager.fontManager.addfont(str(p))
    plt.rcParams["font.family"] = font_manager.FontProperties(fname=str(REGULAR)).get_name()
    plt.rcParams["axes.unicode_minus"] = False


def fig_star(d, st):
    ok = d["fix"]
    ox = float(np.median(d["gx"][ok]))
    oy = float(np.median(d["gy"][ok]))
    fig, ax = plt.subplots(figsize=(7.2, 6.4), dpi=170)
    ax.plot(d["gx"][ok] - ox, d["gy"][ok] - oy, "-", color=C_GPS, lw=1.0, label="원래 GPS (기준)")
    ax.plot(d["sx"][ok] - ox, d["sy"][ok] - oy, ".", color=C_SENSOR, ms=4, label="센서 (잡음 추가)")
    ax.plot(d["kx"][ok] - ox, d["ky"][ok] - oy, "-", color=C_KF, lw=1.6, label="Kalman 추정")
    ax.plot(d["kx"][ok][0] - ox, d["ky"][ok][0] - oy, "o", mfc="white", mec="k", ms=9, label="시작")
    ax.plot(d["kx"][ok][-1] - ox, d["ky"][ok][-1] - oy, "s", mfc="white", mec="k", ms=8, label="끝")
    gx, gy = d["gx"][ok] - ox, d["gy"][ok] - oy
    for i, k in enumerate(st["tips"]):
        ax.plot(gx[k], gy[k], "D", color=INK, ms=5)
        ax.annotate(f"V{i + 1}", (gx[k], gy[k]), xytext=(7, 5), textcoords="offset points",
                    fontsize=10, color=INK, weight="bold")
    ax.set_aspect("equal")
    ax.grid(alpha=0.3)
    ax.set_xlabel("동쪽 (m, 궤적 중앙 기준)")
    ax.set_ylabel("북쪽 (m, 궤적 중앙 기준)")
    ax.legend(loc="upper center", bbox_to_anchor=(0.5, -0.11), ncol=5, fontsize=8,
              frameon=False, handletextpad=0.3, columnspacing=1.0)
    fig.tight_layout()
    fig.savefig(FIGURES / "star_trajectory.png")
    plt.close(fig)


def fig_error(d, st):
    t = d["t"][d["fix"]]
    fig, ax = plt.subplots(figsize=(7.6, 3.3), dpi=170)
    ax.fill_between(t, 0, st["r95"], color=C_KF, alpha=0.10, lw=0, label="Kalman 95% 반경")
    ax.plot(t, st["es"], ".", color=C_SENSOR, ms=3, label=f"센서 오차 (RMSE {st['rmse_s']:.2f} m)")
    ax.plot(t, st["ek"], "-", color=C_KF, lw=1.2, label=f"Kalman 오차 (RMSE {st['rmse_k']:.2f} m)")
    for _, _, a, b in st["stops"]:
        ax.axvspan(t[a], t[b - 1], color="#888888", alpha=0.12, lw=0)
    ax.set_xlim(0, t[-1])
    ax.set_ylim(0, max(st["es"].max(), st["r95"].max()) * 1.2)
    ax.set_xlabel("측정 시작 후 시간 (s)   · 회색 띠: 멈춘 구간")
    ax.set_ylabel("원래 GPS와의 거리 (m)")
    ax.grid(alpha=0.3)
    ax.legend(loc="upper right", fontsize=8, ncol=3, framealpha=0.9)
    fig.tight_layout()
    fig.savefig(FIGURES / "error_timeline.png")
    plt.close(fig)


def write_stats(st):
    lines = [
        f"log: {LOG.as_posix()}",
        f"rows {st['rows']}, fix {st['fix']}, {st['start']} ~ {st['end']} ({st['duration']} s)",
        f"RMSE  sensor {st['rmse_s']:.2f} m   kalman {st['rmse_k']:.2f} m   "
        f"(reduction {(1 - st['rmse_k'] / st['rmse_s']) * 100:.0f} %)",
        f"mean  sensor {st['mean_s']:.2f} m   kalman {st['mean_k']:.2f} m",
        f"p95   sensor {st['p95_s']:.2f} m   kalman {st['p95_k']:.2f} m",
        f"max   sensor {st['max_s']:.2f} m   kalman {st['max_k']:.2f} m",
        f"kalman closer than sensor: {st['kf_better'] * 100:.0f} % of samples",
        f"kalman error inside 95% circle: {st['in95'] * 100:.0f} % of samples",
        f"kalman std: mean {st['sd_mean']:.2f} m, final {st['sd_final']:.2f} m",
        f"star extent E {st['extent_e']:.1f} m x N {st['extent_n']:.1f} m, "
        f"path {st['path']:.0f} m, start-end {st['close']:.1f} m",
        f"stops found: {len(st['stops'])} "
        + " ".join(f"[{b - a}s]" for _, _, a, b in st["stops"]),
        "star tips (walk order) at sample # " + ", ".join(f"{int(k)}" for k in st["tips"]),
        "star line length V1-V2-V3-V4-V5-V1 (m): " + ", ".join(f"{s:.1f}" for s in st["sides"])
        + f"  (mean {np.mean(st['sides']):.1f})",
    ]
    STATS.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))


# ----------------------------------------------------------------------------- pdf
def markup(text):
    text = escape(text)
    text = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", text)
    text = text.replace("²", "<super>2</super>")   # 유니코드 위첨자 대신 태그 사용
    return re.sub(r"`([^`]+)`", r"\1", text)


def build_pdf():
    pdfmetrics.registerFont(TTFont("Nanum", str(REGULAR)))
    pdfmetrics.registerFont(TTFont("NanumBold", str(BOLD)))
    pdfmetrics.registerFontFamily("Nanum", normal="Nanum", bold="NanumBold")
    body = ParagraphStyle("body", fontName="Nanum", fontSize=10, leading=15.6,
                          textColor=colors.HexColor(INK), wordWrap="CJK", spaceAfter=9)
    styles = {
        "body": body,
        "title": ParagraphStyle("title", parent=body, fontName="NanumBold",
                                fontSize=21, leading=28, spaceAfter=12),
        "h2": ParagraphStyle("h2", parent=body, fontName="NanumBold", fontSize=15,
                             leading=21, spaceBefore=8, spaceAfter=12, keepWithNext=True),
        "h3": ParagraphStyle("h3", parent=body, fontName="NanumBold", fontSize=11,
                             leading=17, spaceBefore=8, spaceAfter=7, keepWithNext=True),
        "cell": ParagraphStyle("cell", parent=body, fontSize=9.3, leading=14, spaceAfter=0),
        "caption": ParagraphStyle("caption", parent=body, fontSize=8.3, leading=12,
                                  textColor=colors.HexColor("#516676"), spaceAfter=12),
        "code": ParagraphStyle("code", fontName="Nanum", fontSize=8.3, leading=11.8,
                               spaceBefore=3, spaceAfter=12, leftIndent=9,
                               backColor=colors.HexColor(PALE), borderPadding=8),
    }
    content_width = A4[0] - 104
    lines = SOURCE.read_text(encoding="utf-8").splitlines()
    story, i = [], 0
    while i < len(lines):
        line = lines[i].strip()
        if not line:
            i += 1
            continue
        if line == "<!-- pagebreak -->":
            story.append(PageBreak())
            i += 1
            continue
        if line.startswith("```"):
            code = []
            i += 1
            while i < len(lines) and not lines[i].startswith("```"):
                code.append(lines[i])
                i += 1
            story.append(Preformatted("\n".join(code), styles["code"]))
            i += 1
            continue
        if line.startswith("|"):
            rows = []
            while i < len(lines) and lines[i].strip().startswith("|"):
                cells = [c.strip() for c in lines[i].strip().strip("|").split("|")]
                if not all(re.fullmatch(r":?-+:?", c.replace(" ", "")) for c in cells):
                    rows.append([Paragraph(markup(c), styles["cell"]) for c in cells])
                i += 1
            n = len(rows[0])
            if n == 2:
                widths = [content_width * 0.27, content_width * 0.73]
            elif n == 3:
                widths = [content_width * f for f in (0.22, 0.30, 0.48)]
            else:
                widths = [content_width / n] * n
            table = Table(rows, colWidths=widths, repeatRows=1, hAlign="LEFT")
            table.setStyle(TableStyle([
                ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#E4EEF2")),
                ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, colors.HexColor("#F7F9FA")]),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("LEFTPADDING", (0, 0), (-1, -1), 8),
                ("RIGHTPADDING", (0, 0), (-1, -1), 8),
                ("TOPPADDING", (0, 0), (-1, -1), 5),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 5),
                ("LINEBELOW", (0, 0), (-1, 0), 0.6, colors.HexColor("#BBCDD6")),
            ]))
            story.extend([table, Spacer(1, 11)])
            continue
        match = re.fullmatch(r"!\[(.+)\]\((.+)\)", line)
        if match:
            caption, relpath = match.groups()
            path = REPORT_DIR / Path(relpath)
            with PILImage.open(path) as picture:
                w, h = picture.size
            width = content_width
            if h / w > 0.8:                       # 세로로 긴 그림은 폭을 줄인다
                width = content_width * 0.62
            story.append(KeepTogether([Image(str(path), width=width, height=width * h / w),
                                       Spacer(1, 5),
                                       Paragraph(markup(caption), styles["caption"])]))
            i += 1
            continue
        if line.startswith("### "):
            story.append(Paragraph(markup(line[4:]), styles["h3"]))
        elif line.startswith("## "):
            story.append(Paragraph(markup(line[3:]), styles["h2"]))
        elif line.startswith("# "):
            story.append(Paragraph(markup(line[2:]), styles["title"]))
        else:
            story.append(Paragraph(markup(line), styles["body"]))
        i += 1

    def decorate(canvas, doc):
        width, height = A4
        canvas.saveState()
        canvas.setStrokeColor(colors.HexColor("#CDD9E0"))
        canvas.setLineWidth(0.6)
        canvas.line(52, height - 36, width - 52, height - 36)
        canvas.line(52, 37, width - 52, 37)
        canvas.setFont("Nanum", 8)
        canvas.setFillColor(colors.HexColor("#526878"))
        canvas.drawString(52, height - 27, "SWE4007 | GPS Localization | Week 2")
        canvas.drawString(52, 24, "16번 개인 | 2021245017 공지혁")
        canvas.drawRightString(width - 52, 24, str(doc.page))
        canvas.restoreState()

    doc = SimpleDocTemplate(str(OUTPUT), pagesize=A4, rightMargin=52, leftMargin=52,
                            topMargin=51, bottomMargin=52,
                            title="16번 개인 공지혁 - 로봇 알고리즘 2주차 보고서",
                            author="공지혁", subject="GPS Localization Week 2")
    doc.build(story, onFirstPage=decorate, onLaterPages=decorate)
    print(f"Built: {OUTPUT}")


def main():
    for path in (REGULAR, BOLD, LOG, MAP):
        if not path.is_file():
            raise FileNotFoundError(f"Missing relative project file: {path}")
    FIGURES.mkdir(parents=True, exist_ok=True)
    setup_fonts()
    d = load_log()
    st = analyse(d)
    fig_star(d, st)
    fig_error(d, st)
    write_stats(st)
    if SOURCE.is_file():
        build_pdf()
    else:
        print(f"Skip PDF: {SOURCE} not found")


if __name__ == "__main__":
    main()
