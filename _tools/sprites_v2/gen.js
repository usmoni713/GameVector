// Генератор спрайтов v2 — Товер Дефенс. Запуск: node gen.js
// Скелетная сборка: части тела процедурно; команды свопом палитры; направления s,n,e (w=зеркало e).
const fs = require('fs'), zlib = require('zlib');
const OUT = 'D:/Товер_Дефенс/текстуры/sprites_v2';

// ---------- PNG writer (RGBA8, минимум) ----------
const CRC = (() => { const t = []; for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
const crc32 = b => { let c = 0xFFFFFFFF; for (const x of b) c = CRC[(c ^ x) & 0xFF] ^ (c >>> 8); return (c ^ 0xFFFFFFFF) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc32(td)); return Buffer.concat([l, td, c]); };
function savePNG(file, w, h, px) {
  const ih = Buffer.alloc(13); ih.writeUInt32BE(w, 0); ih.writeUInt32BE(h, 4); ih[8] = 8; ih[9] = 6;
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) { raw[y * (w * 4 + 1)] = 0; px.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4); }
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
}

// ---------- Холст ----------
class Canvas {
  constructor(w, h) { this.w = w; this.h = h; this.px = Buffer.alloc(w * h * 4); }
  set(x, y, c) { x |= 0; y |= 0; if (x < 0 || y < 0 || x >= this.w || y >= this.h || !c) return; const i = (y * this.w + x) * 4; this.px[i] = c[0]; this.px[i + 1] = c[1]; this.px[i + 2] = c[2]; this.px[i + 3] = 255; }
  get(x, y) { if (x < 0 || y < 0 || x >= this.w || y >= this.h) return null; const i = (y * this.w + x) * 4; return [this.px[i], this.px[i + 1], this.px[i + 2], this.px[i + 3]]; }
  r(x, y, w, h, c) { for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) this.set(x + i, y + j, c); }
  // вертикальное зеркало области (для лиц/спин не нужно, задел под трупы)
  blit(src, dx, dy) { for (let y = 0; y < src.h; y++) for (let x = 0; x < src.w; x++) { const c = src.get(x, y); if (c && c[3]) this.set(dx + x, dy + y, [c[0], c[1], c[2]]); } }
  mirrorX() { const m = new Canvas(this.w, this.h); for (let y = 0; y < this.h; y++) for (let x = 0; x < this.w; x++) { const c = this.get(x, y); if (c && c[3]) m.set(this.w - 1 - x, y, [c[0], c[1], c[2]]); } return m; }
}

// ---------- Палитра ----------
const HEX = h => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];
const NAMED = {
  outline: '#241a12', skin: '#e8b088', skin_d: '#c08055', skin_dd: '#96593a',
  leather: '#8a5a33', leather_d: '#65402a', wood: '#7a5230', wood_d: '#54371e',
  metal: '#b9c2ca', metal_d: '#8b939b', metal_dd: '#5d656d', gold: '#d8a830',
  hair: '#4a3222', hair_l: '#6b4c33', cloth: '#c9b790', cloth_d: '#a08e68',
  boot: '#5a4630', boot_d: '#3e301f',
  shield: '#94643c', shield_d: '#6e4626', shield_l: '#b5854f',
  tunic: '#27498f', tunic_d: '#1d3566', tunic_l: '#4f82d2', tunic_ll: '#8ab4ee',
};
// своп команд из units_atlas.json
const TEAM_SWAP = {
  blue: {},
  red: { '#27498f': '#902828', '#1d3566': '#6a1d1d', '#4f82d2': '#d24f4f', '#8ab4ee': '#ee8a8a' },
};
function makePal(team) {
  const swap = TEAM_SWAP[team] || {};
  const p = {};
  for (const [k, v] of Object.entries(NAMED)) p[k] = HEX(swap[v] || v);
  return p;
}

// ---------- Примитивы ----------
function line(c, x0, y0, x1, y1, col) {
  const dx = Math.abs(x1 - x0), dy = Math.abs(y1 - y0), sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1;
  let err = dx - dy, x = x0, y = y0;
  for (;;) {
    c.set(x, y, col);
    if (x === x1 && y === y1) break;
    const e2 = 2 * err;
    if (e2 > -dy) { err -= dy; x += sx; }
    if (e2 < dx) { err += dx; y += sy; }
  }
}
function disc(c, cx, cy, r, col, colRim) {
  for (let y = -r; y <= r; y++) for (let x = -r; x <= r; x++) {
    const d = x * x + y * y;
    if (d <= r * r) c.set(cx + x, cy + y, colRim && d > (r - 1) * (r - 1) + 1 ? colRim : col);
  }
}

