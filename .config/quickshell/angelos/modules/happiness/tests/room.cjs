const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const test = require("node:test");

function start(seed = 1) {
    const dir = path.join(__dirname, "..");
    const source = fs.readFileSync(path.join(dir, "engine.js"), "utf8");
    const E = vm.createContext({});
    vm.runInContext(source.replace(/^\.pragma library\n/, ""), E);
    E.init(JSON.parse(fs.readFileSync(path.join(dir, "data/data.json"))));
    E.fresh(seed);
    return E;
}

function byThing(E, name) { return E.items.find(it => it.thing === name); }

test("restart resumes the saved desktop and an explicit exit stays on the wallpaper", () => {
    const E = start();
    const old = JSON.parse(E.snapshot());
    assert.equal(E.desktopSession(JSON.stringify(old)).active, false);
    old.state.desktopIntroduced = true;
    assert.equal(E.desktopSession(JSON.stringify(old)).active, true);
    E.setDesktop(true, "HDMI-A-1");
    const session = E.desktopSession(E.snapshot());
    assert.equal(session.active, true);
    assert.equal(session.output, "HDMI-A-1");
    E.setDesktop(false);
    assert.equal(E.desktopSession(E.snapshot()).active, false);
    assert.equal(E.desktopSession("{").active, false);
});

function grab(E, it) {
    E.grab(E.items.indexOf(it), it.x + E.dims(it)[0] / 2, E.top(it) + E.dims(it)[1] / 2, 0);
}

function simulate(E, count = 240) {
    const events = [];
    for (let n = 0; n < count; n++) events.push(...E.step(1 / 120).events);
    return events;
}

test("mouse reaches the whole display from a single pad stroke, including up", () => {
    const E = start();
    assert.ok(E.D.closeup.pad[3] - E.D.closeup.pad[1] - E.D.closeup.mouse.h >= 20);
    const startY = E.S.cursor[1];
    E.moveMouse(0, -10);
    assert.ok(startY - E.S.cursor[1] > 0.35 && startY - E.S.cursor[1] < 0.50);
    E.moveMouse(100, 100);
    assert.equal(E.S.cursor[0], 1);
    assert.equal(E.S.cursor[1], 1);
    E.moveMouse(-300, -200);
    assert.equal(E.S.cursor[0], 0);
    assert.equal(E.S.cursor[1], 0);
    E.moveMouse(0, 1);
    assert.ok(E.S.cursor[1] > 0 && E.S.cursor[1] < 0.05);
});

test("the figurine has a reachable silhouette on the bookshelf", () => {
    const E = start();
    const {x, y, w, h} = E.D.figure;
    assert.equal(E.onFigure(x - 1, y), false);
    assert.equal(E.onFigure(x, y), false);
    assert.equal(E.onFigure(x + Math.floor(w / 2), y + Math.floor(h / 2)), true);
});

test("bag and basket accept fitting items and store the result across a restart", () => {
    const E = start();
    const bag = byThing(E, "trashbag"), basket = byThing(E, "laundry_basket");
    const can = byThing(E, "can"), sock = byThing(E, "sock");
    assert.ok(bag);
    function drop(it, target, accepted) {
        grab(E, it);
        const x = target.x + E.dims(target)[0] / 2, y = E.top(target) + E.dims(target)[1] / 3;
        assert.equal(E.dropTarget(x, y), accepted ? E.items.indexOf(target) : -1);
        if (accepted) E.release(200, x, y);
        else E.cancelHold();
    }
    drop(sock, bag, false);
    drop(can, bag, true);
    drop(sock, basket, true);
    assert.equal(bag.form, "trashbag_half");
    assert.equal(can.mode, "stored");
    assert.equal(sock.owner, basket.id);
    assert.equal(basket.form, "basket_laundry_low");
    const saved = E.snapshot();
    assert.equal(E.restore(saved), true);
    assert.equal(byThing(E, "can").mode, "stored");
    assert.equal(E.takeStored(byThing(E, "trashbag")), true);
    assert.equal(byThing(E, "can").mode, "rest");
    assert.equal(E.visible(byThing(E, "sock")), false);
    assert.equal(E.takeStored(byThing(E, "laundry_basket")), true);
    assert.ok(E.visible(byThing(E, "sock")));
});

