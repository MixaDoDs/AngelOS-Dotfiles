.pragma library

function select(ax, ay, bx, by, width, height) {
    const clamp = (p, limit) => Math.max(0, Math.min(p, limit));
    const x = clamp(Math.min(ax, bx), width);
    const y = clamp(Math.min(ay, by), height);
    const w = clamp(Math.max(ax, bx), width) - x;
    const h = clamp(Math.max(ay, by), height) - y;
    return w >= 4 && h >= 4 ? {x: x / width, y: y / height, w: w / width, h: h / height} : null;
}

function fit(width, height, aspect) {
    const w = Math.min(width, Math.max(1, Math.round(height * aspect)));
    const h = Math.min(height, Math.max(1, Math.round(width / aspect)));
    return {x: Math.floor((width - w) / 2), y: Math.floor((height - h) / 2), w, h};
}

function resizeSelection(crop, dx, dy, width, height) {
    const span = (start, size, delta, limit) =>
        Math.min(1 - start, Math.max(Math.min(size, 4 / limit), size + delta / limit));
    return {x: crop.x, y: crop.y, w: span(crop.x, crop.w, dx, width), h: span(crop.y, crop.h, dy, height)};
}