// ---------- Скелет пехоты 24x24 ----------
// p (поза): bob (сдвиг тела по y), legA/legB (сдвиг ног по x), liftA/liftB (нога поднята),
// armA/armB (сдвиг рук по x), lean (наклон корпуса: сдвиг головы/торса по x), headDy
function bodyS(c, p, pal) { // вид спереди
  const cx = 12, bob = p.bob | 0, ln = p.lean | 0;
  // ноги (сапоги снизу)
  for (const [sx, sh, lift] of [[-5, p.legA | 0, p.liftA], [1, p.legB | 0, p.liftB]]) {
    c.r(cx + sx + sh, 16 + bob + (lift ? 1 : 0), 4, 5 - (lift ? 1 : 0), pal.tunic_d);
    c.r(cx + sx + sh, 20 + bob + (lift ? 1 : 0), 4, 2 + (lift ? 1 : 0), pal.boot);
    c.set(cx + sx + sh + (sh >= 0 ? 3 : 0), 21 + bob, pal.boot_d);
  }
  // торс: туника, пояс
  c.r(7 + ln, 9 + bob, 10, 8, pal.tunic);
  c.r(7 + ln, 9 + bob, 10, 2, pal.tunic_l);
  c.r(7 + ln, 13 + bob, 10, 1, pal.leather_d);
  c.set(11 + ln, 13 + bob, pal.gold);
  c.r(7 + ln, 15 + bob, 10, 2, pal.tunic_d);
  // руки: левая (щит) x4..6, правая (оружие) x17..19
  c.r(4 + (p.armA | 0), 10 + bob, 3, 6, pal.tunic_l);
  c.r(4 + (p.armA | 0), 15 + bob, 3, 2, pal.skin_d);
  c.r(17 + (p.armB | 0), 10 + bob, 3, 6, pal.tunic_l);
  c.r(17 + (p.armB | 0), 15 + bob, 3, 2, pal.skin);
  // голова + шея
  c.r(10 + ln, 8 + bob, 4, 1, pal.skin_d);
  c.r(9 + ln, 2 + bob + (p.headDy | 0), 6, 6, pal.skin);
  c.r(9 + ln, 7 + bob + (p.headDy | 0), 6, 1, pal.skin_d);
  c.set(10 + ln, 5 + bob + (p.headDy | 0), pal.outline); // глаза
  c.set(13 + ln, 5 + bob + (p.headDy | 0), pal.outline);
}
function bodyN(c, p, pal) { // вид со спины
  const cx = 12, bob = p.bob | 0, ln = p.lean | 0;
  for (const [sx, sh, lift] of [[-5, p.legA | 0, p.liftA], [1, p.legB | 0, p.liftB]]) {
    c.r(cx + sx + sh, 16 + bob + (lift ? 1 : 0), 4, 5 - (lift ? 1 : 0), pal.tunic_d);
    c.r(cx + sx + sh, 20 + bob + (lift ? 1 : 0), 4, 2 + (lift ? 1 : 0), pal.boot);
  }
  c.r(7 + ln, 9 + bob, 10, 8, pal.tunic_d); // спина темнее
  c.r(7 + ln, 9 + bob, 10, 2, pal.tunic);
  c.r(7 + ln, 13 + bob, 10, 1, pal.leather_d);
  c.r(4 + (p.armA | 0), 10 + bob, 3, 6, pal.tunic);
  c.r(4 + (p.armA | 0), 15 + bob, 3, 2, pal.skin_d);
  c.r(17 + (p.armB | 0), 10 + bob, 3, 6, pal.tunic);
  c.r(17 + (p.armB | 0), 15 + bob, 3, 2, pal.skin);
  c.r(10 + ln, 8 + bob, 4, 1, pal.skin_dd);
  c.r(9 + ln, 2 + bob + (p.headDy | 0), 6, 6, pal.hair); // затылок — волосы
  c.r(9 + ln, 7 + bob + (p.headDy | 0), 6, 1, pal.hair_l);
}
function bodyE(c, p, pal) { // профиль вправо (w = зеркало)
  const bob = p.bob | 0;
  // ноги: шаг в профиль
  for (const [sx, sh, lift, col] of [[9, p.legB | 0, p.liftB, pal.tunic_d], [12, p.legA | 0, p.liftA, pal.tunic]]) {
    c.r(sx + sh, 16 + bob + (lift ? 1 : 0), 4, 5 - (lift ? 1 : 0), col);
    c.r(sx + sh, 20 + bob + (lift ? 1 : 0), 4, 2 + (lift ? 1 : 0), pal.boot);
  }
  c.r(9, 9 + bob, 6, 8, pal.tunic);
  c.r(9, 9 + bob, 6, 2, pal.tunic_l);
  c.r(9, 13 + bob, 6, 1, pal.leather_d);
  c.r(9, 15 + bob, 6, 2, pal.tunic_d);
  // дальняя рука (за корпусом)
  c.r(9 + (p.armB | 0), 10 + bob, 2, 6, pal.tunic_d);
  // ближняя рука (оружие/щит) — рисует gear
  c.r(11 + (p.armA | 0), 10 + bob, 3, 6, pal.tunic_l);
  c.r(11 + (p.armA | 0), 15 + bob, 3, 2, pal.skin);
  // голова профиль
  c.r(9, 8 + bob, 5, 1, pal.skin_d);
  c.r(9, 2 + bob + (p.headDy | 0), 6, 6, pal.skin);
  c.set(15, 5 + bob + (p.headDy | 0), pal.skin_d); // нос
  c.set(13, 5 + bob + (p.headDy | 0), pal.outline); // глаз
}

