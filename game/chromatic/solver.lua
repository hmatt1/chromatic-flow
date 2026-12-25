-- FILE: ~/love2d-iphone/game/chromatic/solver.lua

local status, Objects = pcall(require, "game.chromatic.objects")
if not status then
    status, Objects = pcall(require, "chromatic.objects")
    if not status then
        Objects = require("objects")
    end
end

local Dir = Objects.Dir
local ObjType = Objects.Type

local Solver = {}

-- Constants (from GDD Section 12)
local K         = 0.15    -- distance decay rate
local EPSILON   = 0.01    -- intensity floor; beam discarded below this
local ALPHA     = 1.0     -- booster gain coefficient
local MAX_BOOST = 2.0     -- hard ceiling on boost_factor
local OMEGA     = 0.7     -- Jacobi damping factor
local EPS_CONV  = 1e-4    -- convergence threshold (max per-entry delta)
local MAX_ITER  = 200     -- iteration cap (exceeding = solver bug)
local I_MAX     = 1000    -- safety clamp (should never fire in production)
local S_MAX     = 10.0    -- cap on stress value for rendering

Solver.K         = K
Solver.EPSILON   = EPSILON
Solver.ALPHA     = ALPHA
Solver.MAX_BOOST = MAX_BOOST
Solver.OMEGA     = OMEGA
Solver.EPS_CONV  = EPS_CONV
Solver.MAX_ITER  = MAX_ITER
Solver.I_MAX     = I_MAX
Solver.S_MAX     = S_MAX

local function beamKey(x, y, dir)
    return x .. "," .. y .. "," .. dir
end

local function intensity(b)
    return (b and ((b.r or 0) + (b.g or 0) + (b.b or 0))) or 0
end

local function decayBeam(beam, distance)
    if not beam then return nil end
    local factor = math.exp(-K * distance)
    local r = (beam.r or 0) * factor
    local g = (beam.g or 0) * factor
    local b = (beam.b or 0) * factor
    if (r + g + b) < EPSILON then
        return nil
    end
    return { r = r, g = g, b = b }
end

local function deepCopyBeams(beams)
    if not beams then return {} end
    local copy = {}
    for k, v in pairs(beams) do
        if v then
            copy[k] = { r = v.r or 0, g = v.g or 0, b = v.b or 0 }
        end
    end
    return copy
end

local function maxDelta(prev, curr)
    local maxD = 0
    local keys = {}
    if prev then for k in pairs(prev) do keys[k] = true end end
    if curr then for k in pairs(curr) do keys[k] = true end end

    for k in pairs(keys) do
        local pb = prev and prev[k]
        local cb = curr and curr[k]
        local pr, pg, pb_v = pb and pb.r or 0, pb and pb.g or 0, pb and pb.b or 0
        local cr, cg, cb_v = cb and cb.r or 0, cb and cb.g or 0, cb and cb.b or 0

        local dr = math.abs(cr - pr)
        local dg = math.abs(cg - pg)
        local db = math.abs(cb_v - pb_v)

        if dr > maxD then maxD = dr end
        if dg > maxD then maxD = dg end
        if db > maxD then maxD = db end
    end
    return maxD
end

local function computeS(rho)
    if rho >= 1 then return S_MAX end
    return math.min(rho / (1.0 - rho), S_MAX)
end

local function clampIntensity(beams)
    if not beams then return {} end
    for k, b in pairs(beams) do
        if b then
            local tot = (b.r or 0) + (b.g or 0) + (b.b or 0)
            if tot > I_MAX then
                io.stderr:write("[Solver] WARNING: Beam intensity at " .. tostring(k) .. " exceeded I_MAX (" .. tostring(tot) .. " > " .. tostring(I_MAX) .. ")\n")
                local scale = I_MAX / tot
                b.r = b.r * scale
                b.g = b.g * scale
                b.b = b.b * scale
            end
        end
    end
    return beams
end

