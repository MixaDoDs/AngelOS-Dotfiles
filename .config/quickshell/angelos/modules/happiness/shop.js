.pragma library

var windowRect = Object.freeze([60, 24, 164, 96]);
var closeRect = Object.freeze([210, 25, 13, 12]);
var iconRects = Object.freeze([
    Object.freeze([12, 12, 20, 18]),
    Object.freeze([12, 42, 20, 18]),
    Object.freeze([12, 72, 20, 18])
]);
var shopLauncher = Object.freeze([1, 12, 49, 30]);
var orderRect = Object.freeze([136, 97, 78, 18]);
var cancelRect = Object.freeze([69, 97, 62, 18]);
var cactusPrice = 50;

function hasCactus(state) {
    return !!state && state.shopCactus === true;
}

function balance(state) {
    return 100 - (hasCactus(state) ? cactusPrice : 0);
}

function contains(rect, x, y) {
    return x >= rect[0] && x < rect[0] + rect[2] && y >= rect[1] && y < rect[1] + rect[3];
}

function click(state, x, y) {
    if (!state || state.broken) return false;
    if (state.screenWin >= 0 && contains(closeRect, x, y)) {
        state.screenWin = -1;
        state.shopConfirm = false;
        return true;
    }
    if (state.screenWin === 0 && !hasCactus(state)) {
        var confirming = state.shopConfirm === true;
        if (contains(orderRect, x, y)) {
            if (confirming) state.shopCactus = true;
            state.shopConfirm = !confirming;
            return true;
        }
        if (confirming && contains(cancelRect, x, y)) {
            state.shopConfirm = false;
            return true;
        }
    }
    for (var i = 0; i < iconRects.length; ++i) {
        if (i === state.screenWin || !contains(i === 0 ? shopLauncher : iconRects[i], x, y)) continue;
        state.screenWin = i;
        state.shopConfirm = false;
        return true;
    }
    return false;
}