// ---------- Снаряжение ----------
function helmKettle(c, dir, p, pal) {
  const bob = p.bob | 0, dy = p.headDy | 0, ln = p.lean | 0;
  const hy = bob + dy;
  if (dir === 'e') {
    c.r(9, 0 + hy, 6, 2, pal.metal); c.r(7, 2 + hy, 10, 1, pal.metal_d);
    c.r(10, 0 + hy, 2, 1, pal.metal_l || pal.metal);
    c.set(16, 2 + hy, pal.metal);
  } else {
    c.r(9 + ln, 0 + hy, 6, 2, pal.metal); c.r(7 + ln, 2 + hy, 10, 1, pal.metal_d);
    c.r(10 + ln, 0 + hy, 2, 1, pal.metal);
    if (dir === 'n') c.r(9 + ln, 3 + hy, 6, 4, pal.hair); // затылок под шлемом
  }
}
// щит: s — у левого бока, прижат; n — на спине; e — на ближней руке, впереди корпуса
function shieldRound(c, dir, p, pal, r = 4) {
  const bob = p.bob | 0;
  if (dir === 's') {
    const cx = 5 + (p.armA | 0), cy = 12 + bob;
    disc(c, cx, cy, r, pal.shield, pal.shield_d);
    c.set(cx, cy, pal.gold); c.set(cx - 2, cy - 2, pal.shield_l);
  } else if (dir === 'n') {
    const cx = 12, cy = 12 + bob;
    disc(c, cx, cy, r, pal.shield, pal.shield_d);
    c.r(cx - 1, cy - 2, 3, 1, pal.leather_d); // ремень виден сверху
    c.set(cx, cy, pal.shield_d);
  } else {
    const cx = 15, cy = 12 + bob;
    disc(c, cx, cy, 3, pal.shield, pal.shield_d);
    c.set(cx, cy, pal.gold);
  }
}
// копьё: p.spear = [handX, handY, tipX, tipY]
function spear(c, p, pal, len = null) {
  const s = p.spear; if (!s) return;
  const [hx, hy, tx, ty] = s;
  line(c, hx, hy, tx, ty, pal.wood);
  // наконечник — 2 пикселя металла по направлению
  const ax = tx - hx, ay = ty - hy, L = Math.max(1, Math.hypot(ax, ay));
  const ux = ax / L, uy = ay / L;
  c.set(tx, ty, pal.metal);
  c.set(Math.round(tx - ux), Math.round(ty - uy), pal.metal_d);
  c.set(Math.round(hx + ux * 2), Math.round(hy + uy * 2), pal.gold); // обмотка
}

