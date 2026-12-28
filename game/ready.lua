-- What is used for the first time makes the game stumble: a shape has to be worked out, a font read, and the graphics card
-- gets a shader ready when it is drawn with for the first time. So all of that is done before it is needed, one small thing in
-- a picture, while nothing happens: on a board or on the title, a moment after the last touch. If something is needed
-- sooner, it is made then.
--
-- Whoever has more to add says so when the game is loaded, each thing small (1.5 ms at most on a computer without JIT):
--   Ready.make(rank, fn)     makes something: a mesh, a picture. Between two pictures
--   Ready.use(rank, fn)      draws with something, anywhere: it has no size, so nothing of it can be seen
-- rank: Ready.WIN for what the end of a level needs, then Ready.MENU, Ready.PIECES and Ready.REST. fn has to keep what it
-- makes where it is looked for later, and make nothing that is there already.

local Ready = {}

Ready.WIN, Ready.MENU, Ready.PIECES, Ready.REST = 1, 2, 3, 4
local QUIET = 0.25                        -- seconds without anything going on before it begins
local lists, rank, at = { {}, {}, {}, {} }, 1, 0
local still, due = 0, nil                 -- for how long nothing has happened; and what the next picture is to draw

local function add(to, fn, draws) table.insert(lists[to], { fn = fn, draws = draws }) end
function Ready.make(to, fn) add(to, fn, false) end
function Ready.use(to, fn) add(to, fn, true) end

local function quiet(view)
    local l = view.level
    return not (view.touching or view.drag or view.turn or view.adjust or view.modal or view.hand or view.unveil or view.lock)
        and not (view.won and view.won.score) and not (l and l.snippet) and (view.screen == nil or view.screen == "title")
        and next(view.anims) == nil
end

-- Once in every picture. shown: is all there, or does one screen still come over the other?
function Ready.update(view, dt, shown)
    due = nil
    if not lists[rank] or love.graphics.isActive and love.graphics.isActive() == false then return end          -- done, or put away: see energy.lua
    still = shown and quiet(view) and still + dt or 0
    if still < QUIET then return end
    at = at + 1
    while lists[rank] and not lists[rank][at] do rank, at = rank + 1, 1 end
    local thing = lists[rank] and lists[rank][at]
    if not thing then return end
    if thing.draws then due = thing.fn else thing.fn() end
end

function Ready.draw()
    if not due then return end
    love.graphics.push("all")
    love.graphics.scale(0)
    due()
    love.graphics.pop()
    due = nil
end

function Ready.isDone() return lists[rank] == nil end

return Ready
