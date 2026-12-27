-- Touch recogniser for Chromatic Flow, driven against a recording handler.

local Gestures = require "game.gestures"

-- y < 100: button, 100-499: board (x < 50 is a piece), 500+: tray
local function new()
    local log = {}
    local h = { log = log, zoom = true }
    local function rec(name)
        return function(_, ...)
            log[#log + 1] = name
            h[name .. "Args"] = { ... }
        end
    end
    for _, n in ipairs({ "press", "unpress", "tap", "dragStart", "dragMove", "dragEnd", "dragCancel",
        "panStart", "panMove", "panEnd", "pinchStart", "pinchMove", "gestureCancel" }) do
        h[n] = rec(n)
    end
    function h:hit(x, y)
        if x < 0 then return nil end
        if y < 100 then return "button", "b" end
        if y >= 500 then return "tray", "t" end
        if x < 50 then return "piece", "p" end
        return "board"
    end
    function h:canPinch(_, y) return y >= 100 and y < 500 end
    function h:inside(kind, _, _, y)
        if kind == "tray" then return y >= 500 end
        return y < 100
    end
    function h:leftTray(_, y) return y < 500 end
    function h:doubleTap()
        log[#log + 1] = "doubleTap"
        return h.zoom
    end
    return Gestures.new(h), h
end

local function said(h, expected)
    assert.equal(expected, table.concat(h.log, " "))
end

describe("Chromatic gestures: taps", function()
    it("a small wobble is still a tap", function()
        local g, h = new()
        g:down(1, 20, 200)
        g:move(1, 25, 204)
        g:up(1, 25, 204)
        said(h, "press unpress tap")
        assert.is_true(g:isIdle())
    end)

    it("a tap on empty board acts at once, a second one is a double tap", function()
        local g, h = new()
        g:down(1, 200, 200); g:up(1, 200, 200)
        said(h, "press unpress tap")
        g:update(0.15)
        g:down(1, 205, 200); g:up(1, 205, 200)
        said(h, "press unpress tap press unpress doubleTap")
    end)

    it("slow, distant or declined double taps are two taps", function()
        for _, case in ipairs({ { 0.5, 200, true }, { 0.1, 300, true }, { 0.1, 200, false } }) do
            local g, h = new()
            h.zoom = case[3]
            g:down(1, 200, 200); g:up(1, 200, 200)
            g:update(case[1])
            g:down(1, case[2], 200); g:up(1, case[2], 200)
            assert.equal("tap", h.log[#h.log])
        end
    end)

    it("tapping two pieces quickly is never a double tap", function()
        local g, h = new()
        for _ = 1, 2 do g:down(1, 20, 200); g:up(1, 20, 200) end
        said(h, "press unpress tap press unpress tap")
    end)

    it("sliding off a button cancels it", function()
        local g, h = new()
        g:down(1, 200, 50)
        g:move(1, 200, 150)
        g:up(1, 200, 150)
        said(h, "press unpress unpress")
    end)
end)

describe("Chromatic gestures: drags and pans", function()
    it("a piece is picked up past the threshold", function()
        local g, h = new()
        g:down(1, 20, 200)
        g:move(1, 20, 206)
        said(h, "press")
        g:move(1, 20, 208)
        g:move(1, 20, 250)
        g:up(1, 20, 250)
        said(h, "press unpress dragStart dragMove dragEnd")
    end)

    it("a tray slot needs upward movement or leaving the dock", function()
        local g, h = new()
        g:down(1, 200, 600)
        g:move(1, 230, 600)
        said(h, "press")
        g:move(1, 230, 560)
        assert.equal("dragStart", h.log[#h.log])

        g, h = new()
        g:down(1, 200, 510)
        g:move(1, 230, 498)
        assert.equal("dragStart", h.log[#h.log])
    end)

    it("an empty-board drag pans with per-event deltas", function()
        local g, h = new()
        g:down(1, 200, 200)
        g:move(1, 210, 200)
        g:move(1, 215, 203)
        assert.equal(5, h.panMoveArgs[1])
        assert.equal(3, h.panMoveArgs[2])
        g:up(1, 215, 203)
        said(h, "press panStart panMove panEnd")
    end)
end)

describe("Chromatic gestures: two fingers", function()
    it("pan to pinch to pan", function()
        local g, h = new()
        g:down(1, 200, 200)
        g:move(1, 220, 200)
        g:down(2, 300, 200)
        g:move(2, 320, 200)
        g:up(1, 220, 200)
        assert.equal(320, h.panStartArgs[1])
        g:move(2, 330, 200)
        g:up(2, 330, 200)
        said(h, "press panStart pinchStart pinchMove panStart panMove panEnd")
        assert.is_true(g:isIdle())
    end)

    it("a pinch that starts on a piece never taps or drags it", function()
        local g, h = new()
        g:down(1, 20, 200)
        g:down(2, 300, 200)
        g:move(1, 60, 200)
        g:up(2, 300, 200)
        g:up(1, 60, 200)
        said(h, "press unpress pinchStart pinchMove panStart panEnd")
    end)

    it("a second finger is ignored during a drag, and in the dock", function()
        local g, h = new()
        g:down(1, 20, 200)
        g:move(1, 20, 250)
        g:down(2, 300, 200)
        g:move(2, 300, 300)
        g:up(2, 300, 300)
        said(h, "press unpress dragStart")
        g:up(1, 20, 250)
        assert.is_true(g:isIdle())

        g, h = new()
        g:down(1, 200, 200)
        g:down(2, 200, 600)
        g:up(1, 200, 200)
        said(h, "press unpress tap")
    end)

    it("a resting palm neither pinches nor spoils a tap; spreading or moving together does pinch", function()
        local g, h = new()
        g:down(1, 200, 200); g:down(2, 300, 300); g:move(2, 303, 302)
        g:up(1, 200, 200); g:up(2, 303, 302)
        said(h, "press unpress tap"); assert.is_true(g:isIdle())
        g, h = new()
        g:down(1, 20, 200); g:down(2, 300, 300); g:up(2, 300, 300); g:up(1, 20, 200)
        said(h, "press unpress tap")
        g, h = new()
        g:down(1, 200, 200); g:down(2, 300, 200); g:move(1, 200, 206); g:move(2, 300, 206)
        said(h, "press unpress pinchStart pinchMove")
        -- One finger moves first, the other a moment later: still a pinch. If it never does, a drag.
        g, h = new()
        g:down(1, 20, 200); g:down(2, 300, 200); g:move(1, 20, 212); g:move(2, 300, 212)
        said(h, "press unpress pinchStart pinchMove")
        g, h = new()
        g:down(1, 20, 200); g:down(2, 300, 200); g:move(1, 20, 212); g:update(0.05); g:move(1, 20, 214)
        assert.equal("dragStart", h.log[#h.log]); g:up(2, 300, 200); g:up(1, 20, 214)
        assert.equal("dragEnd", h.log[#h.log]); assert.is_true(g:isIdle())
    end)

    it("a finger that has lain still gives way to the next one, except to pinch the empty board", function()
        local g, h = new()
        g:down(1, 200, 200); g:update(0.4); g:down(2, 20, 300); g:up(2, 20, 300)
        said(h, "press unpress press unpress tap"); assert.equal("piece", h.tapArgs[1]); g:up(1, 200, 200); assert.is_true(g:isIdle())
        g, h = new()                                          -- not yet at rest: the second one may be a palm
        g:down(1, 200, 200); g:update(0.2); g:down(2, 20, 300); g:up(2, 20, 300); said(h, "press"); g:up(1, 200, 200); assert.equal("board", h.tapArgs[1])
        g, h = new()                                          -- a tray slot under a resting thumb isn't tapped as it lifts
        g:down(1, 200, 600); g:update(0.4); g:down(2, 200, 50); g:up(1, 200, 600); g:up(2, 200, 50)
        said(h, "press unpress press unpress tap"); assert.equal("button", h.tapArgs[1])
        g, h = new()
        g:down(1, 200, 200); g:update(0.4); g:down(2, 300, 200); g:move(2, 320, 200); said(h, "press unpress pinchStart pinchMove")
        g, h = new()                                          -- a tap on the board next to it
        g:down(1, 200, 200); g:update(0.4); g:down(2, 300, 200); g:up(2, 300, 200); assert.equal(300, h.tapArgs[3]); assert.is_true(g:isIdle())
    end)

    it("of two thumbs in turn, both are heard", function()
        local g, h = new()
        g:down(1, 200, 600); g:down(2, 300, 200); g:up(1, 200, 600); assert.equal("tray", h.tapArgs[1])
        g:up(2, 300, 200); assert.equal("board", h.tapArgs[1]); said(h, "press unpress tap press unpress tap")
        g, h = new()                                          -- but one that is still there long after isn't tapping
        g:down(1, 200, 600); g:down(2, 300, 200); g:update(0.4); g:up(1, 200, 600); g:up(2, 300, 200); said(h, "press unpress tap")
    end)

    it("a finger that is taken away calls off what it did, and only that", function()
        local g, h = new()
        g:down(1, 20, 200); g:move(1, 20, 250); g:cancelled(1); said(h, "press unpress dragStart dragCancel"); assert.is_true(g:isIdle())
        g:up(1, 20, 250); said(h, "press unpress dragStart dragCancel")
        g, h = new(); g:down(1, 20, 200); g:cancelled(1); said(h, "press unpress")
        g, h = new(); g:down(1, 20, 200); g:down(2, 300, 200); g:cancelled(2); g:up(1, 20, 200); said(h, "press unpress tap")
        for _, gone in ipairs({ 1, 2 }) do
            g, h = new(); g:down(1, 200, 200); g:down(2, 300, 200); g:move(2, 320, 200); g:cancelled(gone)
            assert.equal(gone == 1 and 320 or 200, h.panStartArgs[1]); g:move(3 - gone, 310, 200); g:up(3 - gone, 310, 200)
            said(h, "press unpress pinchStart pinchMove panStart panMove panEnd"); assert.is_true(g:isIdle())
        end
    end)

    it("a tray slot can be pulled up at a slant", function()
        local g, h = new()
        g:down(1, 200, 700); g:move(1, 265, 700); said(h, "press")
        g:move(1, 265, 680)
        assert.equal("dragStart", h.log[#h.log]); assert.equal("t", h.dragStartArgs[2])
    end)

    it("third fingers, unknown ids and late releases do nothing", function()
        local g, h = new()
        g:up(9, 1, 1); g:move(9, 1, 1)
        g:down(1, 200, 200); g:down(2, 300, 200); g:down(3, 250, 300)
        g:move(3, 250, 350); g:up(3, 250, 350)
        g:move(2, 320, 200)
        g:cancel()
        said(h, "press unpress pinchStart pinchMove gestureCancel")
        g:up(1, 200, 200); g:up(2, 300, 200)
        said(h, "press unpress pinchStart pinchMove gestureCancel")
        g:down(1, 20, 200); g:up(1, 20, 200)
        assert.equal("tap", h.log[#h.log])
    end)

    it("recovers when a release is lost and the id is reused", function()
        local g, h = new()
        g:down(1, 20, 200)
        g:move(1, 20, 250)
        g:down(1, 20, 200)
        g:up(1, 20, 200)
        said(h, "press unpress dragStart dragCancel press unpress tap")
        assert.is_true(g:isIdle())
    end)
end)