// меч: фаза атаки меняет угол (0-3), вне атаки — покой
function swordGear(c, dir, p, pal, phase, long) {
  const L = long ? 9 : 6, bob = p.bob | 0;
  if (dir === 'e') {
    const hx = 13 + (p.armA | 0);
    if (phase === 0) line(c, hx, 11 + bob, hx + 2, 2 + bob, pal.metal);          // замах вверх
    else if (phase === 1) line(c, hx, 12 + bob, hx + L, 11 + bob, pal.metal);    // удар вперёд
    else if (phase === 2) line(c, hx, 12 + bob, hx + L - 1, 15 + bob, pal.metal); // проводка вниз
    else if (phase === 3 || phase < 0) line(c, hx, 13 + bob, hx + 1, 19 + bob, pal.metal); // покой
    c.set(hx, 12 + bob, pal.gold);
  } else {
    const hx = 18 + (p.armB | 0);
    if (phase === 0) line(c, hx, 10 + bob, hx + 4, 3 + bob, pal.metal);
    else if (phase === 1) line(c, hx, 11 + bob, hx + 5, 12 + bob, pal.metal);
    else if (phase === 2) line(c, hx, 12 + bob, hx + 3, 17 + bob, pal.metal);
    else if (phase === 3 || phase < 0) line(c, hx, 12 + bob, hx + 1, 12 + L + bob, pal.metal);
    c.set(hx, 12 + bob, pal.gold);
  }
}
// лук (s/n: дуга сбоку; e: дуга перед корпусом)
function bowGear(c, dir, p, pal, phase) {
  const bob = p.bob | 0;
  const arc = (cx, cy, spread) => { // дуга лука + тетива
    for (let i = -3; i <= 3; i++) c.set(cx + (i === 0 ? (spread ? 2 : 3) : 2), cy + i, pal.wood);
    if (phase === 0) { // натяжение: тетива треугольником к руке
      line(c, cx + 2, cy - 3, cx - 1, cy, pal.cloth);
      line(c, cx + 2, cy + 3, cx - 1, cy, pal.cloth);
    } else {
      line(c, cx + 2, cy - 3, cx + 2, cy + 3, pal.cloth);
    }
  };
  if (dir === 'e') {
    arc(15 + (p.armA | 0), 12 + bob, true);
    if (phase === 0) c.set(12, 12 + bob, pal.wood); // стрела на тетиве
    if (phase === 1) { line(c, 15, 12 + bob, 21, 12 + bob, pal.wood); c.set(21, 12 + bob, pal.metal); }
  } else if (dir === 'n') {
    arc(5 + (p.armA | 0), 12 + bob, false);
  } else {
    arc(5 + (p.armA | 0), 12 + bob, false);
  }
}
// арбалет: Т-образное ложе + плечи
function crossbowGear(c, dir, p, pal, phase) {
  const bob = p.bob | 0;
  if (dir === 'e') {
    const y = 11 + bob;
    c.r(10 + (p.armA | 0), y, 7, 2, pal.wood);           // ложе
    c.r(12 + (p.armA | 0), y - 2, 2, 6, pal.metal_d);    // плечи (дуга)
    if (phase === 1) { line(c, 17, y, 22, y, pal.wood); c.set(22, y, pal.metal); } // болт
  } else {
    const x = 17 + (p.armB | 0);
    c.r(x, 10 + bob, 2, 7, pal.wood);
    c.r(x - 2, 11 + bob, 6, 2, pal.metal_d);
    if (phase === 1) { line(c, x + 1, 11 + bob, x + 1, 17 + bob, pal.wood); }
  }
}
// копьё у пикейщика: в покое вертикально, в атаке — выпад вперёд
function spearGear(c, dir, p, pal, phase) {
  const bob = p.bob | 0;
  if (dir === 'e') {
    const hx = 13 + (p.armA | 0);
    if (phase === 1) { spear(c, { spear: [hx, 12 + bob, hx + 11, 12 + bob] }, pal); }
    else if (phase === 0) { spear(c, { spear: [hx, 12 + bob, hx + 5, 4 + bob] }, pal); }
    else if (phase === 2) { spear(c, { spear: [hx, 12 + bob, hx + 9, 15 + bob] }, pal); }
    else { spear(c, { spear: [hx, 8 + bob, hx + 3, 21 + bob] }, pal); }
  } else {
    const hx = 18 + (p.armB | 0);
    if (phase === 1) { spear(c, { spear: [hx - 1, 11 + bob, hx + 7, 11 + bob] }, pal); }
    else if (phase === 0) { spear(c, { spear: [hx, 10 + bob, hx + 4, 2 + bob] }, pal); }
    else if (phase === 2) { spear(c, { spear: [hx, 12 + bob, hx + 6, 16 + bob] }, pal); }
    else { spear(c, { spear: [hx, 6 + bob, hx + 2, 22 + bob] }, pal); }
  }
}
// конница: конь в профиль (e) или спереди (s/n), 48px клетка
function horse(c, dir, p, pal, armored) {
  const body = armored ? pal.metal_d : pal.leather;
  const bodyD = armored ? pal.metal_dd : pal.leather_d;
  const step = p.hstep | 0;
  if (dir === 'e') {
    // ноги (4, шаг при беге)
    for (const [lx, sh] of [[12, step], [16, -step], [23, -step], [27, step]]) {
      c.r(lx + sh, 27, 3, 6, bodyD); c.r(lx + sh, 32, 3, 2, pal.boot_d);
    }
    c.r(10, 19, 19, 9, body);                 // корпус
    c.r(10, 19, 19, 2, armored ? pal.metal : pal.shield_l); // спина/попона
    c.r(29, 15, 2, 6, body);                  // шея
    c.r(29, 11, 6, 5, body);                  // голова
    c.set(34, 13, pal.boot_d);                // глаз
    c.r(33, 12, 2, 1, pal.boot_d);            // ноздри/морда
    line(c, 10, 19, 7, 24, bodyD);            // хвост
    line(c, 9, 19, 6, 23, bodyD);
    line(c, 29, 16, 27, 21, pal.hair);        // грива
    c.r(29, 10, 6, 1, pal.hair);              // чёлка
  } else {
    const cx = 24;
    for (const [lx, sh] of [[-6, step], [-2, -step], [3, step], [6, -step]]) {
      c.r(cx + lx + sh, 27, 3, 6, bodyD); c.r(cx + lx + sh, 32, 3, 2, pal.boot_d);
    }
    c.r(cx - 6, 19, 12, 9, body);
    c.r(cx - 6, 19, 12, 2, armored ? pal.metal : pal.shield_l);
    c.r(cx - 3, 11, 6, 9, body);              // шея спереди
    c.r(cx - 4, 9, 8, 5, body);               // голова спереди
    c.set(cx - 2, 11, pal.boot_d); c.set(cx + 2, 11, pal.boot_d); // глаза
    c.r(cx - 3, 8, 6, 1, pal.hair);           // чёлка
    if (dir === 'n') { c.r(cx - 3, 9, 6, 8, pal.hair); } // затылок: грива по всей шее
  }
}
// всадник поверх коня (е: сидит боком; s/n: спиной/грудью к нам)
function rider(c, dir, p, pal, phase) {
  const bob = p.bob | 0, ry = 8 + bob;
  if (dir === 'e') {
    c.r(15, ry + 3, 5, 6, pal.tunic);         // торс
    c.r(15, ry + 3, 5, 1, pal.tunic_l);
    c.r(15, ry + 8, 5, 1, pal.leather_d);
    c.r(13, ry + 8, 3, 3, pal.boot);          // нога у бока коня
    c.r(14, ry, 4, 3, pal.skin);              // голова
    c.r(13, ry + 1, 6, 1, pal.metal_d);       // шлем
    c.set(17, ry + 1, pal.outline);           // глаз
  } else {
    const cx = 24;
    c.r(cx - 3, ry + 3, 6, 6, dir === 'n' ? pal.tunic_d : pal.tunic);
    c.r(cx - 3, ry + 3, 6, 1, pal.tunic_l);
    c.r(cx - 3, ry + 8, 6, 1, pal.leather_d);
    c.r(cx - 2, ry, 5, 3, dir === 'n' ? pal.hair : pal.skin);
    if (dir === 's') { c.set(cx - 1, ry + 1, pal.outline); c.set(cx + 1, ry + 1, pal.outline); }
    c.r(cx - 3, ry - 1, 6, 1, pal.metal_d);   // шлем обруч
  }
}
// обоз: телега с мешками (loaded) или пустая, 48px
function cartSprite(c, p, pal, loaded) {
  const step = p.hstep | 0;
  for (const [lx, sh] of [[13, step], [34, -step]]) {
    disc(c, lx + sh, 31, 4, pal.wood_d, pal.boot_d); // колёса
    c.set(lx + sh, 31, pal.metal_dd);                // ось
  }
  c.r(8, 21, 32, 9, pal.wood); c.r(8, 21, 32, 2, pal.wood_d); // кузов
  c.r(8, 28, 32, 2, pal.leather_d);
  c.r(5, 24, 4, 2, pal.wood);                            // оглобля
  if (loaded) {
    disc(c, 14, 19, 4, pal.cloth, pal.cloth_d);          // мешки
    disc(c, 22, 18, 4, pal.cloth, pal.cloth_d);
    disc(c, 30, 19, 4, pal.gold, pal.cloth_d);           // бочка/мешок
    c.set(22, 15, pal.shield_l);
  }
}
// труп: лежащая фигура (16 кадров = 1 dead)
function deadBody(c, dir, pal) {
  const y = 18;
  c.r(6, y, 12, 4, pal.tunic);                 // торс лежит
  c.r(6, y + 3, 12, 1, pal.tunic_d);
  c.r(2, y + 1, 4, 3, pal.skin);               // голова
  c.r(2, y + 1, 4, 1, pal.hair);
  c.r(18, y, 4, 2, pal.tunic_d);               // ноги
  c.r(18, y + 2, 4, 2, pal.boot);
  if (dir === 'n') { // лицом вниз — видны волосы, не лицо
    c.r(2, y + 1, 4, 3, pal.hair);
  }
}

