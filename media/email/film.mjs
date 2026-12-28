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
const mid = (s, x, y, z, col = ink) => text(s, x, y, z, col, "center");
function header(s, dark = false) {
  const col = dark ? white : ink;
  text("KUJO   /   Email", 91, 87, 40, col);
  text(s, 1829, 87, 38, col, "right");
  box(92, 125, 1736, 3, col);
}
function poly(col, ...points) {
  c.fillStyle = col;
  c.beginPath();
  points.forEach(([x, y], i) => (i ? c.lineTo(x, y) : c.moveTo(x, y)));
  c.closePath();
  c.fill();
  c.strokeStyle = ink;
  c.lineWidth = 7;
  c.stroke();
}
function letter(x, y, size, fold, tilt = 0) {
  c.save();
  c.translate(x, y);
  c.scale(size, size);
  c.rotate(tilt);
  box(-299, -154, 598, 308, white);
  const tip = -150 + 210 * Math.cos(Math.PI * (1 - fold));
  if (fold < 0.5) poly("#eee", [-300, -150], [0, tip], [300, -150]);
  c.save();
  c.translate(0, -165 * (1 - fold));
  box(-251, -126, 502, 265, ink);
  box(-244, -119, 488, 255, white);
  mid("RECEIPT", 0, -49, 49);
  mid("order-123", 0, 14, 36);
  c.restore();
  poly("#ddd", [-300, -150], [0, 48], [300, -150], [300, 150], [-300, 150]);
  poly(white, [-300, 150], [0, -45], [300, 150]);
  if (fold >= 0.5) poly(white, [-300, -150], [0, tip], [300, -150]);
  c.restore();
}
function shell(lines, u) {
  lines.forEach((s, i) => {
    let a = ease((u - i * 0.29) / 0.48);
    c.globalAlpha = a;
    text(s, 107 + 50 * (1 - a), 415 + i * 105, 55, white);
  });
  c.globalAlpha = 1;
}
async function draw(t) {
  const k = Math.floor(t / 4),
    u = t % 4,
    dark = [0, 2, 4, 6].includes(k);
  box(0, 0, W, H, dark ? ink : white);
  if (k === 0) {
    header("LOCAL PREVIEW", true);
    mid("Two attempts.", 960, 297, 91, white);
    const q = ease((u - 1.05) / 1.4),
      f = ease(u / 1.1);
    for (const dir of [-1, 1])
      letter(960 + dir * 397 * (1 - q), 664, 0.91, f, dir * 0.12 * (1 - q));
    c.globalAlpha = ease((u - 1.6) / 0.5);
    mid("One queued receipt.", 960, 963, 102, white);
    c.globalAlpha = 1;
  } else if (k === 1) {
    c.drawImage(hero, 0, 0, W, H);
    box(0, 0, W, 134, white);
    header("TRANSACTIONAL EMAIL");
    text("Kujo Email", 90, 364, 117);
    text("Order 123", 95, 559, 81);
    text("Subject: Receipt", 98, 698, 54);
    text("Mode: local", 98, 803, 54);
    box(0, 940, 960 * ease(u / 1.5), 14);
  } else if (k === 2 || k === 4) {
    header(
      k === 2 ? "01   /   FIRST REQUEST" : "02   /   IDENTICAL RETRY",
      true,
    );
    text(
      k === 2 ? "Give the order a key." : "Reuse the same key.",
      99,
      285,
      87,
      white,
    );
    shell(
      [
        "$ kujo-email send",
        "  --from billing@example.com",
        "  --to customer@example.net",
        "  --kind transactional ...",
      ],
      u,
    );
    const a = ease((u - 1.12) / 0.5);
    box(88, 806, 1744 * a, 153, white);
    if (a > 0.95) text("--idempotency-key " + proof.args.at(-1), 150, 908, 68);
  } else if (k === 3) {
    header("SCENARIO   /   LOST CONFIRMATION");
    mid("Did it queue?", 960, 286, 97);
    c.drawImage(
      await loadImage("frames/" + Math.floor(u * 32) + ".png"),
      295,
      280,
      1330,
      748,
    );
    mid(
      "No confirmation received" + ".".repeat(Math.floor(u * 3) % 4),
      960,
      978,
      51,
    );
  } else if (k === 5) {
    header("RETRY   /   CLI RESPONSE");
    letter(504, 598, 1.09, ease((u - 0.46) / 0.88));
    text("Replay detected.", 940, 426, 84);
    text('"idempotent_replay":', 949, 572, 58);
    box(948, 628, 704 * ease((u - 0.5) / 0.62), 166);
    if (u > 1.05)
      text(String(proof.retry.idempotent_replay), 1008, 744, 88, white);
  } else if (k === 6) {
    header("COMPARE   /   MESSAGE IDS", true);
    mid("Same message ID.", 960, 290, 96, white);
    [proof.first, proof.retry].forEach((r, i) => {
      text(i ? "RETRY" : "FIRST", 120, 465 + i * 220, 40, white);
      text(
        r.message_id.slice(
          0,
          Math.floor(r.message_id.length * clamp((u - 0.45 * i) / 0.88)),
        ),
        120,
        559 + i * 220,
        77,
        white,
      );
    });
    if (u > 1.55) {
      box(107, 856, 1706 * ease((u - 1.55) / 0.47), 119, white);
      if (u > 2) mid("MATCH", 960, 943, 74);
    }
  } else if (k === 7) {
    header("LOCAL QUEUE   /   VERIFIED");
    mid("$ kujo-email queue status --compact", 960, 272, 63);
    letter(541, 628, 0.94, ease(u / 0.85));
    text(String(proof.queue.states[0].count), 1027, 735, 367);
    text("QUEUED", 1310, 635, 92);
    box(0, 895, W, 185);
    mid("Internet delivery off", 960, 1010, 68, white);
  } else {
    c.globalAlpha = ease(u / 0.52);
    logo(c, 580, 302, 248);
    text("Kujo", 890, 507, 167);
    mid("Email", 960, 705, 83);
    mid("github.com/kujolang/email", 960, 819, 44);
    c.globalAlpha = 1;
  }
}
if (process.argv.includes("preview")) {
  for (let k = 0; k < 9; k++) {
    await draw(4 * k + 2.7);
    writeFileSync("shot" + k + ".png", canvas.toBuffer("image/png"));
  }
} else
  for (let frame = 0; frame < 864; frame++) {
    await draw(frame / 24);
    if (!process.stdout.write(canvas.data()))
      await once(process.stdout, "drain");
  }
