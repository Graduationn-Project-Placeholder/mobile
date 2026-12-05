"""Builds the EcoWatt diagrams as SVG, then PNG via headless Edge or Chrome.

Run:  python make_diagrams.py   (set BROWSER to the browser's path if Edge is elsewhere)
Out:  svg/<name>.svg and <name>.png beside this script: the two architectures,
      the data checks (live and daily) and the step-change detection example.
"""
import os
import subprocess
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
SVG_DIR = HERE / "svg"
W, H = 1600, 1000

INK = "#1f2933"
MUTED = "#52606d"
LINE = "#3e4c59"
FILL = {
    "device": ("#fff4e5", "#c77700"),
    "cloud": ("#e6f6ff", "#0b69a3"),
    "store": ("#eef2ff", "#4c51bf"),
    "user": ("#e3f9e5", "#1f7a3a"),
    "later": ("#f5f7fa", "#7b8794"),
    "risk": ("#ffe3e3", "#b42318"),
}


def esc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


class Diagram:
    def __init__(self, title, subtitle, legend=None):
        self.parts = []
        self.title, self.subtitle = title, subtitle
        self.legend = legend or (
            "Solid = built in the prototype   |   Dashed = future work   |   "
            "220 V side wired and signed off by the electrician only"
        )

    def box(self, x, y, w, h, kind, title, lines=(), dashed=False):
        fill, stroke = FILL[kind]
        dash = ' stroke-dasharray="8 6"' if dashed else ""
        self.parts.append(
            f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="12" fill="{fill}" '
            f'stroke="{stroke}" stroke-width="2"{dash}/>'
        )
        cx = x + w / 2
        n = 1 + len(lines)
        block = 26 + 22 * (n - 1)
        ty = y + (h - block) / 2 + 19
        self.parts.append(
            f'<text x="{cx}" y="{ty}" text-anchor="middle" font-size="19" font-weight="700" fill="{INK}">{esc(title)}</text>'
        )
        for i, ln in enumerate(lines):
            self.parts.append(
                f'<text x="{cx}" y="{ty + 26 + 22 * i}" text-anchor="middle" font-size="15" fill="{MUTED}">{esc(ln)}</text>'
            )
        return (x, y, w, h)

    def zone(self, x, y, w, h, label):
        self.parts.append(
            f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="16" fill="none" stroke="#cbd2d9" stroke-width="1.5"/>'
        )
        self.parts.append(
            f'<text x="{x + w / 2}" y="{y + 28}" text-anchor="middle" font-size="16" font-weight="700" '
            f'letter-spacing="1" fill="{MUTED}">{esc(label)}</text>'
        )

    def arrow(self, x1, y1, x2, y2, label="", dashed=False, label_dx=0, label_dy=-8, both=False):
        dash = ' stroke-dasharray="7 6"' if dashed else ""
        start = ' marker-start="url(#head)"' if both else ""
        self.parts.append(
            f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{LINE}" stroke-width="2.2"{dash}{start} marker-end="url(#head)"/>'
        )
        if label:
            for i, ln in enumerate(label.split("\n")):
                lx, ly = (x1 + x2) / 2 + label_dx, (y1 + y2) / 2 + label_dy + 18 * i
                self.parts.append(
                    f'<text x="{lx}" y="{ly}" text-anchor="middle" font-size="14" fill="{INK}" '
                    f'paint-order="stroke" stroke="#ffffff" stroke-width="5">{esc(ln)}</text>'
                )

    def elbow(self, pts, label="", lx=0, ly=0, rotate=False):
        d = " ".join(f"{x},{y}" for x, y in pts)
        self.parts.append(
            f'<polyline points="{d}" fill="none" stroke="{LINE}" stroke-width="2.2" marker-end="url(#head)"/>'
        )
        if label:
            rot = f' transform="rotate(-90 {lx} {ly})"' if rotate else ""
            for i, ln in enumerate(label.split("\n")):
                self.parts.append(
                    f'<text x="{lx}" y="{ly + 18 * i}" text-anchor="middle" font-size="14" fill="{INK}" '
                    f'paint-order="stroke" stroke="#ffffff" stroke-width="5"{rot}>{esc(ln)}</text>'
                )

    def svg(self):
        head = (
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" '
            f'font-family="Segoe UI, Arial, sans-serif">'
            '<defs><marker id="head" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="8" markerHeight="8" '
            f'orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="{LINE}"/></marker></defs>'
            f'<rect width="{W}" height="{H}" fill="#ffffff"/>'
            f'<text x="{W / 2}" y="46" text-anchor="middle" font-size="28" font-weight="700" fill="{INK}">{esc(self.title)}</text>'
            f'<text x="{W / 2}" y="76" text-anchor="middle" font-size="16" fill="{MUTED}">{esc(self.subtitle)}</text>'
        )
        legend = (
            f'<text x="{W / 2}" y="{H - 22}" text-anchor="middle" font-size="14" fill="{MUTED}">'
            f"{esc(self.legend)}</text>"
        )
        return head + "".join(self.parts) + legend + "</svg>"


def node_column(d):
    """The meter node is the same in both variations."""
    d.zone(30, 100, 400, 840, "METER NODE (HOME)")
    d.box(70, 150, 320, 100, "risk", "Split-core CT, 100 A", ["clamped on ONE live wire", "220 V side: electrician"])
    d.box(70, 320, 320, 120, "device", "PZEM-004T V3", ["measures V, W, PF itself", "Modbus over TTL UART"])
    d.box(70, 530, 320, 170, "device", "ESP32 DevKit", ["reads the PZEM once a second", "sends one 8 s average", "~2 h memory buffer if offline", "NTP time, paired by technician"])
    d.box(70, 790, 320, 90, "device", "5 V 2 A USB charger", ["powers ESP32 + PZEM logic"])
    d.arrow(230, 250, 230, 320, "current signal", label_dx=70, label_dy=4)
    d.arrow(230, 440, 230, 530, "UART 9600 baud\nvia 3.3/5 V level shifter", label_dx=100, label_dy=-6)
    d.arrow(230, 790, 230, 700, "5 V USB", label_dx=50, label_dy=4)


def variation_a():
    d = Diagram(
        "EcoWatt -> Variation A: Supabase-only (chosen)",
        "ESP32 posts straight to a Supabase Edge Function. Free tier, no server of our own.",
    )
    node_column(d)
    d.zone(470, 100, 700, 840, "SUPABASE (CLOUD, FREE TIER)")
    d.box(510, 150, 620, 140, "cloud", "Edge Function: ingest (Deno)", ["1. device key, batch size, rate (whole upload)", "2. Group 1 checks per row -> bad rows flagged", "3. store reading, detect appliance steps", "4. update the live-status row"])
    d.box(510, 350, 400, 270, "store", "Postgres", ["readings, 8 s rows (60 days)", "appliance_events, device_live_status", "hourly totals + bill function", "forecast + report views", "tips, points, badges, levels", "complaints, alerts, notifications", "news items, push tokens, audit log"])
    d.box(940, 370, 190, 100, "cloud", "Realtime", ["live status only"])
    d.box(940, 510, 190, 110, "cloud", "Auth + RLS", ["3 roles", "own home only"])
    d.box(510, 690, 400, 120, "cloud", "pg_cron jobs", ["hourly totals, 60-day cleanup", "daily checks + tips, news pull"])
    d.box(940, 690, 190, 120, "cloud", "Edge Functions", ["send-push", "fetch-news", "admin-actions"])
    d.elbow([(390, 615), (450, 615), (450, 220), (510, 220)], "HTTPS POST every 8 s, Bearer device key", lx=438, ly=420, rotate=True)
    d.arrow(710, 290, 710, 350, "valid rows", label_dx=50, label_dy=4)
    d.arrow(910, 420, 940, 420)
    d.arrow(940, 565, 910, 565, both=True)
    d.arrow(710, 690, 710, 620, both=True)
    d.arrow(910, 750, 940, 750)

    d.zone(1210, 100, 360, 840, "PEOPLE")
    d.box(1240, 180, 300, 230, "user", "Flutter app (Android)", ["user: live, cost, forecast,", "appliances, tips, rewards,", "complaints, alerts", "technician: install + pair,", "jobs, device status"])
    d.box(1240, 470, 300, 140, "user", "Flutter web (admin)", ["complaints, alerts, tariff,", "reports, roles, news, rewards"])
    d.box(1240, 670, 300, 100, "cloud", "Firebase push", ["every notification type"])
    d.box(1240, 820, 300, 90, "later", "Future", ["1 s data on Pro, ML on anonymised data"], dashed=True)
    d.arrow(1130, 420, 1240, 330, "live push", label_dx=10, label_dy=-6)
    d.arrow(1240, 540, 1130, 560, "REST + login", label_dx=0, label_dy=-10, both=True)
    d.elbow([(1130, 780), (1180, 780), (1180, 720), (1240, 720)])
    return d


def variation_b():
    d = Diagram(
        "EcoWatt -> Variation B: MQTT broker + Python backend (alternative)",
        "ESP32 publishes to a broker. One Python service holds the checks and the detection.",
    )
    node_column(d)
    d.zone(470, 100, 700, 840, "BROKER + PYTHON + SUPABASE")
    d.box(510, 150, 620, 100, "cloud", "MQTT broker (HiveMQ Cloud free)", ["topic ecowatt/<device_id>/readings, TLS + per-device login"])
    d.box(510, 310, 620, 190, "cloud", "Python worker (FastAPI + paho-mqtt)", ["subscribes to every device topic", "Group 1 checks -> flagged_readings", "appliance step detection", "writes readings + live status (service key)", "Render free (sleeps after 15 min) or laptop"])
    d.box(510, 570, 400, 240, "store", "Supabase Postgres + pg_cron", ["same tables, RLS and bill function as A", "hourly totals, 60-day cleanup", "daily checks + tips", "service key only on the worker"])
    d.box(940, 580, 190, 100, "cloud", "Realtime", ["live status only"])
    d.box(940, 710, 190, 100, "cloud", "Auth + RLS", ["own home only"])
    d.elbow([(390, 615), (450, 615), (450, 200), (510, 200)], "MQTT over TLS, 1 message / 8 s", lx=438, ly=410, rotate=True)
    d.arrow(820, 250, 820, 310, "subscribe", label_dx=50, label_dy=4)
    d.arrow(710, 500, 710, 570, "writes", label_dx=40, label_dy=4)
    d.arrow(910, 630, 940, 630)
    d.arrow(940, 760, 910, 760, both=True)

    d.zone(1210, 100, 360, 840, "PEOPLE")
    d.box(1240, 330, 300, 140, "risk", "Single point of failure", ["worker asleep or down =", "no new readings at all"])
    d.box(1240, 530, 300, 200, "user", "Flutter app + web admin", ["same screens as A", "same roles and RLS"])
    d.arrow(1130, 630, 1240, 630, "live push", label_dy=-10)
    d.arrow(1240, 700, 1130, 755, "REST", label_dx=8, label_dy=-4, both=True)
    d.arrow(1240, 400, 1130, 405, dashed=True)
    return d


def checks_flow():
    d = Diagram(
        "EcoWatt -> When each data check runs",
        "Group 1 guards every upload as it arrives. Groups 2-4 and the unusual-use check need history, so they run once a day.",
        legend="A flag never deletes a reading. It records the reason, the value and the limit, and keeps the row out of charts and points.",
    )
    d.zone(30, 100, 760, 840, "EVERY UPLOAD (8 s), INSIDE INGEST: GROUP 1")
    d.box(70, 150, 420, 90, "cloud", "1. Device key", ["hash matches a device, not revoked"])
    d.box(70, 270, 420, 90, "cloud", "2. Upload size and rate", ["at most 60 rows, 15 uploads a minute"])
    d.box(70, 390, 420, 120, "cloud", "3-5. Each row", ["format, time (24 h back, 60 s ahead)", "V 180-260, W 0 to the home's max,", "PF 0-1"])
    d.box(70, 560, 420, 110, "store", "6. Store the row", ["same timestamp twice = ignored", "detect steps, update live status"])
    d.box(70, 730, 420, 110, "user", "App", ["live power within one upload"])
    d.box(540, 160, 210, 190, "risk", "Reject upload", ["401 or 429", "flag logged", "device keeps", "its buffer"])
    d.box(540, 395, 210, 110, "risk", "Flag that row", ["the other rows", "are still stored"])
    d.arrow(280, 240, 280, 270, "ok", label_dx=22, label_dy=4)
    d.arrow(280, 360, 280, 390, "ok", label_dx=22, label_dy=4)
    d.arrow(280, 510, 280, 560, "valid rows", label_dx=50, label_dy=4)
    d.arrow(280, 670, 280, 730, "Realtime", label_dx=42, label_dy=4)
    d.arrow(490, 195, 540, 225, "fail", label_dy=-10)
    d.arrow(490, 315, 540, 290, "fail", label_dy=18)
    d.arrow(490, 450, 540, 450, "fail", label_dy=-10)

    d.zone(830, 100, 740, 840, "ONCE A DAY, 03:00 CAIRO: run_daily_checks()")
    d.box(870, 150, 420, 120, "cloud", "Group 2: time", ["gaps, device offline vs house outage,", "clock jumps"])
    d.box(870, 300, 420, 120, "cloud", "Group 3: patterns", ["stuck value, lone spikes,", "drift over days, zero with fridge"])
    d.box(870, 450, 420, 120, "cloud", "Group 4: logic", ["appliances add up to more than total,", "fake saving (zero for days)"])
    d.box(870, 600, 420, 120, "cloud", "Unusual use", ["today above 130% of this home's", "own 28-day average"])
    d.box(1330, 150, 210, 570, "store", "Results", ["flagged_readings", "row: reason,", "value, limit", "", "notification", "to the user", "(push if on)", "", "outage draft", "for the admin", "to approve"])
    for y in (210, 360, 510, 660):
        d.arrow(1290, y, 1330, y)
    d.box(870, 770, 670, 120, "later", "Why daily", ["these checks compare against days of history,", "one job is easy to test, and it costs nothing on the Free tier"])
    return d


def step_detection():
    d = Diagram(
        "EcoWatt -> Step-change detection, worked example",
        "Each point is one 8-second average of the whole home. The numbers are an illustration, not a measurement.",
        legend="Tolerance = max(50 W, 12% of the step). Debounce and on/off durations follow goruck/nilm (MIT), credited in 07-ingest-checks-detection.md.",
    )
    x0, x1, y0, y1 = 130, 1490, 160, 740
    sx = (x1 - x0) / 60

    def X(t):
        return x0 + t * sx

    def Y(w):
        return y1 - w * (y1 - y0) / 3000

    trace = (
        [150] * 6 + [2150] * 12 + [150] * 4 + [900] + [150] * 5 + [185] * 6
        + [1685] * 12 + [2385] * 6 + [885] * 6 + [185] * 3
    )[:61]
    pts = []
    for t, w in enumerate(trace):
        if t:
            pts.append((X(t), Y(trace[t - 1])))
        pts.append((X(t), Y(w)))
    d.parts.append(f'<line x1="{x0}" y1="{y1}" x2="{x1}" y2="{y1}" stroke="{LINE}" stroke-width="1.5"/>')
    d.parts.append(f'<line x1="{x0}" y1="{y0}" x2="{x0}" y2="{y1}" stroke="{LINE}" stroke-width="1.5"/>')
    for w in (0, 1000, 2000, 3000):
        d.parts.append(f'<line x1="{x0}" y1="{Y(w)}" x2="{x1}" y2="{Y(w)}" stroke="#e4e7eb" stroke-width="1"/>')
        d.parts.append(f'<text x="{x0 - 10}" y="{Y(w) + 5}" text-anchor="end" font-size="14" fill="{MUTED}">{w:,} W</text>')
    for t, lab in ((0, "0"), (15, "2 min"), (30, "4 min"), (45, "6 min"), (60, "8 min")):
        d.parts.append(f'<text x="{X(t)}" y="{y1 + 24}" text-anchor="middle" font-size="14" fill="{MUTED}">{lab}</text>')
    d.parts.append(
        '<polyline points="' + " ".join(f"{a:.1f},{b:.1f}" for a, b in pts)
        + '" fill="none" stroke="#0b69a3" stroke-width="3"/>'
    )
    for t, w in enumerate(trace):
        d.parts.append(f'<circle cx="{X(t):.1f}" cy="{Y(w):.1f}" r="3.2" fill="#0b69a3"/>')

    notes = [
        (6, 2150, 150, 180, "user", "Kettle ON", ["+2,000 W, PF 1.0", "saved 2,000 W, tol. 240"]),
        (18, 2150, 420, 180, "user", "Kettle OFF", ["-2,000 W", "event closed, 1.6 min"]),
        (22, 900, 640, 430, "risk", "Lone spike", ["one row, never steady,", "so never a step"]),
        (28, 185, 700, 560, "later", "Small step", ["+35 W, under the", "50 W floor: ignored"]),
        (34, 1685, 690, 210, "user", "Heater ON", ["+1,500 W, PF 1.0", "saved 1,500 W, tol. 180"]),
        (48, 2385, 1000, 160, "risk", "No match", ["+700 W, PF 0.8", "shown as unknown load"]),
        (52, 885, 1280, 420, "user", "Heater OFF", ["-1,500 W", "event closed, 2.4 min"]),
    ]
    for t, w, bx, by, kind, title, lines in notes:
        d.box(bx, by, 220, 90, kind, title, lines)
        tx, ty = X(t), Y(w)
        ay = by + 90 if ty > by + 90 else by
        d.arrow(bx + 110, ay, tx, ty - 6 if ty > ay else ty + 6)
    steps = [
        ("1. Find a jump", ["change from the last steady", "level of at least 50 W"]),
        ("2. Match it", ["nearest saved step within", "tolerance; reactive power", "breaks ties"]),
        ("3. Debounce", ["must last the appliance's", "min on and off time"]),
        ("4. Record", ["appliance_events row:", "on_at, off_at, avg W"]),
    ]
    for i, (title, lines) in enumerate(steps):
        d.box(110 + i * 350, 800, 330, 110, "cloud", title, lines)
    return d


def render(svg_path, png_path):
    browser = os.environ.get("BROWSER", r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe")
    # The page wrapper goes to the system temp folder and is overwritten on the next run.
    html = Path(tempfile.gettempdir()) / f"ecowatt-{svg_path.stem}.html"
    html.write_text(
        f'<html><body style="margin:0">{svg_path.read_text(encoding="utf-8")}</body></html>', encoding="utf-8"
    )
    subprocess.run(
        [browser, "--headless=new", "--disable-gpu", "--hide-scrollbars", f"--window-size={W},{H}",
         f"--screenshot={png_path}", html.as_uri()],
        check=True, capture_output=True, timeout=60,
    )


if __name__ == "__main__":
    SVG_DIR.mkdir(exist_ok=True)
    for name, diag in [
        ("architecture-A-supabase", variation_a()),
        ("architecture-B-mqtt-python", variation_b()),
        ("checks-live-and-daily", checks_flow()),
        ("step-change-detection", step_detection()),
    ]:
        svg = SVG_DIR / f"{name}.svg"
        svg.write_text(diag.svg(), encoding="utf-8")
        render(svg, HERE / f"{name}.png")
        print("wrote", svg.name, "and", f"{name}.png")