// ---------- Кадры и позы ----------
const FRAMES = ['idle0', 'idle1', 'walk0', 'walk1', 'walk2', 'walk3', 'walk4', 'walk5',
  'attack0', 'attack1', 'attack2', 'attack3', 'hurt', 'die0', 'die1', 'dead'];
const DIRECTIONS = ['s', 'w', 'n', 'e'];

function poseFor(frame) {
  const p = { bob: 0, legA: 0, legB: 0, liftA: false, liftB: false, armA: 0, armB: 0, lean: 0, headDy: 0, hstep: 0 };
  switch (frame) {
    case 'idle0': return p;
    case 'idle1': p.bob = -1; p.armA = -1; p.armB = 1; return p;      // дыхание
    case 'walk0': p.legA = -2; p.legB = 2; p.armA = 1; p.armB = -1; return p;
    case 'walk1': p.legA = -1; p.legB = 1; p.bob = -1; p.liftA = true; p.armA = 2; p.armB = -2; return p;
    case 'walk2': p.legA = 0; p.legB = 0; p.armA = 1; p.armB = -1; return p;
    case 'walk3': p.legA = 2; p.legB = -2; p.armA = -1; p.armB = 1; return p;
    case 'walk4': p.legA = 1; p.legB = -1; p.bob = -1; p.liftB = true; p.armA = -2; p.armB = 2; return p;
    case 'walk5': p.legA = 0; p.legB = 0; p.armA = -1; p.armB = 1; return p;
    case 'attack0': p.lean = -1; p.armB = -2; p.armA = 1; p.headDy = 0; return p; // замах
    case 'attack1': p.lean = 1; p.armB = 2; p.armA = -1; return p;                // удар
    case 'attack2': p.lean = 1; p.armB = 1; return p;                             // проводка
    case 'attack3': return p;                                                     // возврат
    case 'hurt': p.lean = -2; p.headDy = 1; p.armA = -2; p.armB = 2; p.bob = 1; return p;
    case 'die0': p.bob = 3; p.headDy = 2; p.legA = -1; p.legB = 1; p.armA = -1; p.armB = 1; return p;
    case 'die1': p.bob = 5; p.headDy = 3; p.legA = -2; p.legB = 2; p.armA = -2; p.armB = 2; return p;
  }
  return p;
}

// ---------- Сборка юнита: kind, dir, frame, палитра -> Canvas-клетка ----------
const INFANTRY = ['militia', 'swordsman', 'spearman', 'archer', 'crossbowman'];
const MOUNTED = ['light_cavalry', 'heavy_cavalry'];
const CARTS = ['supply_cart', 'supply_cart_empty'];

function drawInfantry(kind, dir, frame, pal) {
  const p = poseFor(frame);
  const phase = frame.startsWith('attack') ? +frame.slice(6) : -1;
  if (frame === 'dead') {
    const mini = new Canvas(24, 24);
    deadBody(mini, dir, pal);
    if (kind === 'militia') disc(mini, 21, 20, 3, pal.shield, pal.shield_d); // щит выпал рядом
    if (kind === 'spearman' || kind === 'archer') line(mini, 14, 21, 22, 19, pal.wood);
    return mini;
  }
  const mini = new Canvas(24, 24);
  if (dir === 's') bodyS(mini, p, pal);
  else if (dir === 'n') bodyN(mini, p, pal);
  else bodyE(mini, p, pal);
  if (kind === 'militia') {
    shieldRound(mini, dir, p, pal, 4);
    swordGear(mini, dir, p, pal, phase, false);
  } else if (kind === 'swordsman') {
    helmKettle(mini, dir, p, pal);
    swordGear(mini, dir, p, pal, phase, true);
  } else if (kind === 'spearman') {
    helmKettle(mini, dir, p, pal);
    spearGear(mini, dir, p, pal, phase);
  } else if (kind === 'archer') {
    bowGear(mini, dir, p, pal, phase);
    // колчан на поясе
    if (dir === 'e') { mini.r(8, 11, 2, 6, pal.leather); mini.set(8, 11, pal.gold); }
    else { mini.r(5, 11, 2, 6, pal.leather); mini.set(5, 11, pal.gold); mini.set(5, 10, pal.wood); }
  } else if (kind === 'crossbowman') {
    helmKettle(mini, dir, p, pal);
    crossbowGear(mini, dir, p, pal, phase);
  }
  return mini;
}

