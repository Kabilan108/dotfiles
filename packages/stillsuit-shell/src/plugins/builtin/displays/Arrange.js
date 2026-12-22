var SNAP_DISTANCE = 230
var FREE_PENALTY = 260
var MIN_SHARED_EDGE = 0.2
var DIRECTIONS = {
    left: [-1, 0],
    right: [1, 0],
    up: [0, -1],
    down: [0, 1]
}

function rectOf(output) {
    return {
        name: String(output.name),
        x: Number(output.x),
        y: Number(output.y),
        width: Number(output.width),
        height: Number(output.height)
    }
}

function copy(rects) {
    return rects.map(rectOf)
}

function find(rects, name) {
    for (var i = 0; i < rects.length; i++) {
        if (rects[i].name === name)
            return rects[i]
    }
    return null
}

function bounds(rects) {
    if (rects.length === 0)
        return { x: 0, y: 0, width: 1, height: 1 }
    var left = Infinity, top = Infinity, right = -Infinity, bottom = -Infinity
    rects.forEach(function (r) {
        left = Math.min(left, r.x)
        top = Math.min(top, r.y)
        right = Math.max(right, r.x + r.width)
        bottom = Math.max(bottom, r.y + r.height)
    })
    return { x: left, y: top, width: Math.max(1, right - left), height: Math.max(1, bottom - top) }
}

function overlaps(a, b) {
    return a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height
}

function touches(a, b) {
    var sharedX = Math.min(a.x + a.width, b.x + b.width) - Math.max(a.x, b.x)
    var sharedY = Math.min(a.y + a.height, b.y + b.height) - Math.max(a.y, b.y)
    return (sharedX === 0 && sharedY > 0) || (sharedY === 0 && sharedX > 0)
}

function connected(rects) {
    if (rects.length < 2)
        return true
    var reached = [rects[0]]
    var rest = rects.slice(1)
    var grew = true
    while (rest.length > 0 && grew) {
        grew = false
        for (var i = 0; i < rest.length; i++) {
            if (reached.some(function (r) { return touches(r, rest[i]) })) {
                reached.push(rest[i])
                rest.splice(i, 1)
                grew = true
                break
            }
        }
    }
    return rest.length === 0
}

function valid(rects) {
    for (var i = 0; i < rects.length; i++) {
        for (var j = i + 1; j < rects.length; j++) {
            if (overlaps(rects[i], rects[j]))
                return false
        }
    }
    return connected(rects)
}

function stops(moving, others, raw, obstacles) {
    var blockers = obstacles || others
    var group = bounds(others)
    var out = []
    others.forEach(function (edge) {
        ["left", "right", "above", "below"].forEach(function (side) {
            var along = side === "above" || side === "below"
            var length = along ? moving.width : moving.height
            var start = along ? edge.x : edge.y
            var span = along ? edge.width : edge.height
            var groupStart = along ? group.x : group.y
            var groupSpan = along ? group.width : group.height
            var marks = [
                { at: start, centred: false },
                { at: start + span - length, centred: false },
                { at: start + (span - length) / 2, centred: true },
                { at: groupStart + (groupSpan - length) / 2, centred: true }
            ]
            var fixed = side === "left" ? edge.x - moving.width : side === "right" ? edge.x
                        + edge.width : side === "above" ? edge.y - moving.height : edge.y + edge.height
            var choices = marks
            if (raw) {
                var limitLow = start - length * (1 - MIN_SHARED_EDGE)
                var limitHigh = start + span - length * MIN_SHARED_EDGE
                var wanted = Math.max(limitLow, Math.min(limitHigh, along ? raw.x : raw.y))
                var best = null
                marks.forEach(function (mark) {
                    var gap = Math.abs(mark.at - wanted)
                    if (best === null || gap < best.gap || (gap === best.gap && mark.centred
                                                            && !best.mark.centred))
                        best = { mark: mark, gap: gap }
                })
                choices = [best.gap < SNAP_DISTANCE ? best.mark : {
                                                          at: wanted,
                                                          centred: false,
                                                          free: true
                                                      }]
            }
            choices.forEach(function (choice) {
                var at = Math.round(choice.at)
                var candidate = {
                    name: moving.name,
                    x: along ? at : fixed,
                    y: along ? fixed : at,
                    width: moving.width,
                    height: moving.height,
                    vertical: along,
                    centred: choice.centred,
                    free: !!choice.free
                }
                if (!blockers.some(function (b) { return overlaps(candidate, b) })
                        && others.some(function (o) { return touches(candidate, o) }))
                    out.push(candidate)
            })
        })
    })
    return out
}

