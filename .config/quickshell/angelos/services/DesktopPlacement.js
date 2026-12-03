.pragma library

function intersects(a, b, gap) {
    return a.x < b.x + b.width + gap && a.x + a.width + gap > b.x
        && a.y < b.y + b.height + gap && a.y + a.height + gap > b.y;
}

function groupOffset(members, obstacles, dx, dy, width, height, step, gap) {
    const minX = Math.ceil(-Math.min(...members.map(r => r.x)) / step);
    const minY = Math.ceil(-Math.min(...members.map(r => r.y)) / step);
    const maxX = Math.floor((width - Math.max(...members.map(r => r.x + r.width))) / step);
    const maxY = Math.floor((height - Math.max(...members.map(r => r.y + r.height))) / step);
    if (maxX < minX || maxY < minY)
        return null;

    const x = step * Math.max(minX, Math.min(maxX, Math.round(dx / step)));
    const y = step * Math.max(minY, Math.min(maxY, Math.round(dy / step)));
    const blocked = members.some(r => {
        const moved = {x: r.x + x, y: r.y + y, width: r.width, height: r.height};
        return obstacles.some(o => intersects(moved, o, gap));
    });
    return blocked ? null : {x, y};
}