function drawMounted(kind, dir, frame, pal) {
  const cell = new Canvas(48, 48);
  const p = poseFor(frame);
  const phase = frame.startsWith('attack') ? +frame.slice(6) : -1;
  if (frame === 'dead') { // конь упал, всадник рядом
    c48HorseDown(cell, pal);
    cell.blit(drawInfantry('militia', 's', 'dead', pal), 6, 18);
    return cell;
  }
  horse(cell, dir, p, pal, kind === 'heavy_cavalry');
  rider(cell, dir, p, pal, phase);
  if (dir === 'e') {
    if (kind === 'heavy_cavalry') {
      const hx = 18, hy = 12 + p.bob;
      spear(cell, { spear: phase === 1 ? [hx, hy, hx + 14, hy] : [hx, hy - 2, hx + 9, hy + 6] }, pal);
      helmE(cell, 14, 8 + p.bob, pal);
    } else {
      swordE48(cell, 17 + (p.armA | 0), 10 + p.bob, phase, pal);
    }
  } else if (dir === 's') {
    if (kind === 'heavy_cavalry') {
      const hx = 27 + (p.armB | 0), hy = 10 + p.bob;
      spear(cell, { spear: phase === 1 ? [hx, hy, hx + 8, hy] : [hx, hy - 4, hx + 3, hy - 12] }, pal);
      helmS48(cell, 24, 6 + p.bob, pal);
    } else {
      swordGear48(cell, 27 + (p.armB | 0), 10 + p.bob, phase, pal);
    }
  } else if (dir === 'n') {
    if (kind === 'heavy_cavalry') {
      const hx = 27 + (p.armB | 0), hy = 10 + p.bob;
      spear(cell, { spear: [hx, hy - 4, hx + 3, hy - 14] }, pal);
      helmS48(cell, 24, 6 + p.bob, pal);
    }
  }
  return cell;
}

// мелкая арматура для 48-клетки
function helmE(cell, x, y, pal) { cell.r(x, y - 1, 5, 1, pal.metal); cell.r(x - 1, y, 7, 1, pal.metal_d); }
function helmS48(cell, cx, y, pal) { cell.r(cx - 3, y, 6, 2, pal.metal); cell.r(cx - 4, y + 2, 8, 1, pal.metal_d); }
function swordE48(cell, hx, y, phase, pal) {
  if (phase === 1) { line(cell, hx, y + 2, hx + 10, y + 1, pal.metal); cell.set(hx, y + 2, pal.gold); }
  else if (phase === 0) { line(cell, hx, y + 1, hx + 3, y - 6, pal.metal); }
  else { line(cell, hx, y + 2, hx + 2, y + 9, pal.metal); cell.set(hx, y + 2, pal.gold); }
}
function swordGear48(cell, hx, y, phase, pal) {
  if (phase === 1) { line(cell, hx, y + 2, hx + 7, y + 3, pal.metal); cell.set(hx, y + 2, pal.gold); }
  else { line(cell, hx, y + 2, hx + 1, y + 9, pal.metal); }
}
function c48HorseDown(cell, pal) { // павший конь
  cell.r(8, 26, 24, 7, pal.leather); cell.r(8, 26, 24, 2, pal.shield_l);
  cell.r(32, 22, 6, 5, pal.leather); cell.set(36, 24, pal.boot_d);
  for (const lx of [12, 20, 26]) cell.r(lx, 32, 3, 2, pal.leather_d);
}

function drawCart(kind, dir, frame, pal) {
  const cell = new Canvas(48, 48);
  const p = poseFor(frame);
  cartSprite(cell, p, pal, kind === 'supply_cart');
  return cell;
}

function drawUnit(kind, dir, frame, pal) {
  let cell;
  if (INFANTRY.includes(kind)) {
    const mini = drawInfantry(kind, dir, frame, pal);
    cell = new Canvas(32, 32); cell.blit(mini, 4, 5);
  } else if (MOUNTED.includes(kind)) cell = drawMounted(kind, dir, frame, pal);
  else cell = drawCart(kind, frame === 'dead' ? 's' : dir, frame, pal);
  if (dir === 'w') return cell.mirrorX();
  return cell;
}

// ---------- Мирные жители ----------
// 8 типов (как в pixel_kit): земледелец, крестьянин, крестьянка, ребёнок,
// купец, кузнец, строитель, священник. Кадры как у юнитов + работа 0-3.
const CIVS = [
  { id: 'farmer',       label: 'земледелец', prop: 'hoe' },
  { id: 'peasant',      label: 'крестьянин', prop: 'sack' },
  { id: 'peasant_woman', label: 'крестьянка', prop: 'basket', dress: true, hair: true },
  { id: 'child',        label: 'ребёнок', prop: 'ball', small: true },
  { id: 'merchant',     label: 'купец', prop: 'coins' },
  { id: 'blacksmith',   label: 'кузнец', prop: 'hammer' },
  { id: 'builder',      label: 'строитель', prop: 'plank' },
  { id: 'priest',       label: 'священник', prop: 'bless' },
];
const CIV_FRAMES = ['idle0', 'idle1', 'walk0', 'walk1', 'walk2', 'walk3', 'walk4', 'walk5',
  'work0', 'work1', 'work2', 'work3', 'hurt', 'die0', 'die1', 'dead'];
