/*!
 * Aldmark loading-screen pattern
 * Расставляет деревья, холмы и траву по контуру карты. Без зависимостей.
 *
 * Использование:
 *   <svg id="map"></svg>
 *   <script src="aldmark-pattern.js"></script>
 *   <script>
 *     AldmarkPattern.render(document.getElementById('map'), {
 *       outer:   [[x,y],...],   // контур карты
 *       kingdom: [[x,y],...],   // контур королевства (остаётся пустым)
 *       seed: 7,                // одинаковый seed = одинаковая раскладка
 *       density: 1,             // 0.6 низкая, 1 средняя, 1.5 высокая
 *       castle: true            // стены, башни, ворота и дорога (false = без замка)
 *     });
 *   </script>
 */
(function (global) {
  var NS = 'http://www.w3.org/2000/svg';
  var SPRITES =
    '<symbol id="ald-tree" viewBox="0 0 24 24"><path d="M12 15v6" stroke="#5a4a32" stroke-width="1.6" stroke-linecap="round" fill="none"/><circle cx="12" cy="10" r="7.5" fill="#e4cb9a" stroke="#5a4a32" stroke-width="1.4"/><path d="M8.5 8.5q1.5-2 3.5-1.6" stroke="#5a4a32" stroke-width="1" fill="none" stroke-linecap="round" opacity=".6"/></symbol>' +
    '<symbol id="ald-pine" viewBox="0 0 24 24"><path d="M12 19v3" stroke="#5a4a32" stroke-width="1.6" stroke-linecap="round"/><path d="M12 2L20 19H4Z" fill="#e4cb9a" stroke="#5a4a32" stroke-width="1.4" stroke-linejoin="round"/><path d="M12 8l3.5 7M12 8l-3.5 7" stroke="#5a4a32" stroke-width=".9" opacity=".5" fill="none"/></symbol>' +
    '<symbol id="ald-bush" viewBox="0 0 24 24"><circle cx="12" cy="13" r="4.5" fill="#e4cb9a" stroke="#5a4a32" stroke-width="1.3"/></symbol>' +
    '<symbol id="ald-hill" viewBox="0 0 36 20"><path d="M3 17Q18-8 33 17" fill="none" stroke="#2b2a28" stroke-width="1.8" stroke-linecap="round"/><path d="M10 14l3 1M24 14l-3 1" stroke="#2b2a28" stroke-width="1" stroke-linecap="round" opacity=".6"/></symbol>' +
    '<symbol id="ald-tuft" viewBox="0 0 16 10"><path d="M3 9l1-5M8 9V2M13 9l-1-5" stroke="#b9a37a" stroke-width="1.2" stroke-linecap="round" fill="none"/></symbol>' +
    '<symbol id="ald-crown" viewBox="0 0 32 28"><path d="M3 22l-1-14 8 6 6-10 6 10 8-6-1 14Z" fill="#2b2a28"/><rect x="3" y="24" width="26" height="3" fill="#2b2a28"/></symbol>' +
    '<symbol id="ald-wall_1" viewBox="0 0 40 12" preserveAspectRatio="none"><rect x="0" y="3" width="40" height="8" fill="#e4cb9a"/><path d="M0 7H40" stroke="#b9a37a" stroke-width=".8" stroke-dasharray="2 2"/><path d="M0 3H40M0 11H40" stroke="#2b2a28" stroke-width="1.5"/><g fill="#e4cb9a" stroke="#2b2a28" stroke-width="1.2"><rect x="2" y=".6" width="4" height="2.4"/><rect x="10" y=".6" width="4" height="2.4"/><rect x="18" y=".6" width="4" height="2.4"/><rect x="26" y=".6" width="4" height="2.4"/><rect x="34" y=".6" width="4" height="2.4"/></g></symbol>' +
    '<symbol id="ald-wall_2" viewBox="0 0 40 12" preserveAspectRatio="none"><rect x="0" y="3" width="40" height="8" fill="#e4cb9a"/><path d="M0 3H40M0 11H40" stroke="#2b2a28" stroke-width="1.5"/><g fill="#2b2a28"><rect x="7.3" y="5" width="1.4" height="4"/><rect x="19.3" y="5" width="1.4" height="4"/><rect x="31.3" y="5" width="1.4" height="4"/></g><g fill="#e4cb9a" stroke="#2b2a28" stroke-width="1.2"><rect x="2" y=".6" width="4" height="2.4"/><rect x="10" y=".6" width="4" height="2.4"/><rect x="18" y=".6" width="4" height="2.4"/><rect x="26" y=".6" width="4" height="2.4"/><rect x="34" y=".6" width="4" height="2.4"/></g></symbol>' +
    '<symbol id="ald-wall_3" viewBox="0 0 40 12" preserveAspectRatio="none"><rect x="0" y="3" width="40" height="8" fill="#e4cb9a"/><path d="M0 3H40M0 11H40" stroke="#2b2a28" stroke-width="1.5"/><path d="M15 3.5l2 3-2.2 2 2.4 2.5" stroke="#2b2a28" stroke-width="1" fill="none" stroke-linejoin="round"/><g fill="#e4cb9a" stroke="#2b2a28" stroke-width="1.2"><rect x="2" y=".6" width="4" height="2.4"/><rect x="10" y=".6" width="4" height="2.4"/><rect x="34" y=".6" width="4" height="2.4"/></g><g fill="#b9a37a"><circle cx="22" cy="2" r="1.1"/><circle cx="26.5" cy="2.4" r=".9"/></g></symbol>' +
    '<symbol id="ald-tower_round" viewBox="0 0 28 28"><circle cx="14" cy="14" r="12" fill="#e4cb9a" stroke="#2b2a28" stroke-width="1.7"/><circle cx="14" cy="14" r="8.6" fill="none" stroke="#2b2a28" stroke-width="1.1" stroke-dasharray="3.2 2.2"/><circle cx="14" cy="14" r="4.6" fill="#f4e8d0" stroke="#2b2a28" stroke-width="1.2"/></symbol>' +
    '<symbol id="ald-tower_square" viewBox="0 0 28 28"><rect x="3" y="3" width="22" height="22" fill="#e4cb9a" stroke="#2b2a28" stroke-width="1.7" stroke-linejoin="round"/><rect x="7" y="7" width="14" height="14" fill="none" stroke="#2b2a28" stroke-width="1.1" stroke-dasharray="3 2.2"/><rect x="10.2" y="10.2" width="7.6" height="7.6" fill="#f4e8d0" stroke="#2b2a28" stroke-width="1.2"/></symbol>' +
    '<symbol id="ald-gate" viewBox="0 0 48 16"><rect x="12" y="3" width="24" height="10" fill="#e4cb9a"/><path d="M12 3H36M12 13H36" stroke="#2b2a28" stroke-width="1.5"/><rect x="18" y="4.6" width="12" height="6.8" fill="#5a4a32" stroke="#2b2a28" stroke-width="1.1"/><path d="M21 4.8v6.4M24 4.8v6.4M27 4.8v6.4" stroke="#e4cb9a" stroke-width=".8"/><rect x="1" y="1" width="13" height="14" fill="#e4cb9a" stroke="#2b2a28" stroke-width="1.6"/><rect x="34" y="1" width="13" height="14" fill="#e4cb9a" stroke="#2b2a28" stroke-width="1.6"/><rect x="4.5" y="4.5" width="6" height="7" fill="none" stroke="#2b2a28" stroke-width="1"/><rect x="37.5" y="4.5" width="6" height="7" fill="none" stroke="#2b2a28" stroke-width="1"/></symbol>';


  function rng(a) { return function () { a |= 0; a = a + 0x6D2B79F5 | 0; var t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
  function inside(p, poly) { var c = false; for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) { var a = poly[i], b = poly[j]; if ((a[1] > p[1]) !== (b[1] > p[1]) && p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]) c = !c; } return c; }
  function edgeDist(p, poly) { var m = 1e9; for (var i = 0; i < poly.length; i++) { var a = poly[i], b = poly[(i + 1) % poly.length], dx = b[0] - a[0], dy = b[1] - a[1], t = ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy); t = Math.max(0, Math.min(1, t)); m = Math.min(m, Math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dy)); } return m; }
  function d(a, b) { return Math.hypot(a[0] - b[0], a[1] - b[1]); }


  function scaleOf(outer) { var xs = outer.map(function (p) { return p[0]; }), ys = outer.map(function (p) { return p[1]; }); return Math.sqrt((Math.max.apply(0, xs) - Math.min.apply(0, xs)) * (Math.max.apply(0, ys) - Math.min.apply(0, ys)) / (810 * 860)); }
  function segDist(p, pts) { var m = 1e9; for (var i = 0; i < pts.length - 1; i++) { var a = pts[i], b = pts[i + 1], dx = b[0] - a[0], dy = b[1] - a[1], t = ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy || 1); t = Math.max(0, Math.min(1, t)); m = Math.min(m, Math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dy)); } return m; }

  /** Стены, башни, ворота и дорога. Тот же seed = тот же замок. */
  function generateCastle(o) {
    var OUTER = o.outer, K = o.kingdom;
    if (!K || K.length < 3) return null;
    var k = scaleOf(OUTER), R = rng((o.seed || 1) * 7919 + 13), S = 1.45 * k;
    var tileLen = 40 * S, th = 12 * S, towerOff = 13 * S, gl = 48 * S;
    var cx = 0, cy = 0; K.forEach(function (p) { cx += p[0]; cy += p[1]; }); cx /= K.length; cy /= K.length;
    var edges = K.map(function (a, i) {
      var b = K[(i + 1) % K.length], L = d(a, b), ux = (b[0] - a[0]) / L, uy = (b[1] - a[1]) / L, nx = uy, ny = -ux;
      if (nx * ((a[0] + b[0]) / 2 - cx) + ny * ((a[1] + b[1]) / 2 - cy) < 0) { nx = -nx; ny = -ny; }
      return { a: a, L: L, u: [ux, uy], n: [nx, ny], ang: Math.atan2(nx, -ny) * 180 / Math.PI }; // локальный "верх" плитки смотрит наружу
    });
    var cand = []; edges.forEach(function (e, i) { if (e.L > 110 * k) cand.push(i); });
    var gi = cand.length ? cand[Math.floor(R() * cand.length)] : 0;
    var walls = [], towers = [], gate = null;
    function pt(e, t) { return [e.a[0] + e.u[0] * t, e.a[1] + e.u[1] * t]; }
    function fill(e, s0, s1) {
      var len = s1 - s0; if (len < tileLen * .4) return;
      var n = Math.max(1, Math.round(len / tileLen)), w = len / n;
      for (var j = 0; j < n; j++) {
        var q = pt(e, s0 + w * (j + .5)), r = R();
        walls.push({ t: r < .14 ? 'wall_3' : r < .38 ? 'wall_2' : 'wall_1', x: q[0], y: q[1], a: e.ang, len: w + .8, h: th });
      }
    }
    edges.forEach(function (e, i) {
      if (i === gi) {
        var tg = e.L * (.35 + .3 * R()), g0 = Math.max(towerOff, tg - gl / 2), g1 = g0 + gl, q = pt(e, g0 + gl / 2);
        if (g1 > e.L - towerOff) { g1 = e.L - towerOff; g0 = g1 - gl; q = pt(e, g0 + gl / 2); }
        gate = { t: 'gate', x: q[0], y: q[1], a: e.ang, len: gl, h: 16 * S, n: e.n };
        fill(e, towerOff, g0); fill(e, g1, e.L - towerOff);
      } else fill(e, towerOff, e.L - towerOff);
    });
    K.forEach(function (p, i) {
      towers.push({ t: R() < .6 ? 'tower_round' : 'tower_square', x: p[0], y: p[1], s: 28 * S * (.95 + .25 * R()), a: edges[i].ang });
    });
    // дорога от ворот к краю карты, с изгибами
    var g = gate, n = g.n, perp = [-n[1], n[0]], road = [[g.x + n[0] * 8 * S, g.y + n[1] * 8 * S]], dist = 8 * S, step = 38 * k;
    for (var i = 1; i < 80; i++) {
      dist += step;
      var off = (R() - .5) * 34 * k, p = [g.x + n[0] * dist + perp[0] * off, g.y + n[1] * dist + perp[1] * off];
      if (!inside(p, OUTER) || edgeDist(p, OUTER) < 10 * k) break;
      road.push(p);
    }
    var last = road[road.length - 1], q = last.slice(), dir = [n[0], n[1]];
    for (var j = 0; j < 400 && inside([q[0] + dir[0] * 4, q[1] + dir[1] * 4], OUTER) && edgeDist(q, OUTER) > 3; j++) q = [q[0] + dir[0] * 4, q[1] + dir[1] * 4];
    road.push(q);
    return { walls: walls, towers: towers, gate: gate, road: road };
  }

  /** Возвращает список элементов раскладки (без отрисовки). */
  function generate(o) {
    var OUTER = o.outer, KING = o.kingdom || [], mult = o.density || 1, R = rng(o.seed || 1);
    var xs = OUTER.map(function (p) { return p[0]; }), ys = OUTER.map(function (p) { return p[1]; });
    var bb = [Math.min.apply(0, xs), Math.min.apply(0, ys), Math.max.apply(0, xs), Math.max.apply(0, ys)];
    var k = scaleOf(OUTER); // масштаб относительно эталонной карты
    var castle = o.castle === false ? null : generateCastle(o), roadPts = castle ? castle.road : [];
    var items = [], placed = [];
    function ok(p, m) {
      var mk = m * k, km = (m + (castle ? 16 : 0)) * k;
      return inside(p, OUTER) && edgeDist(p, OUTER) > mk && (!KING.length || (!inside(p, KING) && edgeDist(p, KING) > km)) && (roadPts.length < 2 || segDist(p, roadPts) > (m + 8) * k);
    }
    function free(p, m) { m *= k; return placed.every(function (q) { return d(p, q) >= m; }); }
    function rand(a, b) { return (a + R() * (b - a)) * k; }
    function randU(a, b) { return a + R() * (b - a); }
    function gauss() { return (R() + R() + R() - 1.5) * 1.4; }
    function rp() { return [bb[0] + R() * (bb[2] - bb[0]), bb[1] + R() * (bb[3] - bb[1])]; }
    var i, t, tries, p, c;

    for (var f = 0, nF = Math.round(7 * mult); f < nF; f++) {
      t = 0; do { c = rp(); t++; } while (!ok(c, 30) && t < 300);
      var rad = rand(35, 80), n = Math.round(randU(14, 34) * mult), pineBias = R() < .4;
      for (i = 0, tries = 0; i < n && tries < n * 12; tries++) {
        p = [c[0] + gauss() * rad, c[1] + gauss() * rad];
        if (!ok(p, 16) || !free(p, 13)) continue;
        placed.push(p); i++;
        var pine = R() < (pineBias ? .7 : .25);
        items.push({ t: pine ? 'pine' : 'tree', x: p[0], y: p[1], s: pine ? rand(15, 21) : rand(14, 22) });
      }
    }
    for (i = 0, tries = 0; i < Math.round(16 * mult) && tries < 500; tries++) {
      p = rp(); if (!ok(p, 16) || !free(p, 40)) continue; placed.push(p); i++;
      items.push({ t: R() < .3 ? 'bush' : 'tree', x: p[0], y: p[1], s: rand(10, 15) });
    }
    var hills = [];
    for (i = 0, tries = 0; i < Math.round(24 * mult) && tries < 900; tries++) {
      p = rp(); if (!ok(p, 26) || !free(p, 22)) continue;
      if (!hills.every(function (q) { return d(p, q) >= 70 * k; })) continue;
      hills.push(p); placed.push(p); i++;
      items.push({ t: 'hill', x: p[0], y: p[1], w: rand(30, 46) });
    }
    var tufts = [];
    for (i = 0, tries = 0; i < Math.round(110 * mult) && tries < 2500; tries++) {
      p = rp(); if (!ok(p, 14)) continue;
      if (!free(p, 12) || !tufts.every(function (q) { return d(p, q) >= 26 * k; })) continue;
      tufts.push(p); i++;
      items.push({ t: 'tuft', x: p[0], y: p[1], w: rand(10, 15) });
    }
    items.sort(function (a, b) { return a.y - b.y; });
    return items;
  }

  function el(n, a, parent) { var e = document.createElementNS(NS, n); for (var k in a) e.setAttribute(k, a[k]); parent.appendChild(e); return e; }
  function pathOf(poly) { return 'M' + poly.map(function (p) { return p.join(','); }).join('L') + 'Z'; }

  /** Рисует карту + значки в переданный <svg>. */
  function render(svg, o) {
    var C = { paper: '#f4e8d0', ink: '#2b2a28', tan: '#e4cb9a' };
    var items = generate(o);
    var xs = o.outer.map(function (p) { return p[0]; }), ys = o.outer.map(function (p) { return p[1]; });
    var pad = 30, x0 = Math.min.apply(0, xs) - pad, y0 = Math.min.apply(0, ys) - pad;
    if (!svg.getAttribute('viewBox')) svg.setAttribute('viewBox', [x0, y0, Math.max.apply(0, xs) - x0 + pad, Math.max.apply(0, ys) - y0 + pad].join(' '));
    svg.innerHTML = '<defs>' + SPRITES + '</defs>';
    if (o.background !== false) el('path', { d: pathOf(o.outer), fill: C.paper, stroke: C.ink, 'stroke-width': 6, 'stroke-linejoin': 'round' }, svg);
    var castle = o.castle === false ? null : generateCastle(o);
    if (castle && castle.road.length > 1) {
      var r = castle.road, dd = 'M' + r[0].join(',');
      for (var i = 1; i < r.length - 1; i++) dd += 'Q' + r[i].join(',') + ' ' + ((r[i][0] + r[i + 1][0]) / 2) + ',' + ((r[i][1] + r[i + 1][1]) / 2);
      dd += 'L' + r[r.length - 1].join(',');
      el('path', { d: dd, fill: 'none', stroke: '#5a4a32', 'stroke-width': 1.8, 'stroke-dasharray': '5 3', 'stroke-linecap': 'round' }, svg);
    }
    items.forEach(function (it) {
      if (it.t === 'hill') el('use', { href: '#ald-hill', x: it.x - it.w / 2, y: it.y - it.w * .28, width: it.w, height: it.w * .56 }, svg);
      else if (it.t === 'tuft') el('use', { href: '#ald-tuft', x: it.x - it.w / 2, y: it.y - it.w * .31, width: it.w, height: it.w * .625 }, svg);
      else el('use', { href: '#ald-' + it.t, x: it.x - it.s / 2, y: it.y - it.s, width: it.s, height: it.s }, svg);
    });
    function put(id, x, y, w, h, a) { el('use', { href: '#ald-' + id, x: -w / 2, y: -h / 2, width: w, height: h, transform: 'translate(' + x + ' ' + y + ') rotate(' + a + ')' }, svg); }
    if (o.kingdom && o.kingdom.length) {
      el('path', { d: pathOf(o.kingdom), fill: C.tan, stroke: C.ink, 'stroke-width': castle ? 2 : 4, 'stroke-linejoin': 'round' }, svg);
      if (castle) {
        castle.walls.forEach(function (w) { put(w.t, w.x, w.y, w.len, w.h, w.a); });
        put('gate', castle.gate.x, castle.gate.y, castle.gate.len, castle.gate.h, castle.gate.a);
        castle.towers.forEach(function (t) { put(t.t, t.x, t.y, t.s, t.s, t.t === 'tower_square' ? t.a : 0); });
      } else o.kingdom.forEach(function (p) { el('circle', { cx: p[0], cy: p[1], r: 6, fill: C.paper, stroke: C.ink, 'stroke-width': 3 }, svg); });
      var cx = 0, cy = 0; o.kingdom.forEach(function (p) { cx += p[0]; cy += p[1]; }); cx /= o.kingdom.length; cy /= o.kingdom.length;
      el('use', { href: '#ald-crown', x: cx - 18, y: cy - 16, width: 36, height: 32 }, svg);
    }
    return items;
  }

  global.AldmarkPattern = { generate: generate, generateCastle: generateCastle, render: render, sprites: SPRITES };
})(typeof window !== 'undefined' ? window : this);
