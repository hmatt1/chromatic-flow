-- Camera maths for Chromatic Flow: bounds, inertia, rubber band, pinch, zoom.

local Layout = require "game.layout"
local Camera = require "game.camera"

local L = Layout.compute(390, 844, 16, 20)

local function near(a, b, eps)
    assert(math.abs(a - b) <= (eps or 0.01), "Expected " .. a .. ", got " .. b)
end

local function new() return Camera.new(L, 16, 20) end

local function run(cam, seconds, dt)
    dt = dt or 1 / 60
    for _ = 1, math.floor(seconds / dt + 0.5) do cam:update(dt) end
end

local function zoomed(cs)
    local cam = new()
    cam:zoomAt(195, 388, cs or 48, 0.1)
    run(cam, 0.2)
    return cam
end

local function in_bounds(cam)
    local lo, hi = cam:boundsX(cam.cs)
    assert(cam.x >= lo - 0.01 and cam.x <= hi + 0.01, "x out of bounds: " .. cam.x)
    lo, hi = cam:boundsY(cam.cs)
    assert(cam.y >= lo - 0.01 and cam.y <= hi + 0.01, "y out of bounds: " .. cam.y)
end

describe("Chromatic camera: framing", function()
    it("starts with the whole board visible and centred", function()
        local cam = new()
        near(L.fitCell, cam.cs)
        near(L.play.x + L.play.w / 2, cam.x + 8 * cam.cs)
        near(L.play.y + L.play.h / 2, cam.y + 10 * cam.cs)
    end)

    it("maps cell centres back to the same cell", function()
        local cam = zoomed()
        local gx, gy = cam:toCell(cam:cellCentre(7, 12))
        assert.equal(7, gx)
        assert.equal(12, gy)
    end)

    it("resize keeps a fitted board fitted", function()
        local cam = new()
        local wide = Layout.compute(844, 390, 16, 20)
        cam:resize(wide)
        near(wide.fitCell, cam.cs)
        in_bounds(cam)
    end)

    it("resize keeps the centred cell and zoom when zoomed in", function()
        local cam = zoomed()
        local x0, y0 = cam:toCell(195, 388)
        local l2 = Layout.compute(400, 900, 16, 20)
        cam:resize(l2)
        near(48, cam.cs)
        local x1, y1 = cam:toCell(l2.play.w / 2, l2.play.y + l2.play.h / 2)
        assert.equal(x0, x1)
        assert.equal(y0, y1)
    end)
end)

describe("Chromatic camera: with squares around the board", function()
    local function wide() return Camera.new(L, 16, 20, 2) end

    it("is at home as without them", function()
        local cam, plain = wide(), new()
        near(plain.x, cam.x); near(plain.y, cam.y); near(plain.cs, cam.cs); in_bounds(cam)
        assert(cam.minCs < cam.homeCs); near(cam.homeCs, plain.minCs)
    end)

    it("goes back home from anywhere, and stays there when the screen changes", function()
        local cam = wide(); local x, y = cam.x, cam.y
        cam:zoomAt(50, 200, 48, 0.1); run(cam, 0.2); assert.is_true(cam:isZoomed())
        cam:goHome(0.1); assert.is_false(cam:isZoomed()); run(cam, 0.2)
        assert.equal(x, cam.x); assert.equal(y, cam.y); assert.equal(cam.homeCs, cam.cs)
        cam:zoomAt(195, 388, 1, 0.1); run(cam, 0.2); near(cam.minCs, cam.cs); assert.is_true(cam:isZoomed()); in_bounds(cam)
        cam:fit(); local l2 = Layout.compute(400, 900, 16, 20); cam:resize(l2)
        near(l2.fitCell, cam.cs); near(l2.play.x + l2.play.w / 2, cam.x + 8 * cam.cs)
        cam:nudge(-30, 0); x = cam.x; assert(x < l2.play.x); cam:resize(l2); near(x, cam.x)          -- pushed: it stays pushed
    end)
end)