// 4 варианта (a-d): цвет одежды + тон кожи
const CIV_VARIANTS = {
  a: { cloth: '#c9b790', cloth_d: '#a08e68', skin: '#e8b088', skin_d: '#c08055', skin_dd: '#96593a' },
  b: { cloth: '#9a8f6b', cloth_d: '#766c4e', skin: '#d9a06f', skin_d: '#b0764a', skin_dd: '#8a5230' },
  c: { cloth: '#6b7d55', cloth_d: '#52603e', skin: '#c98a5f', skin_d: '#a06a42', skin_dd: '#7a4c2c' },
  d: { cloth: '#7a6a8f', cloth_d: '#5c4e6e', skin: '#a5714a', skin_d: '#835432', skin_dd: '#5f3a20' },
};
function makeCivPal(team, variant) {
  const p = makePal(team);
  const v = CIV_VARIANTS[variant] || CIV_VARIANTS.a;
  for (const [k, hex] of Object.entries(v)) p[k] = HEX(hex);
  p.tunic = p.cloth; p.tunic_d = p.cloth_d; p.tunic_l = p.cloth;
  return p;
}
// реквизит работы: рисуется у ближней руки
function workProp(c, prop, dir, p, pal) {
  const bob = p.bob | 0;
  if (dir === 'e') {
    const hx = 14 + (p.armA | 0), hy = 12 + bob;
    if (prop === 'hoe') { line(c, hx, hy, hx + 5, hy - 7, pal.wood); c.r(hx + 4, hy - 8, 3, 2, pal.metal_d); }
    else if (prop === 'hammer') { line(c, hx, hy, hx + 4, hy - 4, pal.wood); c.r(hx + 3, hy - 6, 4, 3, pal.metal_d); }
    else if (prop === 'sack') disc(c, hx + 3, hy + 3, 3, pal.cloth, pal.cloth_d);
    else if (prop === 'basket') disc(c, hx + 3, hy + 3, 3, pal.leather, pal.leather_d);
    else if (prop === 'ball') disc(c, hx + 4, hy + 4, 2, pal.shield_l, pal.leather_d);
    else if (prop === 'coins') { c.set(hx + 2, hy + 2, pal.gold); c.set(hx + 3, hy + 1, pal.gold); }
    else if (prop === 'plank') { c.r(hx - 1, hy + 2, 8, 2, pal.wood); c.r(hx + 3, hy - 3, 3, 2, pal.metal_d); }
    else if (prop === 'bless') { line(c, hx, hy, hx + 1, hy - 8, pal.skin); c.set(hx + 1, hy - 9, pal.gold); }
  } else {
    const hx = 19 + (p.armB | 0), hy = 12 + bob;
    if (prop === 'hoe') { line(c, hx, hy, hx + 4, hy - 7, pal.wood); c.r(hx + 3, hy - 8, 3, 2, pal.metal_d); }
    else if (prop === 'hammer') { line(c, hx, hy, hx + 3, hy - 4, pal.wood); c.r(hx + 2, hy - 6, 4, 3, pal.metal_d); }
    else if (prop === 'sack') disc(c, hx + 2, hy + 3, 3, pal.cloth, pal.cloth_d);
    else if (prop === 'basket') disc(c, hx + 2, hy + 3, 3, pal.leather, pal.leather_d);
    else if (prop === 'ball') disc(c, hx + 3, hy + 4, 2, pal.shield_l, pal.leather_d);
    else if (prop === 'coins') { c.set(hx + 1, hy + 2, pal.gold); c.set(hx + 2, hy + 1, pal.gold); }
    else if (prop === 'plank') { c.r(hx - 2, hy + 2, 8, 2, pal.wood); c.r(hx + 2, hy - 3, 3, 2, pal.metal_d); }
    else if (prop === 'bless') { line(c, hx, hy, hx, hy - 8, pal.skin); c.set(hx, hy - 9, pal.gold); }
  }
}
function drawCivil(spec, dir, frame, pal) {
  const p = poseFor(frame);
  const phase = frame.startsWith('work') ? +frame.slice(4) : -1;
  if (frame === 'dead') {
    const mini = new Canvas(24, 24);
    deadBody(mini, dir, pal);
    return mini;
  }
  if (spec.small) { // ребёнок: ниже ростом
    const mini = new Canvas(24, 24);
    const bob = p.bob | 0;
    for (const [sx, sh] of [[-3, p.legA | 0], [0, p.legB | 0]]) {
      mini.r(11 + sx + sh, 13 + bob, 3, 4, pal.tunic_d);
      mini.r(11 + sx + sh, 17 + bob, 3, 2, pal.boot);
    }
    mini.r(9, 7 + bob, 7, 6, pal.tunic);
    mini.r(9, 7 + bob, 7, 1, pal.tunic_l);
    mini.r(10, 2 + bob + (p.headDy | 0), 5, 5, pal.skin);
    if (dir === 's') { mini.set(11, 4 + bob, pal.outline); mini.set(13, 4 + bob, pal.outline); }
    if (dir === 'n') mini.r(10, 2 + bob, 5, 3, pal.hair);
    if (phase >= 0) workProp(mini, spec.prop, dir, p, pal);
    return mini;
  }
  const mini = new Canvas(24, 24);
  if (dir === 's') bodyS(mini, p, pal);
  else if (dir === 'n') bodyN(mini, p, pal);
  else bodyE(mini, p, pal);
  if (spec.dress) { // платье: расширяем торс вниз
    mini.r(6, 15, 12, 3, pal.tunic);
    mini.r(6, 17, 12, 1, pal.tunic_d);
  }
  if (spec.hair) { // длинные волосы
    if (dir === 's') mini.r(8, 4, 2, 6, pal.hair), mini.r(14, 4, 2, 6, pal.hair);
    else if (dir === 'e') mini.r(8, 4, 2, 6, pal.hair);
    else mini.r(9, 2, 6, 8, pal.hair);
  }
  if (phase >= 0) workProp(mini, spec.prop, dir, p, pal);
  return mini;
}