local function lerpBeams(prev, curr, omega)
    local result = {}
    local keys = {}
    if prev then for k in pairs(prev) do keys[k] = true end end
    if curr then for k in pairs(curr) do keys[k] = true end end

    local one_minus = 1.0 - omega
    for k in pairs(keys) do
        local pb = prev and prev[k]
        local cb = curr and curr[k]

        local pr, pg, pb_v = pb and pb.r or 0, pb and pb.g or 0, pb and pb.b or 0
        local cr, cg, cb_v = cb and cb.r or 0, cb and cb.g or 0, cb and cb.b or 0

        local lr = pr * one_minus + cr * omega
        local lg = pg * one_minus + cg * omega
        local lb = pb_v * one_minus + cb_v * omega

        if (lr + lg + lb) >= EPSILON then
            result[k] = { r = lr, g = lg, b = lb }
        end
    end
    return result
end

local function prepareLayoutBounds(layout)
    if not layout then return end
    if layout.minX and layout.minY then return end

    local hasZero = false
    local minCoordX, minCoordY = 1000, 1000
    local function checkXY(x, y)
        if x and y then
            if x == 0 or y == 0 then hasZero = true end
            if x < minCoordX then minCoordX = x end
            if y < minCoordY then minCoordY = y end
        end
    end

    if layout.cells then
        for k in pairs(layout.cells) do
            local cx, cy = k:match("^(-?%d+),(-?%d+)$")
            checkXY(tonumber(cx), tonumber(cy))
        end
    end
    if layout.sources then
        for _, s in ipairs(layout.sources) do checkXY(s.x, s.y) end
    end
    if layout.holes then
        for _, h in ipairs(layout.holes) do checkXY(h.x, h.y) end
    end

    if hasZero or minCoordX == 0 or minCoordY == 0 then
        layout.minX = 0
        layout.minY = 0
    else
        layout.minX = 1
        layout.minY = 1
    end
end

local function isOutOfBounds(x, y, layout)
    if not layout then return false end
    local minX = layout.minX or 0
    local minY = layout.minY or 0
    if layout.gridW then
        local maxX = minX + layout.gridW - 1
        if x < minX or x > maxX then return true end
    end
    if layout.gridH then
        local maxY = minY + layout.gridH - 1
        if y < minY or y > maxY then return true end
    end
    return false
end

local function acceptsInput(targetCell, entryFace)
    if not targetCell then return false end
    local tType = targetCell.type
    local tConfig = targetCell.config or {}

    if tType == ObjType.WALL or tType == "WALL" or tType == ObjType.SOURCE or tType == "SOURCE" then
        return false
    elseif tType == ObjType.MIRROR or tType == "MIRROR" then
        local redirect = tConfig.orient and Objects.MIRROR_REDIRECT[tConfig.orient]
        return redirect and redirect[entryFace] ~= nil
    elseif tType == ObjType.SPLITTER or tType == "SPLITTER" then
        local outputs = tConfig.outputs or {}
        for _, outDir in ipairs(outputs) do
            if outDir == entryFace then return false end
        end
        return true
    elseif tType == ObjType.PRISM or tType == "PRISM" then
        return entryFace == tConfig.inputFace
    elseif tType == ObjType.COMBINER or tType == "COMBINER" then
        local inputFaces = tConfig.inputFaces or {}
        for _, face in ipairs(inputFaces) do
            if face == entryFace then return true end
        end
        return false
    elseif tType == ObjType.BOOSTER or tType == "BOOSTER" then
        return entryFace == tConfig.passFace or entryFace == tConfig.feedFace
    end
    return false
end