function score(candidate, raw) {
    return Math.hypot(candidate.x - raw.x, candidate.y - raw.y) + (candidate.free ? FREE_PENALTY : 0)
}

function nearest(moving, others, raw, obstacles) {
    var best = null
    var bestScore = Infinity
    stops(moving, others, raw, obstacles).forEach(function (candidate) {
        var s = score(candidate, raw)
        if (s < bestScore) {
            best = candidate
            bestScore = s
        }
    })
    return best
}

function join(rects, first) {
    var result = copy(rects)
    var done = result.filter(function (r) { return r.name === first })
    var left = result.filter(function (r) { return r.name !== first })
    while (left.length > 0) {
        var next = left.find(function (r) {
            return done.some(function (d) { return touches(r, d) })
        })
        if (!next) {
            next = left[0]
            var obstacles = result.filter(function (r) { return r.name !== next.name })
            var spot = nearest(next, done, next, obstacles) || nearest(next, done, null, obstacles)
            if (!spot)
                return null
            next.x = spot.x
            next.y = spot.y
        }
        done.push(next)
        left = left.filter(function (r) { return r !== next })
    }
    return result
}

function landing(rects, name, raw) {
    var moving = find(rects, name)
    if (!moving)
        return null
    var others = rects.filter(function (r) { return r.name !== name })
    if (others.length === 0)
        return null
    return nearest(moving, others, { x: raw.x, y: raw.y })
}

function place(rects, name, spot) {
    if (!spot)
        return null
    var moved = copy(rects).map(function (r) {
        if (r.name === name) {
            r.x = spot.x
            r.y = spot.y
        }
        return r
    })
    var joined = join(moved, name)
    return joined && valid(joined) ? joined : null
}

function drop(rects, name, raw) {
    return place(rects, name, landing(rects, name, raw))
}

function step(rects, name, direction) {
    var d = DIRECTIONS[direction]
    var moving = find(rects, name)
    if (!d || !moving)
        return null
    var others = rects.filter(function (r) { return r.name !== name })
    var best = null
    stops(moving, others, null).forEach(function (candidate) {
        var dx = candidate.x - moving.x
        var dy = candidate.y - moving.y
        var ahead = dx * d[0] + dy * d[1]
        if (ahead <= 1)
            return
        var s = ahead + 2 * (Math.abs(dx * d[1]) + Math.abs(dy * d[0]))
        if (best === null || s < best.s || (s === best.s && candidate.centred && !best.candidate.centred))
            best = { candidate: candidate, s: s }
    })
    return best ? place(rects, name, best.candidate) : null
}

function same(a, b) {
    if (a.length !== b.length)
        return false
    return a.every(function (r) {
        var other = find(b, r.name)
        return other !== null && other.x === r.x && other.y === r.y
    })
}

if (typeof module !== "undefined") module.exports = {
    SNAP_DISTANCE: SNAP_DISTANCE,
    FREE_PENALTY: FREE_PENALTY,
    rectOf: rectOf,
    bounds: bounds,
    overlaps: overlaps,
    touches: touches,
    connected: connected,
    valid: valid,
    stops: stops,
    nearest: nearest,
    join: join,
    landing: landing,
    drop: drop,
    step: step,
    same: same
}
