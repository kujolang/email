import { createCanvas, loadImage } from "@napi-rs/canvas";
import { readFileSync, writeFileSync } from "node:fs";
import { once } from "node:events";
import { logo } from "./brand.mjs";

const W = 1920,
  H = 1080,
  canvas = createCanvas(W, H),
  c = canvas.getContext("2d");
const hero = await loadImage("hero.webp");
const proof = JSON.parse(readFileSync("proof.json", "utf8"));
const ink = "#090909",
  white = "#fff",
  gray = "#dedede";
const clamp = (x) => Math.max(0, Math.min(1, x));
const ease = (x) => 1 - (1 - clamp(x)) ** 4;
function box(x, y, w, h, col = ink) {
  c.fillStyle = col;
  c.fillRect(x, y, w, h);
}
function text(str, x, y, size, col = ink, align = "left") {
  c.font = size + 'px "Departure Mono"';
  c.fillStyle = col;
  c.textAlign = align;
  c.fillText(String(str), x, y);
}
const { sin, cos, PI } = Math;
function mail(x, y, w, a, fg, bg) {
  c.save();
  c.translate(x, y);
  c.rotate(a);
  box(-w / 2, -w * 0.33, w, w * 0.66, fg);
  c.beginPath();
  c.moveTo(-w * 0.49, -w * 0.31);
  c.lineTo(0, w * 0.06);
  c.lineTo(w * 0.49, -w * 0.31);
  c.strokeStyle = bg;
  c.lineWidth = w * 0.045;
  c.stroke();
  c.restore();
}
function globe(x, y, r, t) {
  c.save();
  c.translate(x, y);
  c.fillStyle = white;
  for (let i = 0; i < 2600; i++) {
    const v = i / 1300 - 1,
      a = i * 2.39996 + t * 0.72,
      b = Math.sqrt(1 - v * v),
      z = b * cos(a),
      s = ((3 + z * 2.3) * r) / 420;
    c.globalAlpha = 0.55 + z * 0.44;
    c.fillRect(r * b * sin(a), v * r, s, s);
  }
  c.globalAlpha = 1;
  for (let j = 0; j < 5; j++) {
    c.save();
    c.rotate(j * 0.63 + t * 0.08);
    const w = r * 1.39,
      h = r * (0.24 + j * 0.074);
    c.beginPath();
    c.ellipse(0, 0, w, h, 0, 0, 2 * PI);
    c.strokeStyle = "#888";
    c.lineWidth = 1.6;
    c.stroke();
    for (let k = 0; k < 4; k++) {
      let a = t * (0.78 + j * 0.1) + (k * PI) / 2 + j;
      mail(
        w * cos(a),
        h * sin(a),
        r * (0.105 + 0.06 * sin(a)),
        Math.atan2(h * cos(a), -w * sin(a)),
        white,
        ink,
      );
    }
    c.restore();
  }
  c.restore();
}
async function draw(t) {
  const n = Math.floor(t / 4),
    u = t - n * 4,
    p = ease(u / 0.72),
    dark = [0, 2, 5, 7, 9, 11, 14, 15, 16, 19, 20].includes(n),
    f = dark ? white : ink,
    b = dark ? ink : white;
  box(0, 0, W, H, b);
  const mid = (s, y, z, x = 960, col = f) => text(s, x, y, z, col, "center");
  const line = (s, y, z, i = 0, x = 110) => {
    const q = ease((u - i * 0.23) / 0.54);
    c.globalAlpha = q;
    text(s, x, y + (1 - q) * 85, z, f);
    c.globalAlpha = 1;
  };
  const tag = (s, y, x = 110, z = 37) => {
    const w = s.length * z * 0.62 + 56;
    box(x, y - z - 18, w, z + 42, f);
    text(s, x + 26, y, z, b);
  };
  if (n === 0 || n === 2 || n === 15 || n === 20) {
    globe(1430 + 580 * (1 - p), 536, 325 + 20 * u + 90 * (1 - p), t);
    box(0, 130, 920, 820, b);
    const [l, m, h] = {
      0: ["Your agent", "can send.", "Can it stop?"],
      2: ["Kujo", "Email", "Written in Kujo"],
      15: ["Too many", "deferrals?", "Reputation Guard"],
      20: ["Run it", "locally.", "Follow every decision."],
    }[n];
    line(l, 403, n === 2 ? 193 : 126);
    line(m, 603, n === 2 ? 193 : 126, 1);
    if (u > (n === 0 ? 1.74 : 0.85)) tag(h, 790, 110, n === 0 ? 74 : 48);
  } else if (n === 1 || n === 10) {
    for (let i = 0; i < 30; i++) {
      let v = (u * 0.53 + i / 30) % 1;
      if (v > 0.73) continue;
      mail(
        2060 - v * 1470,
        510 + Math.sin(v * 5) * 190,
        20 + v ** 5 * 150,
        -0.35 + v * 0.5,
        ink,
        white,
      );
    }
    box(0, 115, 935, 666, white);
    line(n === 1 ? "One hard" : "SMTP 550", 472, 140);
    line(n === 1 ? "bounce." : "5.1.1", 659, 148, 1);
    tag(
      n === 1 ? "Watch the next send." : "user unknown   /   DSN fixture",
      873,
    );
  } else if (n === 3) {
    c.drawImage(hero, -u * 12, 0, W + 65, H + 40);
    box(69, 152, 980, 780, white);
    line("Local setup", 351, 131);
    line("01   Clone the source", 508, 55, 1);
    line("02   Install Kujo 1.11.0", 610, 55, 2);
    tag("github.com/kujolang/email", 796, 110, 47);
  } else if (n === 4 || n === 5 || n === 8 || n === 18 || n === 19) {
    const [title, cmd, ...rows] = {
      4: [
        "Initialize.",
        "bin/kujo-email init example.com --compact",
        "delivery_mode       " + proof.setup.delivery_mode,
        "live_delivery       " + proof.setup.live_delivery,
        "readiness           " + proof.setup.readiness,
      ],
      5: [
        "Test locally.",
        "Internet delivery is off.",
        "01   Queue a test message",
        "02   Replay a bounce",
        "03   Inspect the trace",
      ],
      8: [
        "Queue a receipt.",
        "bin/kujo-email send   /   selected arguments",
        "--kind                transactional",
        "--subject             Receipt",
        "--idempotency-key     order-123",
      ],
      18: [
        "Going live.",
        "Operator setup   /   selected requirements",
        "01   DNS records + reverse DNS",
        "02   TLS + delivery route",
        "03   Authorization + delivery evidence",
      ],
      19: [
        "Ready yet?",
        "kujo doctor email --json",
        "FAIL   TLS readiness for example.com",
        "FAIL   DNS authentication for example.com",
        "production_send_enabled     false",
      ],
    }[n];
    line(title, 318, 151);
    tag(cmd, 470, 110, 46);
    rows.forEach((s, i) => line(s, 630 + i * 110, 58, 2 + i));
    for (let j = 0; j < (n === 8 ? 2 : 8); j++)
      mail(1790 - j * 55, 172 + sin(t * 4 + j * 0.54) * 21, 44, 0, f, b);
  } else if (n === 6) {
    line("10 MCP tools", 265, 126);
    proof.tools.forEach((s, i) => {
      let x = i < 5 ? 113 : 990,
        y = 414 + (i % 5) * 121;
      if (u > 0.075 * i) {
        if (Math.floor(u * 4) % 10 === i) tag(s, y, x, 48);
        else text(s, x + 26, y, 48);
      }
    });
  } else if (n === 7) {
    line("Scope access.", 308, 148);
    line("Billing agent", 472, 56, 1);
    tag("email:send:transactional", 635, 110, 66);
    line("Separate permission for marketing", 829, 55, 4);
    for (let i = 0; i < 17; i++) {
      c.save();
      c.translate(1550, 568);
      c.rotate(0.18 * i + 0.31 * t);
      c.strokeStyle = f;
      c.lineWidth = 2;
      c.strokeRect(-194, -194, 388, 388);
      c.restore();
    }
  } else if (n === 9) {
    for (let j = 0; j < 2; j++)
      mail(
        960 + (j ? 1 : -1) * 437 * (1 - ease((u - 0.55) / 1.1)),
        295,
        326,
        0,
        f,
        b,
      );
    mid("order-123   /   same key", 526, 51);
    if (u > 1.18) {
      mid("1 queued", 764, 204 * ease((u - 1.18) / 0.56));
      mid("idempotent_replay = true", 902, 49);
    }
  } else if (n === 11) {
    for (let i = 0; i < 2; i++)
      for (let j = 0; j < 65; j++)
        box(
          ((j * 31 + u * 130) % 2020) - 50,
          175 + i * 674,
          j % 3 ? 8 : 22,
          58,
          f,
        );
    mid("order-124    /    same recipient", 366, 54);
    mid("BLOCKED", 667, 316 * p);
    mid(proof.bounce.code, 776, 61);
  } else if (n === 12) {
    c.drawImage(
      await loadImage(
        "frames/book" + Math.min(47, Math.floor(u * 12)) + ".png",
      ),
      1070,
      175,
      728,
      728,
    );
    line("Trace", 260, 125);
    proof.trace.events.forEach((s, i) =>
      line("0" + (i + 1) + "   " + s, 375 + 80 * i, 54, i),
    );
    tag("body_included = false", 901);
  } else if (n === 13) {
    c.drawImage(
      await loadImage("frames/" + Math.floor(u * 24) + ".png"),
      0,
      0,
      W,
      H,
    );
    box(0, 575, W, 505, b);
    line("Inbound checks", 731, 124);
    line("SPF  /  sender        DKIM  /  signature", 884, 56, 1);
  } else if (n === 14) {
    for (let j = 0; j < 24; j++) {
      let v = (j / 24 + t * 0.43) % 1;
      c.strokeStyle = "rgba(255,255,255," + v + ")";
      c.lineWidth = 2;
      c.strokeRect(960 - 1040 * v, 535 - 396 * v, 2080 * v, 792 * v);
    }
    box(152, 300, 1616, 457, b);
    mid("SMTP submission", 472, 134);
    mid("Scoped AUTH  +  STARTTLS or implicit TLS", 634, 53);
  } else if (n === 16) {
    const k = Math.floor(ease(u / 1.8) * 200);
    for (let i = 0; i < 1000; i++) {
      let x = 108 + (i % 50) * 34,
        y = 166 + Math.floor(i / 50) * 25;
      box(x, y, 24, 16, f);
      if ((i * 273) % 1000 >= k) box(x + 2, y + 2, 20, 12, b);
    }
    line(k + " deferred", 836, 130);
    text("1,000 attempts  /  simulation", 1780, 919, 44, f, "right");
  } else if (n === 17) {
    line(proof.plan.state, 326, 176);
    tag(proof.plan.reason_codes[0], 463);
    for (let i = 0; i < 5; i++)
      mail(
        222 + 311 * i,
        655 + Math.sin(u * 4 + i) * 21,
        176 * ease((u - i * 0.13) / 0.55),
        0,
        f,
        b,
      );
    line("Plan   /   5 concurrent   /   250 per hour", 905, 57, 3);
  } else {
    logo(c, 580, 302, 248);
    text("Kujo", 890, 507, 167);
    mid("Email", 705, 83);
    mid("github.com/kujolang/email", 819, 44);
  }
  if (n !== 21) {
    box(0, 0, W, 113, b);
    box(0, 957, W, 123, b);
    text("KUJO   /   EMAIL", 106, 77, 33, f);
    text(
      [
        "LOCAL PREVIEW",
        "LOCAL PREVIEW",
        "LOCAL PREVIEW",
        "SETUP",
        "SETUP",
        "SETUP",
        "AGENTS",
        "AGENTS",
        "LOCAL CLI",
        "LOCAL CLI",
        "BOUNCE TEST",
        "BOUNCE TEST",
        "MESSAGE TRACE",
        "MAIL SECURITY",
        "MAIL SECURITY",
        "REPUTATION",
        "SIMULATION",
        "SIMULATION",
        "READINESS",
        "LOCAL RESULT",
        "LOCAL PREVIEW",
      ][n],
      1810,
      77,
      32,
      f,
      "right",
    );
    box(110, 985, 1700, 2, dark ? "#555" : "#aaa");
    box(110, 982, (1700 * t) / 84, 8, f);
    for (let i = 0; i < 21; i++) box(110 + (i * 1700) / 21, 1002, 3, 10, f);
    if (n && u < 0.21)
      box(W * ease(u / 0.21), 0, W * (1 - ease(u / 0.21)), H, f);
  }
}
if (process.argv.includes("preview")) {
  for (let k = 0; k < 22; k++) {
    await draw(4 * k + 2.7);
    writeFileSync("shot" + k + ".png", canvas.toBuffer("image/png"));
  }
} else
  for (let frame = 0; frame < 2112; frame++) {
    await draw(frame / 24);
    if (!process.stdout.write(canvas.data()))
      await once(process.stdout, "drain");
  }