function Solver.flagBoostersInCycles(layout)
    if not layout or not layout.cells then return end
    prepareLayoutBounds(layout)

    -- Reset all boosterInCycle flags
    for _, cell in pairs(layout.cells) do
        if cell.type == ObjType.BOOSTER or cell.type == "BOOSTER" then
            cell.boosterInCycle = false
        end
    end

    local adj = {}
    local nodes = {}
    for key in pairs(layout.cells) do
        nodes[key] = true
    end

    -- Build adjacency list
    for srcKey, cell in pairs(layout.cells) do
        local ox, oy = srcKey:match("^(-?%d+),(-?%d+)$")
        ox, oy = tonumber(ox), tonumber(oy)

        local exitFaces = {}
        local cType = cell.type
        local cConfig = cell.config or {}

        if cType == ObjType.SOURCE or cType == "SOURCE" then
            if cConfig.dir then table.insert(exitFaces, cConfig.dir) end
        elseif cType == ObjType.MIRROR or cType == "MIRROR" then
            local redirect = cConfig.orient and Objects.MIRROR_REDIRECT[cConfig.orient]
            if redirect then
                for _, ef in pairs(redirect) do
                    table.insert(exitFaces, ef)
                end
            end
        elseif cType == ObjType.SPLITTER or cType == "SPLITTER" then
            for _, ef in ipairs(cConfig.outputs or {}) do
                table.insert(exitFaces, ef)
            end
        elseif cType == ObjType.PRISM or cType == "PRISM" then
            if cConfig.outputR then table.insert(exitFaces, cConfig.outputR) end
            if cConfig.outputG then table.insert(exitFaces, cConfig.outputG) end
            if cConfig.outputB then table.insert(exitFaces, cConfig.outputB) end
        elseif cType == ObjType.COMBINER or cType == "COMBINER" then
            if cConfig.outputFace then table.insert(exitFaces, cConfig.outputFace) end
        elseif cType == ObjType.BOOSTER or cType == "BOOSTER" then
            if cConfig.exitFace then table.insert(exitFaces, cConfig.exitFace) end
        end

        for _, exitDir in ipairs(exitFaces) do
            local dx, dy = Dir.toVector(exitDir)
            local curX, curY = ox + dx, oy + dy
            while not isOutOfBounds(curX, curY, layout) do
                local targetKey = curX .. "," .. curY
                local hitHole = false
                if layout.holes then
                    for _, h in ipairs(layout.holes) do
                        if h.x == curX and h.y == curY then
                            hitHole = true
                            break
                        end
                    end
                end
                if hitHole then break end

                local targetCell = layout.cells[targetKey]
                if targetCell then
                    local entryFace = Dir.opposite(exitDir)
                    if acceptsInput(targetCell, entryFace) then
                        adj[srcKey] = adj[srcKey] or {}
                        table.insert(adj[srcKey], targetKey)
                    end
                    break
                end
                curX = curX + dx
                curY = curY + dy
            end
        end
    end

    -- Tarjan's SCC Algorithm
    local index = 0
    local stack = {}
    local indices = {}
    local lowlinks = {}
    local onStack = {}
    local sccs = {}

    local function strongconnect(node)
        index = index + 1
        indices[node] = index
        lowlinks[node] = index
        table.insert(stack, node)
        onStack[node] = true

        local neighbors = adj[node] or {}
        for _, w in ipairs(neighbors) do
            if not indices[w] then
                strongconnect(w)
                if lowlinks[w] < lowlinks[node] then
                    lowlinks[node] = lowlinks[w]
                end
            elseif onStack[w] then
                if indices[w] < lowlinks[node] then
                    lowlinks[node] = indices[w]
                end
            end
        end

        if lowlinks[node] == indices[node] then
            local scc = {}
            repeat
                local w = table.remove(stack)
                onStack[w] = false
                table.insert(scc, w)
            until w == node
            table.insert(sccs, scc)
        end
    end

    for node in pairs(nodes) do
        if not indices[node] then
            strongconnect(node)
        end
    end

    -- Flag boosters in non-trivial SCCs
    for _, scc in ipairs(sccs) do
        local isNonTrivial = false
        if #scc > 1 then
            isNonTrivial = true
        elseif #scc == 1 then
            local node = scc[1]
            local neighbors = adj[node] or {}
            for _, w in ipairs(neighbors) do
                if w == node then
                    isNonTrivial = true
                    break
                end
            end
        end

        if isNonTrivial then
            for _, k in ipairs(scc) do
                local c = layout.cells[k]
                if c and (c.type == ObjType.BOOSTER or c.type == "BOOSTER") then
                    c.boosterInCycle = true
                end
            end
        end
    end