test("monitor survives a light or glancing hit and remembers a direct strong impact", () => {
    const E = start();
    const can = byThing(E, "can"), [w, h] = E.dims(can);
    const screen = E.D.monitor.screen, g = E.D.surfaces.desk.y[0] + 1;
    const left = screen[0] - w / 2 - 1, centerY = (screen[1] + screen[3]) / 2;
    function hit(x, y, vx) {
        Object.assign(byThing(E, "can"), { x, g, h: g - y - h / 2, mode: "fly", surface: "desk",
                                          vx, vg: 0, vh: 0, thrown: true });
        return E.step(1 / 120).events;
    }
    assert.ok(hit(left, centerY, 230).some(ev => ev.type === "hit"));
    assert.equal(E.S.broken, false);
    assert.ok(hit((screen[0] + screen[2] - w) / 2, screen[1] + 1, 730).some(ev => ev.type === "hit"));
    assert.equal(E.S.broken, false);
    const before = Date.now();
    assert.ok(hit(left, centerY, 620).some(ev => ev.type === "break"));
    assert.ok(E.S.repairAt >= before + 30000 && E.S.repairAt <= Date.now() + 30000);
    assert.equal(E.restore(E.snapshot()), true);
    assert.equal(E.S.broken, true);
    assert.ok(hit(left, centerY, 620).some(ev => ev.type === "hit"));
    assert.ok(!hit(left, centerY, 620).some(ev => ev.type === "break"));
});

test("monitor repairs at the saved deadline and restores its screen state", () => {
    const E = start();
    Object.assign(E.S, {broken: true, screenWin: 0, shopCactus: true});
    const old = E.snapshot();
    assert.ok(E.restore(old, 1000));
    assert.equal(E.S.repairAt, 31000);
    assert.equal(E.repairMonitor(30999), false);
    const interrupted = E.snapshot();
    assert.ok(E.restore(interrupted, 12000));
    assert.equal(E.S.repairAt, 31000);
    assert.equal(E.repairMonitor(31000), true);
    assert.equal(E.S.broken, false);
    assert.equal(E.S.repairAt, undefined);
    assert.equal(E.S.screenWin, 0);
    assert.equal(E.S.shopCactus, true);
    assert.equal(E.repairMonitor(32000), false);
    assert.ok(E.restore(interrupted, 45000));
    assert.equal(E.S.broken, false);
});

test("a fast ball of paper can hit the screen without breaking it", () => {
    const E = start(), paper = byThing(E, "paper_ball");
    const [w, h] = E.dims(paper), screen = E.D.monitor.screen, g = E.D.surfaces.desk.y[0] + 1;
    Object.assign(paper, {x: screen[0] - w / 2 - 1, g, h: g - (screen[1] + screen[3] + h) / 2,
                         mode: "fly", surface: "desk", vx: 1300, vg: 0, vh: 0, thrown: true});
    assert.ok(E.step(1 / 120).events.some(ev => ev.type === "hit"));
    assert.equal(E.S.broken, false);
});

test("a hard floor impact shatters a plate and one collection persists", () => {
    const E = start(), plate = byThing(E, "plates");
    const id = plate.id, intact = plate.form;
    Object.assign(plate, { x: 105, g: 315, h: 1, mode: "fly", surface: null,
                           vh: -40, vx: 0, vg: 0, thrown: false });
    E.step(1 / 30);
    assert.equal(plate.form, intact);
    Object.assign(plate, { h: 1, mode: "fly", vh: -240 });
    assert.ok(E.step(1 / 120).events.some(ev => ev.type === "shatter"));
    assert.equal(plate.form, "plate_shards");
    assert.ok(E.restore(E.snapshot()));
    const shards = E.items.find(it => it.id === id);
    assert.ok(E.visible(shards));
    assert.equal(E.collectShards(shards), true);
    assert.equal(E.collectShards(shards), false);
    assert.ok(E.restore(E.snapshot()));
    assert.equal(E.visible(E.items.find(it => it.id === id)), false);
});

test("the rug cushions a plate only where the carpet is drawn", () => {
    const E = start(), plate = byThing(E, "plates"), rug = byThing(E, "rug");
    const [w] = E.dims(plate), intact = plate.form;
    function drop(cx, g) {
        Object.assign(plate, {x: cx - w / 2, g, h: 1, mode: "fly", surface: null,
                             vh: -240, vx: 0, vg: 0, thrown: false});
        return E.step(1 / 120).events;
    }
    assert.ok(!drop(rug.x + E.dims(rug)[0] / 2, rug.g - 12).some(ev => ev.type === "shatter"));
    assert.equal(plate.form, intact);
    assert.ok(drop(797, 275).some(ev => ev.type === "shatter"));
});

