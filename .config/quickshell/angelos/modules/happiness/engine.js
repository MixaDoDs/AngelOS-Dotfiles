.pragma library
// Happiness · тестовая прогонка: раскладка по сиду, 2.5D-физика вещей, попадание, сохранение.
// Координаты — арт-пиксели панорамы 1936×376. Вещь: x (левый край), g (линия основания: где она
// стоит — на полу или на поверхности), h (высота над этой линией). Экран: top = g − h − высота.
// Глубина = g: больше — ближе. Неподвижное перед вещью рисуется сверху, если его base_y > g.

var D = null;        // data.json
var hitF = {};       // форма → биты попадания
var hitO = [];       // неподвижное → биты
var hitFigure = null;
var items = [];      // вещи в комнате
var S = null;        // сохраняемое состояние (seed, broken, spills, computer)

var G = 900;         // ускорение падения, арт-px/с²
var LIFT = 7;        // на сколько вещь приподнята в руке
var SAVE_VERSION = 3;
var MONITOR_REPAIR_DELAY = 30000;

// ── данные ───────────────────────────────────────────────────────────
var B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
function unb64(s) {
    var out = [], buf = 0, nb = 0;
    for (var i = 0; i < s.length; i++) {
        var v = B64.indexOf(s[i]);
        if (v < 0) continue;
        buf = (buf << 6) | v; nb += 6;
        if (nb >= 8) { nb -= 8; out.push((buf >> nb) & 255); }
    }
    return out;
}
function bits(b64, n) {
    var by = unb64(b64), out = new Uint8Array(n);
    for (var i = 0; i < n; i++)
        out[i] = (by[i >> 3] >> (7 - (i & 7))) & 1;
    return out;
}

function init(data) {
    D = data;
    hitF = {};
    for (var f in D.forms) hitF[f] = bits(D.forms[f].hit, D.forms[f].w * D.forms[f].h);
    hitO = D.occluders.map(function (o) { return bits(o.hit, o.w * o.h); });
    var m = D.closeup.mouse;
    m.bits = bits(m.hit, m.w * m.h);
    var figure = D.figure;
    hitFigure = figure ? bits(figure.hit, figure.w * figure.h) : null;
}

function clamp(n, lo, hi) { return Math.max(lo, Math.min(hi, n)); }

function moveMouse(dx, dy) {
    var p = D.closeup.pad, m = D.closeup.mouse;
    S.mouse = [clamp(S.mouse[0] + dx * 0.29, p[0], p[2] - m.w),
               clamp(S.mouse[1] + dy * 0.26, p[1], p[3] - m.h)];
    if (!S.broken) {
        var travelX = p[2] - p[0] - m.w, travelY = p[3] - p[1] - m.h;
        S.cursor = [clamp(S.cursor[0] + dx / travelX, 0, 1),
                    clamp(S.cursor[1] + dy / travelY, 0, 1)];
    }
}

function onFigure(cx, cy) {
    if (!hitFigure) return false;
    var f = D.figure, px = Math.floor(cx), py = Math.floor(cy), x = px - f.x, y = py - f.y;
    return x >= 0 && y >= 0 && x < f.w && y < f.h && hitFigure[y * f.w + x] === 1
        && !covered(px, py, f.y + f.h + 0.6);
}