end

function Solver.propagate(layout, gamma, prevBeams)
    prepareLayoutBounds(layout)
    local newBeams = {}
    local rhoMap = {}
    local balanceMap = {}

    local objectOutputs = {}

    -- Beams are recorded in the cell of the hole they end in, but go no further
    local holeAt = {}
    for _, h in ipairs(layout.holes or {}) do holeAt[h.x .. "," .. h.y] = true end

    if layout.cells then
        for cellKey, cell in pairs(layout.cells) do
            local ox, oy = cellKey:match("^(-?%d+),(-?%d+)$")
            ox, oy = tonumber(ox), tonumber(oy)

            local inputs = {}
            for _, face in ipairs({ "N", "E", "S", "W" }) do
                local travelDir = Dir.opposite(face)
                local dx, dy = Dir.toVector(travelDir)
                local prevX, prevY = ox - dx, oy - dy
                local prevKey = beamKey(prevX, prevY, travelDir)
                local prevBeam = prevBeams and prevBeams[prevKey]
                if prevBeam and not holeAt[prevX .. "," .. prevY] then
                    local arr = decayBeam(prevBeam, 1)
                    if arr then
                        inputs[face] = arr
                    end
                end
            end

            local outputs, rho = {}, 0
            local cType = cell.type
            local cConfig = cell.config or {}

            if cType == ObjType.SOURCE or cType == "SOURCE" then
                outputs, rho = Objects.applySource(cConfig, gamma)
                rhoMap[cellKey] = { rho = 0, S = 0 }
            elseif cType == ObjType.MIRROR or cType == "MIRROR" then
                outputs, rho = Objects.applyMirror(cConfig, inputs)
                rhoMap[cellKey] = { rho = 0, S = 0 }
            elseif cType == ObjType.SPLITTER or cType == "SPLITTER" then
                outputs, rho = Objects.applySplitter(cConfig, inputs)
                rhoMap[cellKey] = { rho = rho, S = computeS(rho) }
            elseif cType == ObjType.PRISM or cType == "PRISM" then
                outputs, rho = Objects.applyPrism(cConfig, inputs)
                rhoMap[cellKey] = { rho = rho, S = computeS(rho) }
            elseif cType == ObjType.COMBINER or cType == "COMBINER" then
                local B
                outputs, rho, B = Objects.applyCombiner(cConfig, inputs)
                rhoMap[cellKey] = { rho = rho, S = computeS(rho), balance = B }
                balanceMap[cellKey] = B
            elseif cType == ObjType.BOOSTER or cType == "BOOSTER" then
                local rho_booster, rho_feed
                outputs, rho_booster, rho_feed = Objects.applyBooster(cConfig, inputs, cell.boosterInCycle)
                rho = rho_booster
                rhoMap[cellKey] = { rho = rho_booster, S = computeS(rho_booster), rho_feed = rho_feed }
            elseif cType == ObjType.WALL or cType == "WALL" then
                outputs, rho = Objects.applyWall(inputs)
                rhoMap[cellKey] = { rho = 0, S = 0 }
            end

            objectOutputs[cellKey] = outputs
        end
    end

    local function traceOutputRay(startx, starty, exitDir, beam)
        if not beam or (intensity(beam) < EPSILON) then return end
        local key0 = beamKey(startx, starty, exitDir)
        newBeams[key0] = { r = beam.r, g = beam.g, b = beam.b }

        local dx, dy = Dir.toVector(exitDir)
        local curX, curY = startx + dx, starty + dy
        local dist = 1

        while not isOutOfBounds(curX, curY, layout) do
            local curKey = curX .. "," .. curY

            local hitHole = false
            if layout.holes then
                for _, h in ipairs(layout.holes) do
                    if h.x == curX and h.y == curY then
                        hitHole = true
                        break
                    end
                end
            end

            if hitHole then
                local decayed = decayBeam(beam, dist)
                if decayed then
                    newBeams[beamKey(curX, curY, exitDir)] = decayed
                end
                break
            end

            if layout.cells and layout.cells[curKey] then
                break
            end

            local decayed = decayBeam(beam, dist)
            if not decayed then break end

            newBeams[beamKey(curX, curY, exitDir)] = decayed
            curX = curX + dx
            curY = curY + dy
            dist = dist + 1
        end
    end

    if layout.cells then
        for cellKey, outs in pairs(objectOutputs) do
            local ox, oy = cellKey:match("^(-?%d+),(-?%d+)$")
            ox, oy = tonumber(ox), tonumber(oy)
            for exitDir, beam in pairs(outs) do
                traceOutputRay(ox, oy, exitDir, beam)
            end
        end
    end

    return newBeams, rhoMap, balanceMap