const chairSeed = 1;

test("turning a grabbed chair keeps the same floor position and persists the new yaw", () => {
    const E = start(), chair = byThing(E, "chair");
    const clothing = E.items.find(it => it.owner === chair.id);
    const x = chair.x, ground = chair.g, drawX = E.dims(chair)[0] / 2;
    const y = E.top(chair) + 16;
    grab(E, chair);
    assert.ok(E.canRotate(chair));
    assert.equal(E.rotateHeld(180, 18), true);
    assert.ok(Math.abs(chair.yaw) > 1);
    assert.equal(chair.pitch || 0, 0);
    assert.equal(chair.x, x);
    assert.equal(chair.g, ground);
    assert.equal(clothing.owner, chair.id);
    E.reanchor(x + drawX, y, 80, 0);
    E.release(81, x + drawX, y);
    const yaw = chair.yaw;
    assert.equal(E.restore(E.snapshot()), true);
    assert.equal(byThing(E, "chair").yaw, yaw);
    assert.match(E.visualForm(byThing(E, "chair")), /^chair_turn_\d$/);
});

test("rotation gesture does not throw the prop when the mouse button is released", () => {
    const E = start(), can = byThing(E, "can");
    grab(E, can);
    E.drag(can.x + 45, E.top(can) - 5, 24);
    E.rotateHeld(30, 24);
    E.reanchor(can.x + 10, E.top(can) + 8, 29, 0);
    E.release(30, can.x + 10, E.top(can) + 8);
    assert.equal(can.thrown, false);
    assert.equal(can.vx, 0);
    assert.ok(can.pitch !== 0);
});

test("pickup retains the pictured size of a garment while its collision pose changes", () => {
    const E = start(), chair = byThing(E, "chair");
    const coat = E.items.find(it => it.owner === chair.id);
    const form = coat.form, size = Array.from(E.dims(coat));
    grab(E, coat);
    assert.notEqual(coat.form, form);
    assert.equal(E.displayForm(coat), form);
    assert.deepEqual(Array.from(E.displayDims(coat)), size);
    E.rotateHeld(55, 25);
    assert.deepEqual(Array.from(E.displayDims(coat)), size);
    E.cancelHold();
    assert.equal(E.displayForm(coat), form);
});

test("all eight chair angles reuse the same sprite bounds and wheel anchor", () => {
    const E = start(), chair = byThing(E, "chair"), frame = Array.from(E.spriteRect(chair));
    for (let i = 0; i < 8; i++) {
        chair.yaw = i * Math.PI / 4;
        assert.equal(E.visualForm(chair), "chair_turn_" + i);
        assert.deepEqual(Array.from(E.spriteRect(chair)), frame);
    }
});

test("floor depth controls size before and after pickup and keeps a caster footprint above the wall", () => {
    const E = start(), chair = byThing(E, "chair");
    const rest = E.floorScale(chair);
    assert.equal(rest, 1);
    grab(E, chair);
    assert.equal(E.floorScale(chair), rest);
    chair.h = 16;
    assert.equal(E.floorScale(chair), rest);
    chair.g += 40;
    assert.ok(E.floorScale(chair) > rest + 0.12);
    E.cancelHold();
    chair.g = E.floorBack(chair.x);
    assert.ok(E.restore(E.snapshot()));
    assert.ok(byThing(E, "chair").g >= E.floorBack(chair.x) + 12);
});

test("clothing turns with the chair and stays selectable on the rear side", () => {
    const E = start(), chair = byThing(E, "chair");
    const garment = E.items.find(it => it.owner === chair.id);
    const startX = garment.x;
    grab(E, chair);
    assert.ok(E.rotateHeld(33, 0));
    assert.notEqual(garment.x, startX);
    assert.equal(garment.owner, chair.id);
    const [w, h] = E.dims(garment), x = Math.round(garment.x), y = E.top(garment);
    assert.ok(Array.from({length: w * h}, (_, ix) => E.hitAt(x + ix % w, y + Math.floor(ix / w)))
                   .includes(E.items.indexOf(garment)));
    E.rotateHeld(109, 0);
    assert.ok(E.z(garment) < E.z(chair));
});

