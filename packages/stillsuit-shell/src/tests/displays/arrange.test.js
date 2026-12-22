const assert = require("node:assert/strict")
const Arrange = require("../../plugins/builtin/displays/Arrange.js")

const rect = (name, x, y, width, height) => ({ name, x, y, width, height })
const laptop = (x, y) => rect("eDP-1", x, y, 2256, 1504)
const dell = (name, x, y) => rect(name, x, y, 1920, 1080)
const at = (rects, name) => {
    const r = rects.find(o => o.name === name)
    return [r.x, r.y]
}
const relative = (rects, anchor) => {
    const [ax, ay] = at(rects, anchor)
    return Object.fromEntries(rects.map(r => [r.name, [r.x - ax, r.y - ay]]))
}
const tidy = rects => assert(Arrange.valid(rects), `no gaps or overlaps: ${JSON.stringify(rects)}`)

const start = [laptop(0, 0), dell("DP-11", 168, -1080), dell("DP-13", 2256, 212)]
tidy(start)

assert(Arrange.touches(laptop(0, 0), dell("DP-11", 168, -1080)), "edge contact touches")
assert(!Arrange.touches(laptop(0, 0), dell("DP-11", 2256, -1080)), "corner contact does not")
assert(!Arrange.overlaps(laptop(0, 0), dell("DP-13", 2256, 0)), "adjacent is not overlap")
assert(Arrange.overlaps(laptop(0, 0), dell("DP-13", 2255, 0)), "one pixel overlap")
assert(!Arrange.valid([laptop(0, 0), dell("DP-13", 2300, 0)]), "gap is invalid")

{
    const laptopOnly = [laptop(0, 0)]
    const stops = Arrange.stops(dell("DP-11", 0, 0), laptopOnly, null)
    const above = stops.filter(s => s.y === -1080).map(s => s.x).sort((a, b) => a - b)
    assert.deepEqual(above, [0, 168, 168, 336], "above: start, centred, group centre, end")
    assert(stops.every(s => !Arrange.overlaps(s, laptopOnly[0])), "stops never overlap")
    assert(stops.every(s => Arrange.touches(s, laptopOnly[0])), "stops always touch")
    assert(stops.filter(s => s.x === 168 && s.y === -1080).every(s => s.centred), "centre stops flagged")
}

{
    const spot = Arrange.landing(start, "DP-13", { x: -1700, y: -1000 })
    assert.deepEqual([spot.x, spot.y], [-1752, -1080], "near drop snaps to aligned start")
    assert(!spot.free, "aligned stop")
}

{
    const spot = Arrange.landing([laptop(0, 0), dell("DP-11", 168, -1080)], "DP-11", { x: 1000, y: -1100 })
    assert(spot.free && spot.y === -1080 && spot.x === 1000, `free offset along the edge: ${JSON.stringify(spot)}`)
    const clamped = Arrange.landing([laptop(0, 0), dell("DP-11", 168, -1080)], "DP-11", { x: 5000, y: -1080 })
    assert(Arrange.touches(clamped, laptop(0, 0)), "a far drop still shares an edge")
    const along = Arrange.landing([laptop(0, 0), dell("DP-11", 168, -1080)], "DP-11", { x: 2000, y: -1080 })
    assert.deepEqual([along.x, along.y], [Math.round(2256 - 1920 * 0.2), -1080],
                     `free offset is clamped to keep part of the edge shared: ${JSON.stringify(along)}`)
    const snapped = Arrange.landing([laptop(0, 0), dell("DP-11", 168, -1080)], "DP-11", { x: 450, y: -1080 })
    assert.deepEqual([snapped.x, snapped.y], [336, -1080], "within the snap distance an aligned stop wins")
}

{
    const first = Arrange.drop(start, "DP-13", { x: -1730, y: -1060 })
    tidy(first)
    assert.deepEqual(relative(first, "DP-11"), {
        "eDP-1": [-168, 1080], "DP-11": [0, 0], "DP-13": [-1920, 0]
    }, "DP-13 to the left of DP-11")
    const second = Arrange.drop(first, "eDP-1", { x: -940, y: 30 })
    tidy(second)
    assert.deepEqual(relative(second, "eDP-1"), {
        "eDP-1": [0, 0], "DP-11": [1128, -1080], "DP-13": [-792, -1080]
    }, "laptop centred beneath the pair")
    assert(Arrange.landing(first, "eDP-1", { x: -940, y: 30 }).centred, "the guide shows a centred landing")
}

{
    const lone = Arrange.drop(start, "eDP-1", { x: 4300, y: 0 })
    tidy(lone)
    assert.deepEqual(at(lone, "eDP-1"), [4176, 0], "laptop lands right of DP-13")
    assert.notDeepEqual(at(lone, "DP-11"), at(start, "DP-11"), "DP-11 was rejoined to the others")
}

{
    const row = [dell("DP-13", 0, 0), dell("DP-11", 1920, 0), laptop(3840, 0)]
    const moved = Arrange.drop(row, "DP-11", { x: 5000, y: 1600 })
    tidy(moved)
    assert.deepEqual(at(moved, "eDP-1"), at(row, "eDP-1"), "a display that stays connected stays put")
    assert.deepEqual(at(moved, "DP-13"), [1920, 0], "a stranded display moves to the nearest spot")
    const joined = Arrange.join([dell("DP-13", 0, 0), dell("DP-11", 6000, 0), laptop(2000, 0)], "DP-11")
    tidy(joined)
    assert.deepEqual(at(joined, "DP-11"), [6000, 0], "join keeps the moved display")
}

{
    const right = Arrange.step(start, "DP-11", "right")
    tidy(right)
    assert(at(right, "DP-11")[0] > 168, "arrow right moves right")
    const left = Arrange.step(start, "DP-11", "left")
    tidy(left)
    assert.deepEqual(at(left, "DP-11"), [0, -1080], "arrow left reaches the aligned start")
    assert.equal(Arrange.step([laptop(0, 0)], "eDP-1", "left"), null, "nothing to snap to")
    assert.equal(Arrange.step(start, "eDP-1", "sideways"), null, "unknown direction")
    const down = Arrange.step(start, "DP-11", "down")
    tidy(down)
    assert(at(down, "DP-11")[1] > -1080, "arrow down moves down")
}

assert(Arrange.same(start, start.map(r => ({ ...r }))), "same arrangement")
assert(!Arrange.same(start, [laptop(0, 0), dell("DP-11", 0, -1080), dell("DP-13", 2256, 212)]), "moved arrangement")

console.log("displays geometry ok")