describe("Chromatic camera: panning", function()
    it("follows the finger one to one inside the bounds", function()
        local cam = zoomed()
        local x, y = cam.x, cam.y
        cam:panStart(200, 400)
        cam:panMove(-30, 20, 170, 420)
        near(x - 30, cam.x)
        near(y + 20, cam.y)
    end)

    it("resists past an edge and springs back", function()
        local cam = zoomed()
        cam:panStart(200, 400)
        for i = 1, 60 do cam:panMove(20, 0, 200 + i * 20, 400) end
        local _, hi = cam:boundsX(cam.cs)
        assert(cam.x > hi, "should pass the edge")
        assert(cam.x < hi + L.play.w, "should never lose the board")
        run(cam, 0.3)
        cam:panEnd()
        run(cam, 1.5)
        near(hi, cam.x)
    end)

    it("glides after release, then stops", function()
        local cam = zoomed()
        cam:panStart(200, 400)
        for i = 1, 6 do
            cam:panMove(-5, 0, 200 - i * 5, 400)
            cam:update(1 / 60)
        end
        local x = cam.x
        cam:panEnd()
        near(300, cam:speed(), 1)
        run(cam, 0.1)
        assert(cam.x < x - 10, "should keep moving")
        run(cam, 3)
        assert.equal(0, cam:speed())
        local lo = cam:boundsX(cam.cs)
        assert(cam.x > lo + 20, "friction should stop it, not the edge")
        near(x - 85, cam.x, 5)
    end)

    it("does not glide when the finger rests before lifting", function()
        local cam = zoomed()
        cam:panStart(200, 400)
        for i = 1, 6 do
            cam:panMove(-8, 0, 200 - i * 8, 400)
            cam:update(1 / 60)
        end
        run(cam, 0.2)
        cam:panEnd()
        assert.equal(0, cam:speed())
    end)

    it("glides the same distance at 60 and 120 Hz, edges included", function()
        for _, v in ipairs({ 250, 3000 }) do
            local at = {}
            for i, dt in ipairs({ 1 / 60, 1 / 120 }) do
                local cam = zoomed()
                cam.vx = v
                run(cam, 0.25, dt)
                at[i] = cam.x
            end
            near(at[1], at[2], 0.5)
        end
    end)

    it("grabbing the board mid-bounce does not jump", function()
        local cam = zoomed()
        cam.vx = 3000
        run(cam, 0.15)
        local x = cam.x
        local _, hi = cam:boundsX(cam.cs)
        assert(x > hi, "should be bouncing")
        cam:panStart(200, 400)
        near(x, cam.x)
        cam:panMove(1, 0, 201, 400)
        assert(cam.x > x and cam.x - x <= 1, "moved by " .. (cam.x - x))
    end)
end)

describe("Chromatic camera: pinch", function()
    it("keeps the point under the midpoint fixed", function()
        local cam = zoomed(40)
        local mx, my = 180, 400
        local wx, wy = (mx - cam.x) / cam.cs, (my - cam.y) / cam.cs
        cam:pinchStart(mx - 50, my, mx + 50, my)
        for d = 52, 75 do
            cam:pinchMove(mx - d, my, mx + d, my)
            near(mx, cam.x + wx * cam.cs, 0.001)
            near(my, cam.y + wy * cam.cs, 0.001)
        end
        near(60, cam.cs)
    end)

    it("pans with the midpoint", function()
        local cam = zoomed()
        local x, y = cam.x, cam.y
        cam:pinchStart(100, 400, 200, 400)
        cam:pinchMove(110, 390, 210, 390)
        near(x + 10, cam.x)
        near(y - 10, cam.y)
        near(48, cam.cs)
    end)

    it("over-zooms softly both ways and springs back", function()
        for _, case in ipairs({ { 30, 180, L.CELL_MAX or 72 }, { 180, 20, L.fitCell } }) do
            local cam = zoomed()
            cam:pinchStart(195 - case[1], 400, 195 + case[1], 400)
            cam:pinchMove(195 - case[2], 400, 195 + case[2], 400)
            cam:pinchMove(195 - case[2], 400, 195 + case[2], 400)
            assert(math.abs(cam.cs - case[3]) > 1, "should overshoot")
            cam:release()
            run(cam, 2)
            near(case[3], cam.cs)
            in_bounds(cam)
        end
    end)

    it("survives fingers landing on the same point", function()
        local cam = new()
        cam:pinchStart(200, 400, 200, 400)
        cam:pinchMove(200, 400, 200, 400)
        cam:release()
        run(cam, 1)
        assert(cam.cs == cam.cs and cam.x == cam.x, "NaN")
    end)
end)

describe("Chromatic camera: zoomAt and nudge", function()
    it("animates about the tapped point and lands exactly", function()
        local cam = zoomed(40)
        local wx = (200 - cam.x) / cam.cs
        cam:zoomAt(200, 400, 60, 0.28)
        for _ = 1, 10 do
            cam:update(1 / 60)
            near(200, cam.x + wx * cam.cs, 0.01)
        end
        run(cam, 0.3)
        assert.equal(60, cam.cs)
        assert.is_nil(cam.anim)
    end)

    it("clamps the zoom to its limits", function()
        local cam = new()
        cam:zoomAt(200, 400, 500, 0.1)
        run(cam, 0.3)
        near(Layout.CELL_MAX, cam.cs)
        in_bounds(cam)
    end)

    it("nudge stops at the edge and does nothing on a fitted board", function()
        local cam = new()
        local x = cam.x
        cam:nudge(50, 0)
        assert.equal(x, cam.x)
        cam = zoomed()
        for _ = 1, 100 do cam:nudge(50, -50) end
        local _, hi = cam:boundsX(cam.cs)
        local lo = cam:boundsY(cam.cs)
        near(hi, cam.x)
        near(lo, cam.y)
    end)
end)