test("a flat rug is below the chair even when its front edge is closer to the camera", () => {
    const E = start(), rug = byThing(E, "rug"), chair = byThing(E, "chair");
    rug.g = E.D.fixed_places.rug_place.base_y;
    assert.ok(rug.g > chair.g);
    assert.equal(E.floorScale(rug), 1);
    assert.ok(E.z(rug) < E.z(chair));
    grab(E, rug);
    assert.ok(E.z(rug) > E.z(chair));
});
test("a light sprite spins in flight and settles after the throw", () => {
    const E = start(), can = byThing(E, "can");
    grab(E, can);
    const x = can.x + 10, y = E.top(can) + 10;
    E.drag(x + 50, y - 25, 30);
    E.release(33, x + 50, y - 25);
    const yaw = can.yaw;
    assert.equal(can.thrown, true);
    E.step(1 / 120);
    assert.notEqual(can.yaw, yaw);
    simulate(E, 700);
    assert.equal(can.mode, "rest");
    assert.equal(can.h, 0);
    assert.equal(can.spin, 0);
});
test("a seed with keys in the laundry generates a complete room", () => {
    const E = start(7);
    const keys = byThing(E, "keys"), basket = byThing(E, "laundry_basket");
    assert.equal(keys.owner, basket.id);
    assert.equal(keys.form, "keys_top");
});

test("taking keys out of the laundry leaves them clickable beside the basket", () => {
    for (const seed of [789, 893]) {
        const E = start(seed), keys = byThing(E, "keys"), basket = byThing(E, "laundry_basket");
        assert.equal(keys.owner, basket.id);
        while (keys.owner) assert.ok(E.takeStored(basket));
        const [dx, dy, w, h] = E.spriteRect(keys), x = Math.round(keys.x) + dx, y = E.top(keys) + dy;
        assert.ok(Array.from({length: w * h}, (_, i) => E.hitAt(x + i % w, y + Math.floor(i / w)))
                       .includes(E.items.indexOf(keys)), String(seed));
    }
});

test("chair slides before lifting, carries clothes, and pushes nearby light objects", () => {
    const E = start(chairSeed);
    const chair = byThing(E, "chair"), shirt = E.items.find(it => it.owner === chair.id);
    assert.ok(shirt);
    const can = byThing(E, "can");
    Object.assign(can, {x: chair.x + E.dims(chair)[0] - 3, g: chair.g, h: 0, surface: null, mode: "rest"});
    const startX = chair.x, shirtOffset = shirt.x - startX, canX = can.x;
    const x = startX + 30, y = E.top(chair) + E.dims(chair)[1] / 2;
    grab(E, chair);
    E.drag(x + 24, y, 60);
    simulate(E, 12);
    assert.ok(chair.x > startX);
    assert.equal(chair.h, 0);
    assert.ok(Math.abs(shirt.x - chair.x - shirtOffset) < 0.01);
    assert.ok(can.x > canX);
    E.cancelHold();
    assert.equal(chair.x, startX);
    assert.equal(shirt.x, chair.x + shirtOffset);
    assert.equal(can.x, canX);
});

test("chair perspective follows the fixed eye without changing its saved form or clothing attachment", () => {
    const E = start(chairSeed), chair = byThing(E, "chair"), index = E.items.indexOf(chair);
    const garment = E.items.find(it => it.owner === chair.id);
    const startX = chair.x, attachment = Array.from(garment.attachment);
    const [w, h] = E.dims(chair);
    assert.equal(E.visualForm(chair), "chair_turn_0");
    grab(E, chair);
    const x = startX + w / 2, y = E.top(chair) + h / 2;
    E.drag(x + 155, y, 100);
    simulate(E, 80);
    assert.equal(E.visualForm(chair), "chair_turn_1");
    assert.equal(JSON.parse(E.snapshot()).items[index].form, "chair_back");
    assert.deepEqual(Array.from(garment.attachment), attachment);
    E.cancelHold();
    assert.equal(E.visualForm(chair), "chair_turn_0");

    chair.x -= 150;
    assert.equal(E.visualForm(chair), "chair_turn_7");
    const mask = E.hitF.chair_turn_7, front = E.hitF.chair_turn_0;
    const pixel = Array.from(mask).findIndex((inSide, n) => inSide && !front[n]
        && !E.covered(Math.round(chair.x) + n % w, E.top(chair) + Math.floor(n / w), E.z(chair)));
    assert.ok(pixel >= 0);
    assert.equal(E.hitAt(Math.round(chair.x) + pixel % w, E.top(chair) + Math.floor(pixel / w)), index);
});