// ── раскладка по сиду: тот же порядок вызовов, что в pack/tools/preview.py ──
function Rng(seed) { this.s = seed >>> 0; }
Rng.prototype.next = function () {
    this.s = (this.s + 0x6D2B79F5) >>> 0;
    var t = this.s;
    t = Math.imul(t ^ (t >>> 15), t | 1) >>> 0;
    t = (t ^ ((t + (Math.imul(t ^ (t >>> 7), t | 61) >>> 0)) >>> 0)) >>> 0;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
Rng.prototype.range = function (a, b) { return a + (b - a) * this.next(); };
Rng.prototype.pick = function (w) {
    var keys = Object.keys(w).sort(), total = 0, i;
    for (i = 0; i < keys.length; i++) total += w[keys[i]];
    var r = this.next() * total;
    for (i = 0; i < keys.length; i++) { r -= w[keys[i]]; if (r < 0) return keys[i]; }
    return keys[keys.length - 1];
};

function size(form) { var f = D.forms[form]; return [f.w, f.h]; }

function floorBack(x) {
    var p = D.floor.back;
    for (var i = 0; i + 1 < p.length; i++)
        if (p[i][0] <= x && x <= p[i + 1][0])
            return p[i][1] + (p[i + 1][1] - p[i][1]) * (x - p[i][0]) / Math.max(1, p[i + 1][0] - p[i][0]);
    return p[p.length - 1][1];
}

function floorMinimum(it, x) {
    return floorBack(x) + (it.thing === "chair" && D.floor.camera ? 12 : 2);
}

function blockedAt(x0, x1, base) {
    for (var k in D.floor.blocked) {
        var poly = D.floor.blocked[k], xs = poly.map(function (q) { return q[0]; }),
            ys = poly.map(function (q) { return q[1]; });
        if (x1 > Math.min.apply(null, xs) && x0 < Math.max.apply(null, xs) && base < Math.max.apply(null, ys))
            return Math.max.apply(null, ys);
    }
    return 0;
}

function overlap(a, b) {
    var ix = Math.max(0, Math.min(a[2], b[2]) - Math.max(a[0], b[0]));
    var iy = Math.max(0, Math.min(a[3], b[3]) - Math.max(a[1], b[1]));
    return ix * iy / Math.max(1, (a[2] - a[0]) * (a[3] - a[1]));
}

function formFor(thing, slot, rng) {
    var forms = thing.forms;
    var hanging = forms.filter(function (f) { return /_hanging$/.test(f); });
    if (["hooks", "wardrobe_handles", "chair", "radiator"].indexOf(slot) >= 0 && hanging.length) return hanging[0];
    if (thing.start) return thing.start[Math.floor(rng.next() * thing.start.length)];
    var heap = forms.filter(function (f) { return /_(heap|flat)$/.test(f); });
    if (heap.length) return heap[Math.floor(rng.next() * heap.length)];
    if (thing.rolls && rng.next() < 0.4) return thing.rolls;
    return forms[0];
}

function place(slots, slot, form, rng, placed, hooksFree) {
    var wh = size(form), w = wh[0], h = wh[1];
    var fixed = D.fixed_places;
    if (fixed[slot]) return { form: form, x: fixed[slot].x - Math.floor(w / 2), base: fixed[slot].base_y };
    if (slot === "hooks") {
        if (!hooksFree.length) return null;
        var hk = hooksFree.splice(Math.floor(rng.next() * hooksFree.length), 1)[0];
        return { form: form, x: hk[0] - Math.floor(w / 2), top: hk[1], base: hk[1] + h, hung: true };
    }
    if (slot === "wardrobe_handles") {
        var hd = D.hang.wardrobe_handles[0];
        return { form: form, x: hd[0] - Math.floor(w / 2), top: hd[1] - 6, base: 303, hung: true };
    }
    if (slot === "radiator") {
        var rx = D.surfaces.radiator.x;
        return { form: form, x: Math.floor(rng.range(rx[0], rx[1] - w)), top: 164, base: 253, hung: true };
    }
    if (slot === "chair") return { form: form, x: 960 - Math.floor(w / 2), top: 196, base: 286, hung: true };
    var s = slots[slot];
    if (!s || !s.surface) return null;
    var surf = D.surfaces[s.surface];
    for (var t = 0; t < 12; t++) {
        var x0 = Math.floor(rng.range(s.x[0], Math.max(s.x[0], s.x[1] - w))), base;
        if (s.surface === "floor") {
            base = Math.floor(rng.range(s.y[0], s.y[1]));
            if (base < floorBack(x0 + w / 2) + 4 || blockedAt(x0, x0 + w, base)) continue;
        } else {
            var yr = s.y || surf.y;
            base = Math.floor(rng.range(yr[0], yr[1] + 1));
        }
        var box = [x0, base - h, x0 + w, base];
        if (placed.some(function (p) { return p.box && overlap(box, p.box) > 0.45; })) continue;
        return { form: form, x: x0, base: base, box: box, surface: s.surface };
    }
    return null;
}

function layout(seed) {
    var slots = {};
    D.slots.forEach(function (s) { slots[s.id] = s; });
    var rng = new Rng(seed), placed = [], hidden = [];
    var hooksFree = D.hang.hooks.map(function (h) { return h.slice(); });
    Object.keys(D.things).sort().forEach(function (name) {
        var thing = D.things[name];
        for (var i = 0; i < (thing.count || 0); i++) {
            var slot = rng.pick(thing.slots), form = formFor(thing, slot, rng);
            var p = place(slots, slot, form, rng, placed, hooksFree);
            if (!p) hidden.push([name, slot]);
            else { p.thing = name; p.slot = slot; placed.push(p); }
        }
    });
    // одежда «в куче белья» — комьями поверх корзины
    var basket = null;
    placed.forEach(function (p) { if (p.thing === "laundry_basket") basket = p; });
    var cx = basket ? basket.x + Math.floor(size(basket.form)[0] / 2) : 1240;
    var bb = basket ? basket.base : 300, lift = basket ? size(basket.form)[1] - 8 : 0, k = 0;
    hidden = hidden.filter(function (hs) {
        if (hs[1] !== "laundry") return true;
        var forms = D.things[hs[0]].forms;
        var form = forms.find(function (f) { return /_heap$/.test(f); }) || forms[0];
        var wh = size(form);
        placed.push({ form: form, x: cx - Math.floor(wh[0] / 2) + (k % 2 ? 12 : -12),
                      top: bb - lift - wh[1] + 6 - 7 * Math.floor(k / 2), base: bb + 1 + k,
                      thing: hs[0], slot: "laundry", hung: true });
        k++;
        return false;
    });
    return { placed: placed, hidden: hidden };
}

// ── состояние ────────────────────────────────────────────────────────
function fresh(seed) {
    var L = layout(seed);
    held = -1;
    S = { v: SAVE_VERSION, seed: seed, broken: false, spills: [], screenWin: -1, cursor: [0.5, 0.5],
          mouse: [D.closeup.mouse.x, D.closeup.mouse.y], hidden: L.hidden, cam: 648, woke: false };
    items = L.placed.map(function (p, i) {
        var wh = size(p.form);
        return { id: p.thing + "#" + i, thing: p.thing, form: p.form, x: p.x, g: p.base,
                 h: p.hung ? p.base - wh[1] - p.top : 0, top: p.hung ? p.top : null,
                 mode: p.hung ? "hung" : "rest", vx: 0, vg: 0, vh: 0, full: p.thing === "can",
                 surface: p.surface && p.surface !== "floor" ? p.surface : null };
    });
    addFixtures(L.placed, true);
    updateLaundry(byThing("laundry_basket"));
}

function snapshot() {
    return JSON.stringify({ state: S, items: items.map(function (inRoom, i) {
        var it = i === held ? pickedUp : inRoom;
        if (held >= 0 && nudged[it.id]) it = Object.assign({}, it, nudged[it.id]);
        return { id: it.id, thing: it.thing, form: it.form, x: Math.round(it.x * 10) / 10,
                 g: Math.round(it.g * 10) / 10, h: it.mode === "fly" ? 0 : Math.round(it.h * 10) / 10, top: it.top,
                 mode: it.mode === "fly" ? "rest" : it.mode, full: it.full,
                 surface: it.surface || null, owner: it.owner, attachment: it.attachment, dock: it.dock,
                 putAt: it.putAt, yaw: it.yaw, pitch: it.pitch };
    }) });
}

function supportedSaveVersion(version) { return version === 1 || version === 2 || version === SAVE_VERSION; }

function desktopSession(text) {
    try {
        var s = JSON.parse(text).state;
        if (!s || !supportedSaveVersion(s.v)) throw new Error("Unknown save version");
        return {introduced: s.desktopIntroduced === true,
                active: s.desktopActive === true || (s.desktopActive === undefined && s.desktopIntroduced === true),
                output: typeof s.desktopOutput === "string" ? s.desktopOutput : ""};
    } catch (_) {
        return {introduced: false, active: false, output: ""};
    }
}

function setDesktop(active, output) {
    S.desktopActive = active;
    if (output) S.desktopOutput = output;
}

function restore(text, now) {
    try {
        var o = JSON.parse(text);
        if (!o || !o.state || !supportedSaveVersion(o.state.v)) return false;
        S = o.state;
        held = -1;
        items = o.items.map(function (it) { it.vx = it.vg = it.vh = 0; return it; });
        if (S.v === 1) {
            var p = D.closeup.pad, m = D.closeup.mouse;
            S.mouse = [p[0] + S.cursor[0] * (p[2] - p[0] - m.w),
                       p[1] + S.cursor[1] * (p[3] - p[1] - m.h)];
            addFixtures(layout(S.seed).placed, false);
        }
        if (S.v < SAVE_VERSION) {
            // Старые сборки сохраняли поломку без силы удара.
            S.broken = false;
            S.v = SAVE_VERSION;
        }
        if (S.broken) {
            var time = now ?? Date.now();
            if (!Number.isFinite(S.repairAt) || S.repairAt <= 0)
                S.repairAt = time + MONITOR_REPAIR_DELAY;
            repairMonitor(time);
        }
        updateLaundry(byThing("laundry_basket"));
        items.forEach(function (it) {
            if (it.mode === "rest") { it.h = 0; settle(it); }
        });
        syncAttached();
        return true;
    } catch (e) { return false; }
}

function repairMonitor(now) {
    if (!S.broken || !(now >= S.repairAt)) return false;
    S.broken = false;
    delete S.repairAt;
    return true;
}

// ── геометрия вещи ──────────────────────────────────────────────────
function dims(it) { return size(it.form); }

function itemYaw(it) {
    if (it.yaw !== undefined) return it.yaw;
    if (it.thing !== "chair") return 0;
    if (it.form === "chair_side") return Math.PI / 2;
    var view = D.chair_view, dx = it.x + dims(it)[0] / 2 - view.center;
    return dx < -view.span ? -Math.PI / 4 : dx > view.span ? Math.PI / 4 : 0;
}

function visualForm(it, yaw) {
    if (it.thing !== "chair") return displayForm(it);
    var angle = yaw === undefined ? itemYaw(it) : yaw;
    var frame = (Math.round(angle / (Math.PI / 4)) % 8 + 8) % 8;
    return "chair_turn_" + frame;
}

function canRotate(it) {
    if (!it || it.form === "plate_shards") return false;
    var body = D.things[it.thing].body;
    return it.thing === "chair" || body === "rigid" || body === "cloth";
}

function spriteAngle(it) {
    if (it.thing === "chair" || (it.mode !== "fly" && it.mode !== "held")) return 0;
    return Math.round((it.pitch || 0) * 12 / Math.PI) * 15;
}

function displayForm(it) {
    return (it.mode === "held" || it.mode === "fly") && it.carryForm ? it.carryForm : it.form;
}

function displayDims(it) { return size(visualForm(it)); }

function floorItem(it) {
    return it.mode !== "hung" && it.mode !== "stored" && !it.surface
        && it.g >= floorBack(it.x + dims(it)[0] / 2) - 1;
}

function floorScale(it) {
    var camera = D.floor.camera;
    if (!camera || !floorItem(it)) return 1;
    var horizon = camera.y - camera.focal * Math.tan(camera.pitch);
    var reference = it.thing === "rug" ? D.fixed_places.rug_place.base_y : camera.reference;
    return (it.g - horizon) / (reference - horizon);
}

function spriteRect(it) {
    var wh = dims(it), draw = displayDims(it), scale = spriteScale(it);
    var w = Math.max(1, Math.round(draw[0] * scale)), h = Math.max(1, Math.round(draw[1] * scale));
    return [Math.round((wh[0] - w) / 2), wh[1] - h, w, h];
}

function parentOf(it) {
    return it.owner ? items.find(function (parent) { return parent.id === it.owner; }) : null;
}

function spriteScale(it) {
    var parent = parentOf(it);
    return parent && parent.thing === "chair" ? floorScale(parent) : floorScale(it);
}

function top(it) { return it.mode === "hung" ? it.top : Math.round(it.g - it.h - dims(it)[1]); }
function z(it) {
    if (it.form === "rug_flat" && it.mode === "rest" && floorItem(it)) return 0;
    return it.g + (it.mode === "held" ? 0.2 : 0);
}
function visible(it) { return it.mode !== "stored"; }
function byThing(name) { return items.find(function (it) { return it.thing === name; }); }
function mass(it) { return D.things[it.thing].mass || 0.1; }
function heavy(it) { return mass(it) >= 6; }

function fixture(name, form, x, g) {
    var it = { id: name + "#fixture", thing: name, form: form, x: x, g: g, h: 0,
               mode: "rest", vx: 0, vg: 0, vh: 0 };
    items.push(it);
    return it;
}

function addFixtures(placed, isFresh) {
    fixture("trashbag", "trashbag_folded", 1052, 315);
    var chair = byThing("chair"), basket = byThing("laundry_basket");
    var at = placed.find(function (p) { return p.thing === "laundry_basket"; });
    if (!basket) basket = fixture("laundry_basket", "basket_empty", 1430, 314);
    items.forEach(function (it) {
        var i = Number(it.id.split("#")[1]), p = placed[i];
        if (!p || p.thing !== it.thing || it.mode !== "hung" || Math.abs(it.top - p.top) > 0.1) return;
        if (p.slot === "chair" && chair) {
            it.owner = chair.id;
            it.attachment = [p.x - (960 - Math.floor(dims(chair)[0] / 2)), p.base - 285, p.top - 285];
        } else if (p.slot === "laundry") {
            it.owner = basket.id;
            it.attachment = at ? [p.x - at.x, p.base - at.base, p.top - at.base]
                               : [dims(basket)[0] / 2 - dims(it)[0] / 2, 1, 5 - dims(basket)[1] - dims(it)[1]];
        }
    });
    var charger = byThing("charger"), old = D.fixed_places.socket_left;
    if (charger && (isFresh || (Math.abs(charger.x + dims(charger)[0] / 2 - old.x) < 1
                                && Math.abs(charger.g - old.base_y) < 1)))
        dockPlug(charger, "wall_top");
    if (byThing("power_strip")) dockPlug(fixture("power_plug", "plug_round", 0, 0), "wall_bottom");
    syncAttached();
}

function syncAttached() {
    items.forEach(function (it) {
        if (!it.attachment) return;
        var parent = parentOf(it);
        if (!parent) return;
        it.x = parent.x + it.attachment[0];
        it.g = parent.g + it.attachment[1];
        var scale = 1;
        if (parent.thing === "chair") {
            var width = dims(parent)[0], center = width / 2 - dims(it)[0] / 2;
            var angle = itemYaw(parent), c = Math.cos(angle);
            scale = floorScale(parent);
            it.x = parent.x + center + ((it.attachment[0] - center) * c + width * 0.22 * Math.sin(angle)) * scale;
            it.g = parent.g + (c < 0 ? -0.35 : 0.35);
        }
        it.top = Math.round(parent.g - parent.h + it.attachment[2] * scale);
        it.h = it.g - it.top - dims(it)[1];
    });
}

// ── уборка и розетки ────────────────────────────────────────────────
var TRASH = ["can", "pizza", "chips", "chips_scatter", "paper_ball", "paper_sheet", "tissues"];
var LAUNDRY = ["hoodie", "jacket", "jeans", "shirt", "tee_white", "tee_dark", "sock"];
var LAUNDRY_VOLUME = {hoodie: 3, jacket: 3, jeans: 3, shirt: 2, tee_white: 2, tee_dark: 2, sock: 1};

function children(it) { return items.filter(function (other) { return other.owner === it.id; }); }

function dropTarget(cx, cy) {
    if (held < 0) return -1;
    var thing = items[held].thing;
    var name = TRASH.indexOf(thing) >= 0 ? "trashbag"
             : LAUNDRY.indexOf(thing) >= 0 ? "laundry_basket" : "";
    if (!name) return -1;
    var i = items.findIndex(function (it) { return it.thing === name && it.mode === "rest"; });
    if (i < 0) return -1;
    var it = items[i], wh = dims(it);
    return cx >= it.x - 3 && cx <= it.x + wh[0] + 3 && cy >= top(it) - 6 && cy <= it.g
           && !covered(Math.floor(cx), Math.floor(cy), z(it)) ? i : -1;
}

function resizeBag(it) {
    var count = children(it).length, cx = it.x + dims(it)[0] / 2;
    it.form = count === 0 ? "trashbag_folded" : count < 5 ? "trashbag_half" : "trashbag_full";
    it.x = clamp(cx - dims(it)[0] / 2, 1, D.canvas[0] - dims(it)[0] - 1);
    keepReachable(it);
}

function updateLaundry(basket) {
    if (!basket) return;
    var volume = 0;
    children(basket).forEach(function (it) {
        var amount = LAUNDRY_VOLUME[it.thing];
        if (!amount) return;
        volume += amount;
        it.mode = "stored";
        it.attachment = null;
    });
    basket.form = volume === 0 ? "basket_empty" : volume < 8 ? "basket_laundry_low" : "basket_laundry_full";
    keepReachable(basket);
}

function storeIn(it, container) {
    it.owner = container.id;
    it.mode = "stored";
    it.attachment = null;
    S.tidyOrder = (S.tidyOrder || 0) + 1;
    it.putAt = S.tidyOrder;
    if (container.thing === "trashbag") resizeBag(container);
    else updateLaundry(container);
}

function takeStored(container) {
    if (container.thing !== "trashbag" && container.thing !== "laundry_basket") return false;
    var contents = children(container);
    var it = contents.reduce(function (latest, child) {
        return !latest || (child.putAt || 0) >= (latest.putAt || 0) ? child : latest;
    }, null);
    if (!it) return false;
    it.x = clamp(container.x + dims(container)[0] + 6, 1, D.canvas[0] - dims(it)[0] - 1);
    it.g = Math.min(bedFront(), container.g + 12);
    it.owner = null; it.attachment = null; it.top = null;
    it.h = it.vx = it.vg = it.vh = 0; it.mode = "rest"; it.surface = null;
    if (container.thing === "trashbag") resizeBag(container);
    else updateLaundry(container);
    settle(it);
    if (it.thing === "keys" && !canClickItem(it)) {
        var [width] = dims(it), basketRight = container.x + dims(container)[0];
        for (var gap = 6; gap <= 66; gap += 20) {
            it.x = clamp(container.x - width - gap, 1, D.canvas[0] - width - 1);
            settle(it);
            if (canClickItem(it)) break;
            it.x = clamp(basketRight + gap, 1, D.canvas[0] - width - 1);
            settle(it);
            if (canClickItem(it)) break;
        }
    }
    return true;
}

function socketPoint(name) { return D.sockets[name]; }

function socketTarget(cx, cy) {
    if (held < 0 || D.things[items[held].thing].body !== "rope-end"
        || items[held].thing === "power_strip") return null;
    var best = null, nearest = 7;
    Object.keys(D.sockets).forEach(function (name) {
        var p = socketPoint(name), dist = Math.hypot(cx - p[0], cy - p[1]);
        if (!(dist < nearest) || items.some(function (it) { return it.dock === name; })) return;
        nearest = dist; best = name;
    });
    return best;
}

function dockPlug(it, name) {
    var p = socketPoint(name), wh = dims(it);
    it.x = p[0] - wh[0] / 2;
    it.top = Math.round(p[1] - wh[1] / 2);
    it.g = it.top + wh[1];
    it.h = it.vx = it.vg = it.vh = 0;
    it.dock = name; it.mode = "hung"; it.surface = null;
}

// у поверхности — полоса на экране (y) и место на полу под ней (foot): высота = foot − y
var FOOT = { desk: [252, 268], dresser: [270, 281], shelf_top: [262, 270], shelf_1: [262, 270],
             shelf_2: [262, 270], shelf_3: [262, 270], wardrobe_top: [282, 302], windowsill: [246, 253],
             radiator: [246, 253] };

function surfaceAt(cx, y) {
    for (var k in D.surfaces) {
        var s = D.surfaces[k];
        if (k === "radiator") continue;
        if (cx >= s.x[0] && cx <= s.x[1] && y >= s.y[0] - 1 && y <= s.y[1] + 1) return k;
    }
    return null;
}

// куда встанет вещь, если отпустить её с линией основания в (cx, py)
function support(cx, py) {
    var on = surfaceAt(cx, py);
    if (on) return { g: Math.max(D.surfaces[on].y[0], Math.min(D.surfaces[on].y[1], py)), surface: on };
    var best = null;
    for (var k in D.surfaces) {
        var s = D.surfaces[k];
        if (k === "radiator" || cx < s.x[0] || cx > s.x[1] || s.y[0] < py) continue;
        if (!best || s.y[0] < D.surfaces[best].y[0]) best = k;
    }
    var fb = floorBack(cx) + 2;
    if (best && D.surfaces[best].y[0] < fb) return { g: D.surfaces[best].y[0] + 1, surface: best };
    var g = Math.max(py, fb);
    return { g: Math.min(g, 372), surface: null };
}

function settle(it) {
    var w = dims(it)[0], cx = it.x + w / 2;
    if (it.surface) {
        var s = D.surfaces[it.surface];
        if (cx < s.x[0] || cx > s.x[1]) {               // съехала с края поверхности — падает
            var f = FOOT[it.surface] || [floorBack(cx) + 3, floorBack(cx) + 3];
            it.h += (f[0] + f[1]) / 2 - it.g;
            it.g = (f[0] + f[1]) / 2;
            it.surface = null;
            it.mode = "fly";
        }
        keepReachable(it);
        return;
    }
    var fb = floorMinimum(it, cx);
    if (it.g < fb) it.g = fb;
    if (it.g > 372) it.g = 372;
    var bl = blockedAt(it.x, it.x + w, it.g);
    if (bl) it.g = bl + 1;
    keepReachable(it);
}

// ── попадание ───────────────────────────────────────────────────────
function covered(cx, cy, g) {
    for (var i = 0; i < D.occluders.length; i++) {
        var o = D.occluders[i];
        if (o.base_y <= g) continue;
        var lx = cx - o.x, ly = cy - o.y;
        if (lx >= 0 && ly >= 0 && lx < o.w && ly < o.h && hitO[i][ly * o.w + lx]) return true;
    }
    return false;
}

function exposed(it) {
    var wh = dims(it), rect = spriteRect(it), x = Math.round(it.x) + rect[0], y = top(it) + rect[1];
    var mask = hitF[visualForm(it)], depth = z(it);
    for (var i = 0; i < mask.length; i++)
        if (mask[i] && !covered(x + Math.floor(i % wh[0] * rect[2] / wh[0]),
                               y + Math.floor(Math.floor(i / wh[0]) * rect[3] / wh[1]), depth)) return true;
    return false;
}

function bedFront() {
    return D.occluders.find(function (o) { return o.name === "bed"; }).y - 1;
}

function keepReachable(it) {
    // Эти вещи нужны для повторной уборки и подключения. Если кровать скрыла
    // вещь целиком, остановить её у ближайшего открытого места на полу.
    if (it.mode !== "rest" || (it.form !== "plate_shards"
        && ["trashbag", "laundry_basket", "charger", "power_plug", "power_strip"].indexOf(it.thing) < 0)
        || exposed(it)) return;
    it.surface = null;
    it.g = bedFront();
}

function spriteContains(it, cx, cy) {
    var rect = spriteRect(it), form = visualForm(it), original = size(form);
    var lx = cx + 0.5 - Math.round(it.x) - rect[0], ly = cy + 0.5 - top(it) - rect[1];
    var angle = spriteAngle(it) * Math.PI / 180;
    if (angle) {
        var dx = lx - rect[2] / 2, dy = ly - rect[3] / 2;
        var c = Math.cos(angle), s = Math.sin(angle);
        lx = rect[2] / 2 + dx * c + dy * s;
        ly = rect[3] / 2 - dx * s + dy * c;
    }
    if (lx < 0 || ly < 0 || lx >= rect[2] || ly >= rect[3]) return false;
    var pixel = Math.floor(ly * original[1] / rect[3]) * original[0] + Math.floor(lx * original[0] / rect[2]);
    return it.form === "plate_shards" || !!hitF[form][pixel];
}

function hitAt(cx, cy) {
    cx = Math.floor(cx); cy = Math.floor(cy);
    var best = -1, bz = -1;
    for (var i = 0; i < items.length; i++) {
        var it = items[i];
        if (!visible(it) || !spriteContains(it, cx, cy)) continue;
        var floorOrder = z(it);
        if (covered(cx, cy, floorOrder)) continue;
        if (floorOrder >= bz) { bz = floorOrder; best = i; }
    }
    return best;
}

function canClickItem(it) {
    var rect = spriteRect(it), x0 = Math.round(it.x) + rect[0], y0 = top(it) + rect[1];
    var index = items.indexOf(it);
    for (var y = y0; y < y0 + rect[3]; y++) {
        for (var x = x0; x < x0 + rect[2]; x++) {
            if (hitAt(x, y) === index) return true;
        }
    }
    return false;
}

function onMonitor(cx, cy) {
    var r = D.monitor.hitbox;
    return cx >= r[0] && cx <= r[2] && cy >= r[1] && cy <= r[3];
}

// ── рука ────────────────────────────────────────────────────────────
var held = -1, grabDX = 0, grabDY = 0, trail = [];
var pickedUp, heavyAim, dragGround, dragTop, nudged = {};
var LIFT_THRESHOLD = 28;

function rollGrip() { return Math.random(); }

function grab(i, cx, cy, t, viewX) {
    var it = items[i];
    held = i;
    pickedUp = Object.assign({}, it);
    heavyAim = null;
    nudged = {};
    grabDX = cx - it.x;
    grabDY = cy - top(it);
    dragGround = it.g;
    dragTop = top(it);
    if (it.mode === "hung") {                       // сняли с крючка — ткань в руке комом
        var heap = D.things[it.thing].forms.filter(function (f) { return /_heap$/.test(f); })[0];
        if (heap) { it.form = heap; grabDX = dims(it)[0] / 2; grabDY = dims(it)[1] / 2; }
    }
    it.mode = "held";
    it.top = null;
    it.surface = null;
    it.owner = null;
    it.attachment = null;
    it.dock = null;
    it.spin = it.tumble = 0;
    it.carryForm = pickedUp.form;
    trail = [[cx - (viewX || 0), cy, t]];
    if (it.thing === "can" && it.form === "can_lying") it.form = "can_standing";
}

function drag(cx, cy, t, viewX) {
    if (held < 0) return;
    var it = items[held], wh = dims(it);
    trail.push([cx - (viewX || 0), cy, t]);
    while (trail.length > 2 && t - trail[0][2] > 90) trail.shift();
    var tx = clamp(cx - grabDX, 1, D.canvas[0] - wh[0] - 1), base = cy - grabDY + wh[1];
    if (heavy(it)) {
        var pull = cy - (dragTop + grabDY);
        if (!heavyAim) heavyAim = {lifted: false, slip: 0};
        if (-pull >= LIFT_THRESHOLD && !heavyAim.lifted) {
            heavyAim.lifted = true;
            if (rollGrip() < 0.6) heavyAim.slip = 0.24;
        }
        heavyAim.x = tx;
        heavyAim.g = clamp(dragGround + Math.max(-LIFT_THRESHOLD, pull),
                           floorMinimum(it, tx + wh[0] / 2), 372);
        if (heavyAim.slip <= 0 || heavyAim.h === undefined)
            heavyAim.h = heavyAim.lifted ? clamp(-pull - LIFT_THRESHOLD + 8, 0, 52) : 0;
        return;
    }
    var sp = support(tx + wh[0] / 2, base);
    var gain = 0.6 / (1 + mass(it) * 0.34);
    it.x += (tx - it.x) * gain;
    var wantH = Math.max(LIFT, sp.g - base);
    it.g = sp.g;
    it.h += (wantH - it.h) * gain;
    it.surfaceHint = sp.surface;
    syncAttached();
}

function rotateHeld(dx, dy) {
    var it = items[held];
    if (!canRotate(it)) return false;
    it.yaw = (itemYaw(it) + dx * 0.022) % (2 * Math.PI);
    if (!heavy(it) || it.h >= 4)
        it.pitch = ((it.pitch || 0) + dy * 0.022) % (2 * Math.PI);
    syncAttached();
    return true;
}

function reanchor(cx, cy, t, viewX) {
    var it = items[held];
    if (!it) return;
    dragGround = it.g;
    dragTop = top(it);
    grabDX = cx - it.x;
    grabDY = cy - dragTop;
    trail = [[cx - viewX, cy, t]];
    if (heavyAim) {
        heavyAim.x = it.x;
        heavyAim.g = it.g;
        heavyAim.h = it.h;
    }
}

// отпустили: быстро и в одну сторону — бросок, иначе — положить
function release(t, cx, cy) {
    if (held < 0) return null;
    var it = items[held], i = held;
    var socket = socketTarget(cx, cy), target = dropTarget(cx, cy);
    held = -1;
    if (socket) { dockPlug(it, socket); return i; }
    if (target >= 0) { storeIn(it, items[target]); return i; }
    if (heavy(it)) {
        it.vx = it.vg = it.vh = 0;
        it.thrown = false;
        if (heavyAim && heavyAim.slip > 0) it.h = Math.max(it.h, 8);
        it.mode = it.h >= 1 ? "fly" : "rest";
        it.hardDrop = it.h >= 8;
        if (it.mode === "rest") { it.h = 0; settle(it); }
        syncAttached();
        return i;
    }
    var a = trail[0], b = trail[trail.length - 1], dt = Math.max(16, b[2] - a[2]) / 1000;
    var vx = (b[0] - a[0]) / dt, vy = (b[1] - a[1]) / dt, dist = Math.hypot(b[0] - a[0], b[1] - a[1]);
    var fast = t - b[2] <= 90 && Math.hypot(vx, vy) > 160 && dist > 6;
    it.surface = it.surfaceHint || null;
    it.mode = "fly";
    if (fast) {
        var force = 1 / Math.max(1, Math.sqrt(mass(it)));
        it.vx = clamp(vx, -1800, 1800) * 0.9 * force;
        it.vh = clamp(-vy * 0.75, 40, 850) * force;
        it.vg = clamp(vy, -1200, 1200) * 0.18 * force;
        it.thrown = true;
        if (canRotate(it)) {
            it.yaw = itemYaw(it);
            it.spin = clamp(vx / 75, -8, 8) * force;
            it.tumble = clamp(vy / 85 + 2, -7, 7) * force;
        }
    } else {
        it.vx = it.vg = 0;
        it.vh = 0;
        it.thrown = false;
    }
    return i;
}

function cancelHold() {
    if (held < 0) return;
    Object.assign(items[held], pickedUp, {owner: pickedUp.owner, attachment: pickedUp.attachment,
                                         yaw: pickedUp.yaw, pitch: pickedUp.pitch,
                                         carryForm: pickedUp.carryForm,
                                         dock: pickedUp.dock, surfaceHint: pickedUp.surface});
    items.forEach(function (it) { if (nudged[it.id]) Object.assign(it, nudged[it.id]); });
    held = -1;
    syncAttached();
}

function pushLightObjects(it, dx, dg) {
    var w = dims(it)[0], speed = Math.hypot(dx, dg);
    if (speed < 0.01) return;
    items.forEach(function (other) {
        if (other === it || other.mode !== "rest" || other.surface || mass(other) >= mass(it)) return;
        var ow = dims(other)[0], reach = (w + ow) * 0.47;
        var offset = other.x + ow / 2 - (it.x + w / 2), depth = other.g - it.g;
        if (Math.abs(depth) > 8 || Math.abs(offset) > reach || offset * dx + depth * dg <= 0) return;
        if (!nudged[other.id]) nudged[other.id] = {x: other.x, g: other.g};
        other.x = clamp(other.x + dx, 1, D.canvas[0] - ow - 1);
        other.g += dg;
        settle(other);
    });
}

function moveHeavy(dt, ev) {
    if (held < 0 || !heavyAim || !heavy(items[held])) return;
    var it = items[held], x0 = it.x, g0 = it.g;
    var rate = Math.min(dt * 7, 1);
    it.x += (heavyAim.x - it.x) * rate;
    it.g += (heavyAim.g - it.g) * rate;
    it.h += (heavyAim.h - it.h) * rate;
    settle(it);
    if (it.h < 4) pushLightObjects(it, it.x - x0, it.g - g0);
    if (heavyAim.slip > 0) {
        heavyAim.slip -= dt;
        if (heavyAim.slip <= 0) {
            it.hardDrop = true;
            it.mode = "fly";
            it.vx = it.vg = it.vh = 0;
            held = -1;
            ev.push({type: "slip"});
        }
    }
}

// ── шаг физики: возвращает события (удар, пролив, поломка) ──────────
var BOUNCE = { can: 0.35, paper_ball: 0.3, pencil: 0.25 };

function monitorImpact(it, wh, priorX, priorY) {
    var screen = D.monitor.screen, y = it.g - it.h - wh[1];
    var atDesk = it.surface === "desk" || (it.g >= 248 && it.g <= 272);
    if (!atDesk || it.x >= screen[2] || it.x + wh[0] <= screen[0] || y >= screen[3] || y + wh[1] <= screen[1])
        return null;
    var dx = (screen[0] + screen[2]) / 2 - priorX, dy = (screen[1] + screen[3]) / 2 - priorY;
    var distance = Math.hypot(dx, dy);
    var toward = distance > 0 ? Math.max(0, (it.vx * dx + ((it.surface ? 0 : it.vg) - it.vh) * dy) / distance) : 0;
    return {y: y, toward: toward};
}

function plateOnRug(it, cx) {
    var rug = byThing("rug");
    return !it.surface && rug && rug.form === "rug_flat" && rug.mode === "rest"
        && spriteContains(rug, Math.floor(cx), Math.floor(it.g) - 1);
}

function shatterPlate(it, i, cx, events, impactY) {
    it.form = "plate_shards";
    it.x = clamp(cx - dims(it)[0] / 2, 1, D.canvas[0] - dims(it)[0] - 1);
    it.mode = "rest";
    it.carryForm = null;
    it.h = it.vx = it.vg = it.vh = it.spin = it.tumble = it.pitch = 0;
    it.thrown = false;
    settle(it);
    events.push({type: "shatter", i: i, x: it.x + dims(it)[0] / 2, y: it.g,
                 impactY: impactY === undefined ? it.g : impactY});
}

function collectShards(it) {
    if (!it || it.form !== "plate_shards" || it.mode !== "rest") return false;
    it.mode = "stored";
    return true;
}

function step(dt) {
    var ev = [], active = false;
    moveHeavy(dt, ev);
    for (var i = 0; i < items.length; i++) {
        var it = items[i];
        if (it.mode !== "fly") continue;
        active = true;
        if (it.spin) it.yaw = (it.yaw + it.spin * dt) % (2 * Math.PI);
        if (it.tumble) it.pitch = ((it.pitch || 0) + it.tumble * dt) % (2 * Math.PI);
        var wh = dims(it);
        var priorX = it.x + wh[0] / 2, priorY = it.g - it.h - wh[1] / 2;
        it.vh -= G * dt;
        it.h += it.vh * dt;
        it.x += it.vx * dt;
        if (!it.surface) it.g += it.vg * dt;
        // стены панорамы
        if (it.x < 1) { it.x = 1; it.vx = -it.vx * 0.4; }
        if (it.x + wh[0] > 1935) { it.x = 1935 - wh[0]; it.vx = -it.vx * 0.4; }
        var cx = it.x + wh[0] / 2;
        // летит над полом сквозь «ногу» поверхности — может приземлиться на неё
        if (!it.surface && it.vh < 0 && !heavy(it)) {
            for (var k in FOOT) {
                var s = D.surfaces[k], f = FOOT[k];
                if (!s || k === "radiator" || cx < s.x[0] || cx > s.x[1] || it.g < f[0] || it.g > f[1]) continue;
                var height = it.g - s.y[1];
                if (it.h <= height && it.h - it.vh * dt > height) {
                    it.h -= height; it.g = s.y[1] - 1; it.surface = k; break;
                }
            }
        }
        // съехала с поверхности
        if (it.surface) {
            var su = D.surfaces[it.surface];
            if (cx < su.x[0] || cx > su.x[1]) {
                var ff = FOOT[it.surface] || [floorBack(cx) + 3, floorBack(cx) + 3];
                it.h += (ff[0] + ff[1]) / 2 - it.g; it.g = (ff[0] + ff[1]) / 2; it.surface = null;
            }
        }
        // в компьютер
        var sp = Math.hypot(it.vx, it.vh, it.vg);
        if (it.thrown && sp > 170) {
            var hit = monitorImpact(it, wh, priorX, priorY);
            if (hit) {
                var weight = mass(it), hard = weight >= 1 && D.things[it.thing].body === "rigid";
                if (!S.broken && hard && hit.toward >= sp * 0.72 && weight * hit.toward * hit.toward >= 450 * 450) {
                    S.broken = true;
                    S.repairAt = Date.now() + MONITOR_REPAIR_DELAY;
                    ev.push({ type: "break", x: cx, y: hit.y });
                } else ev.push({ type: "hit", x: cx, y: hit.y, thing: it.thing, speed: sp });
                if (it.thing === "plates" && hit.toward > 200) {
                    shatterPlate(it, i, cx, ev, hit.y + wh[1] / 2);
                    continue;
                }
                it.vx = -it.vx * 0.35; it.vh *= 0.3; it.thrown = false;
            }
        }
        // не уйти в стену и не встать внутрь мебели
        if (!it.surface) {
            var fb = floorMinimum(it, cx);
            if (it.g < fb) { it.g = fb; it.vg = Math.abs(it.vg) * 0.3; }
            if (it.g > 372) { it.g = 372; it.vg = -Math.abs(it.vg) * 0.3; }
        }
        if (it.h <= 0) {
            var impact = -it.vh;
            if (it.thing === "plates" && it.form !== "plate_shards" && impact > 170 && !plateOnRug(it, cx)) {
                shatterPlate(it, i, cx, ev);
                continue;
            }
            it.h = 0;
            it.carryForm = null;
            it.spin = (it.spin || 0) * 0.48;
            it.tumble = (it.tumble || 0) * 0.48;
            if (it.hardDrop) {
                it.hardDrop = false;
                ev.push({type: "thud", x: cx, y: it.g});
            }
            if (impact > 150 || (it.thrown && sp > 220)) ev.push({ type: "land", x: cx, y: it.g, thing: it.thing, speed: impact });
            if (it.thing === "can" && it.full && (impact > 210 || it.thrown && sp > 260)) {
                it.full = false;
                it.form = "can_lying";
                S.spills.push([Math.round(cx), Math.round(it.g), it.surface || ""]);
                ev.push({ type: "spill", x: cx, y: it.g });
            } else if (it.thing === "can" && it.thrown) it.form = "can_lying";
            if (D.things[it.thing] && D.things[it.thing].body === "cloth") {
                var heap = D.things[it.thing].forms.filter(function (f) { return /_heap$/.test(f); })[0];
                if (heap) it.form = heap;
            }
            var b = BOUNCE[it.thing] || 0.12;
            if (impact > 60 && !heavy(it)) { it.vh = impact * b; }
            else {
                it.vh = 0;
                var roll = it.form === "can_lying" || it.thing === "paper_ball" || it.thing === "pencil";
                var fr = roll ? 0.92 : 0.6;
                it.vx *= fr; it.vg *= fr;
                if (Math.abs(it.vx) < 6 && Math.abs(it.vg) < 6) {
                    it.vx = it.vg = 0; it.mode = "rest"; it.thrown = false;
                    it.spin = it.tumble = it.pitch = 0;
                    settle(it);
                    ev.push({ type: "rest", i: i });
                }
            }
        }
    }
    if (active || held >= 0) syncAttached();
    return { events: ev, active: active };
}
