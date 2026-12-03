import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';

const placement = vm.createContext({});
vm.runInContext(fs.readFileSync(new URL('../../services/DesktopPlacement.js', import.meta.url), 'utf8')
    .replace(/^\.pragma library\n/, ''), placement);
const members = [
    {x: 16, y: 16, width: 28, height: 28},
    {x: 80, y: 32, width: 28, height: 28},
];
const plain = value => JSON.parse(JSON.stringify(value));
const move = (x, y, obstacles = [], step = 16) => plain(placement.groupOffset(members, obstacles, x, y, 150, 100, step, 4));

assert.deepEqual(move(19, 13), {x: 16, y: 16});
assert.deepEqual(move(90, 90), {x: 32, y: 32});
assert.deepEqual(move(-90, -90), {x: -16, y: -16});
assert.deepEqual(move(17.5, 11.25, [], 1), {x: 18, y: 11});
assert.equal(move(16, 16, [{x: 120, y: 48, width: 15, height: 20}]), null);
assert.deepEqual(move(16, 16, [{x: 64, y: 48, width: 28, height: 20}]), {x: 16, y: 16});
assert.ok(placement.intersects({x: 10, y: 10, width: 14, height: 14}, members[0], 0));
assert.ok(!placement.intersects({x: 4, y: 16, width: 12, height: 20}, members[0], 0));
console.log('Desktop widget placement: 8 passed');