test("60% chance is sampled once per heavy lift and loss of grip produces one impact", () => {
    for (const [roll, drops] of [[0.59, true], [0.60, false]]) {
        const E = start(chairSeed), chair = byThing(E, "chair");
        let calls = 0;
        E.rollGrip = () => { calls++; return roll; };
        const x = chair.x + E.dims(chair)[0] / 2, y = E.top(chair) + E.dims(chair)[1] / 2;
        grab(E, chair);
        E.drag(x, y - 12, 40);
        assert.equal(calls, 0);
        E.drag(x, y - 90, 100);
        E.drag(x, y - 100, 120);
        assert.equal(calls, 1);
        const events = simulate(E);
        assert.equal(E.held < 0, drops);
        assert.equal(events.filter(event => event.type === "thud").length, drops ? 1 : 0);
        if (drops) assert.equal(chair.mode, "rest");
    }
});

test("wall plugs unplug, reject occupied sockets, redock, and survive a restart", () => {
    const E = start();
    const charger = byThing(E, "charger"), cord = byThing(E, "power_plug");
    assert.ok(charger.dock && cord.dock);
    const dock = charger.dock;
    const [x, y] = E.socketPoint(dock);
    const [occupiedX, occupiedY] = E.socketPoint(cord.dock);
    grab(E, charger);
    E.drag(x + 30, y, 100);
    assert.equal(charger.dock, null);
    assert.equal(E.socketTarget(occupiedX, occupiedY), null);
    E.release(120, x + 30, y);
    simulate(E);
    grab(E, charger);
    E.drag(x, y, 100);
    E.release(120, x, y);
    assert.equal(charger.dock, dock);
    assert.equal(E.restore(E.snapshot()), true);
    assert.equal(byThing(E, "charger").dock, dock);
});

test("a loose plug remains reachable after dropping it behind the foreground bed", () => {
    const E = start(), plug = byThing(E, "power_plug");
    grab(E, plug);
    for (let t = 0; t <= 180; t += 20) E.drag(50, 364, t);
    E.release(300, 50, 364);
    simulate(E);
    assert.equal(plug.dock, null);
    const [w, h] = E.dims(plug), x = Math.round(plug.x), y = E.top(plug);
    assert.ok(Array.from({length: w * h}, (_, p) => E.hitAt(x + p % w, y + Math.floor(p / w)))
                   .includes(E.items.indexOf(plug)));
});

test("emptying a bag that was only partly visible keeps the folded bag reachable", () => {
    const E = start(), bag = byThing(E, "trashbag"), paper = byThing(E, "paper_ball");
    grab(E, paper);
    E.release(200, bag.x + 15, E.top(bag) + 5);
    assert.equal(bag.form, "trashbag_half");
    grab(E, bag);
    for (let t = 0; t <= 180; t += 20) E.drag(bag.x + 18, 348, t);
    E.release(300, bag.x + 18, 348);
    simulate(E);
    assert.equal(E.takeStored(bag), true);
    assert.equal(bag.form, "trashbag_folded");
    assert.ok(E.exposed(bag));
    assert.ok(E.exposed(paper));
});

test("loading a previous-format room preserves the scene and migrates its attachments", () => {
    const E = start(), old = JSON.parse(E.snapshot());
    Object.assign(old.state, {v: 1, broken: true, cam: 0, spills: [[660, 310, ""]], cursor: [0.72, 0.23]});
    old.items = old.items.filter(it => !it.id.endsWith("#fixture"));
    for (const it of old.items) {
        delete it.owner;
        delete it.attachment;
        delete it.dock;
        if (it.thing === "charger") Object.assign(it, {x: 46, g: 266, h: 0, mode: "rest", top: null});
    }
    assert.equal(E.restore(JSON.stringify(old)), true);
    assert.equal(E.S.seed, old.state.seed);
    assert.equal(E.S.cam, 0);
    assert.equal(E.S.broken, false);
    assert.equal(JSON.stringify(E.S.spills), JSON.stringify(old.state.spills));
    assert.equal(byThing(E, "charger").dock, "wall_top");
    assert.ok(E.items.some(it => it.owner === byThing(E, "chair").id));
});
