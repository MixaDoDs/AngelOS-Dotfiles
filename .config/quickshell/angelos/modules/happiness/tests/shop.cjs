const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const test = require("node:test");

const Shop = vm.createContext({});
const source = fs.readFileSync(path.join(__dirname, "../shop.js"), "utf8");
vm.runInContext(source.replace(/^\.pragma library\n/, ""), Shop);

test("a legacy save can open the shop from its desktop caption and cancel a purchase", () => {
    const state = {screenWin: -1};
    assert.equal(Shop.balance(state), 100);
    assert.equal(Shop.click(state, 24, 35), true);
    assert.equal(state.screenWin, 0);
    assert.equal(Shop.click(state, 181, 106), true);
    assert.equal(Shop.hasCactus(state), false);
    assert.equal(Shop.balance(state), 100);
    assert.equal(Shop.click(state, 111, 106), true);
    assert.equal(Shop.click(state, 181, 106), true);
    assert.equal(Shop.hasCactus(state), false);
});

test("confirming the cactus order charges once across closing and reloading", () => {
    let state = {screenWin: -1};
    assert.equal(Shop.click(state, 20, 21), true);
    assert.equal(Shop.click(state, 181, 106), true);
    assert.equal(Shop.click(state, 181, 106), true);
    assert.equal(Shop.hasCactus(state), true);
    assert.equal(Shop.balance(state), 50);
    assert.equal(Shop.click(state, 218, 29), true);
    state = JSON.parse(JSON.stringify(state));
    assert.equal(Shop.click(state, 20, 21), true);
    assert.equal(Shop.click(state, 181, 106), false);
    assert.equal(Shop.hasCactus(state), true);
    assert.equal(Shop.balance(state), 50);
});

test("switching to another desktop window abandons an unconfirmed order", () => {
    const state = {screenWin: 0};
    assert.equal(Shop.click(state, 181, 106), true);
    assert.equal(Shop.click(state, 20, 50), true);
    assert.equal(state.screenWin, 1);
    assert.equal(Shop.click(state, 181, 106), false);
    assert.equal(Shop.click(state, 20, 21), true);
    assert.equal(Shop.click(state, 181, 106), true);
    assert.equal(Shop.hasCactus(state), false);
});

test("a broken screen cannot confirm an order", () => {
    const state = {screenWin: 0, shopConfirm: true, broken: true};
    assert.equal(Shop.click(state, 181, 106), false);
    assert.equal(Shop.hasCactus(state), false);
    assert.equal(Shop.balance(state), 100);
});