// ---------- Сборка листов ----------
const ALL_UNITS = [...INFANTRY, ...MOUNTED, ...CARTS];
const cellSize = kind => (INFANTRY.includes(kind) ? 32 : 48);

function buildSheet(draw, rows, cols, cellW, cellH) {
  const sheet = new Canvas(cols * cellW, rows * cellH);
  const frames = {};
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      const canvas = draw(r, c);
      if (!canvas) continue;
      const ox = c * cellW + ((cellW - canvas.w) >> 1), oy = r * cellH + ((cellH - canvas.h) >> 1);
      for (let y = 0; y < canvas.h; y++) for (let x = 0; x < canvas.w; x++) {
        const px = canvas.get(x, y);
        if (px && px[3]) sheet.set(ox + x, oy + y, [px[0], px[1], px[2]]);
      }
    }
  }
  return sheet;
}

function writeSheet(file, sheet, keyPrefix, cellW, cellH, rows, cols, rowNames, colNames) {
  savePNG(file + '.png', sheet.w, sheet.h, sheet.px);
  const frames = {};
  for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
    frames[`${rowNames[r]}/${colNames[c]}`] = { frame: [c * cellW, r * cellH, cellW, cellH] };
  }
  const meta = { cell: [cellW, cellH], directions: rowNames, frames_order: colNames };
  fs.writeFileSync(file + '.json', JSON.stringify({ frames, meta }, null, 1));
}

function main() {
  fs.mkdirSync(OUT + '/units', { recursive: true });
  fs.mkdirSync(OUT + '/civilians', { recursive: true });
  let files = 0, cells = 0;
  const atlasFrames = { blue: {}, red: {} };

  // юниты: отдельный лист на юнита+команду + общий атлас на команду
  for (const team of ['blue', 'red']) {
    const pal = makePal(team);
    for (const kind of ALL_UNITS) {
      const cw = cellSize(kind), ch = cw;
      const sheet = buildSheet(
        (dirIdx, fi) => drawUnit(kind, DIRECTIONS[dirIdx], FRAMES[fi], pal),
        4, 16, cw, ch);
      writeSheet(`${OUT}/units/${kind}_${team}`, sheet, '', cw, ch, 4, 16, DIRECTIONS, FRAMES);
      files++; cells += 64;
      // в общий атлас — клетка 48 (пехота вписана в центр)
      const big = buildSheet(
        (dirIdx, fi) => drawUnit(kind, DIRECTIONS[dirIdx], FRAMES[fi], pal),
        4, 16, 48, 48);
      const kindIndex = ALL_UNITS.indexOf(kind);
      for (let r = 0; r < 4; r++) for (let c = 0; c < 16; c++) {
        atlasFrames[team][`${kind}/${DIRECTIONS[r]}/${FRAMES[c]}`] =
          { frame: [c * 48, (kindIndex * 4 + r) * 48, 48, 48] };
      }
    }
    const atlas = buildSheet(
      (dirIdx, fi) => drawUnit(ALL_UNITS[Math.floor(dirIdx / 4)], DIRECTIONS[dirIdx % 4], FRAMES[fi], makePal(team)),
      36, 16, 48, 48);
    savePNG(`${OUT}/units_v2_${team}.png`, atlas.w, atlas.h, atlas.px);
    fs.writeFileSync(`${OUT}/units_v2_${team}.json`, JSON.stringify({
      frames: atlasFrames[team],
      meta: { cell: [48, 48], directions: DIRECTIONS, frames_order: FRAMES, units: ALL_UNITS },
    }, null, 1));
    files++;
  }

  // мирные жители: лист на тип+вариант (команда blue только — жители нейтральны)
  for (const variant of ['a', 'b', 'c', 'd']) {
    const pal = makeCivPal('blue', variant);
    for (const spec of CIVS) {
      const sheet = buildSheet(
        (dirIdx, fi) => drawCivil(spec, DIRECTIONS[dirIdx], CIV_FRAMES[fi], pal),
        4, 16, 24, 24);
      writeSheet(`${OUT}/civilians/civ_${spec.id}_${variant}`, sheet, '', 24, 24, 4, 16, DIRECTIONS, CIV_FRAMES);
      files++; cells += 64;
    }
  }

  console.log(`Готово: ${files} файлов, ${cells} кадров -> ${OUT}`);
}

main();