end

function Solver.solve(layout, gamma)
    Solver.flagBoostersInCycles(layout)

    local beams = {}
    local rhoMap = {}
    local balanceMap = {}
    local converged = false

    for iter = 1, MAX_ITER do
        local prevBeams = deepCopyBeams(beams)
        local newBeams, newRho, newBalance = Solver.propagate(layout, gamma, prevBeams)

        local dampedBeams = lerpBeams(prevBeams, newBeams, OMEGA)
        dampedBeams = clampIntensity(dampedBeams)

        local delta = maxDelta(prevBeams, dampedBeams)
        beams = dampedBeams
        rhoMap = newRho
        balanceMap = newBalance

        if delta < EPS_CONV then
            converged = true
            break
        end
    end

    if not converged then
        io.stderr:write("[Solver] WARNING: did not converge after " .. MAX_ITER .. " iterations\n")
    end

    local deliveredBeams = {}
    if layout and layout.holes then
        for _, hole in ipairs(layout.holes) do
            deliveredBeams[hole] = beams[beamKey(hole.x, hole.y, hole.entryDir)]
        end
    end

    return beams, rhoMap, deliveredBeams, converged
end

-- Exported module table
Solver.beamKey = beamKey
Solver.intensity = intensity
Solver.decayBeam = decayBeam
Solver.deepCopyBeams = deepCopyBeams
Solver.maxDelta = maxDelta
Solver.clampIntensity = clampIntensity
Solver.lerpBeams = lerpBeams

return Solver

--[[ VALIDATION CASES — run these mentally to verify correctness:

1. PRISM losslessness:
   Input: {r=1.0, g=0.5, b=0.3}
   Expected: out_R={r=1.0,g=0,b=0}, out_G={r=0,g=0.5,b=0}, out_B={r=0,g=0,b=0.3}
   Check: out_R.r + out_G.g + out_B.b = 1.0 + 0.5 + 0.3 = 1.8 = input total ✓

2. COMBINER full starvation:
   inputs: {N={r=1,g=0,b=0}, E=nil (no beam)}
   configured: {N, E} → I_N=1, I_E=0; min=0, mean=0.5; B=0
   Expected output: {r=0, g=0, b=0}

3. COMBINER balanced:
   inputs: {N={r=1,g=0,b=0}, E={r=0,g=0,b=1}}
   I_N=1, I_E=1; min=1, mean=1; B=1
   Expected output: {r=1, g=0, b=1}

4. COMBINER partial:
   inputs: {N={r=1,g=0,b=0}, E={r=0,g=0,b=0.5}}
   I_N=1, I_E=0.5; min=0.5, mean=0.75; B=0.5/0.75=0.667
   Expected output: {r=0.667, g=0, b=0.333}

5. Distance decay at 30 cells:
   Initial intensity I_0=100, k=0.15
   After 30 cells: I = 100 * e^(-0.15*30) = 100 * e^(-4.5) ≈ 100 * 0.011 = 1.1
   This is above ε=0.01, so beam survives (barely). Matches GDD "range roughly 30 cells."

6. SPLITTER with 2 outputs:
   Input: {r=1.0, g=0.5, b=0.0}
   N=2 outputs
   Each output: {r=0.5, g=0.25, b=0.0} — same ratio, half intensity
   Total output intensity = 0.75 + 0.75 = 1.5 = input intensity ✓ (before decay)
]]
