-- For every level with spare pieces, an answer that isn't ours: x, y and the piece as it is written in
-- levels.lua. The tests play them, and so does tools/play.ps1 own.
return {
    enough     = [[2,3 /   2,5 @NE   3,3 /   4,5 @E   4,7 /]],
    common     = [[6,2 @N   4,2 @ES   4,4 /   2,4 @N]],
    crossroads = [[4,3 @NW   2,3 /   4,4 \   2,7 /   5,7 \   5,3 \]],
    behind     = [[2,5 \   2,6 \   4,4 %E   5,4 \   5,6 /]],
    everything = [[1,2 /   1,3 \   2,3 \   2,4 %W   3,2 @E   3,4 @NE]],
    wash       = [[4,3 /]],
    company    = [[2,2 R>   5,5 R<   3,5 \]],
    ember      = [[4,4 +WS   4,7 /   5,3 \   6,3 \   6,4 @E]],
    evenmore   = [[2,4 /   2,6 +WN   3,4 @EW   4,4 \   4,6 +WN]],
    round      = [[5,3 /   5,5 @NW   5,8 /   6,3 +NW   6,7 +EN]],
    faster     = [[4,5 /   6,5 \   5,6 /   6,6 /   5,8 \   5,9 /]],
    toomany    = [[2,3 /   4,3 +NW   4,5 +EN   2,5 +SE]],
    five       = [[2,2 +WS   2,5 \   4,2 +NW   4,3 +WN   4,4 /   4,5 /   5,4 +EN]],
    onebeam    = [[2,4 \   3,8 +SE   4,4 %S   4,7 @N   6,4 /]],
    winner     = [[2,4 \   3,5 \   4,5 /]],
    awake      = [[2,4 +SE   2,6 \   3,4 /   3,7 \   4,7 /]],
    yours      = [[3,2 /   5,2 +NW   4,3 /   5,3 @EW   6,3 \   3,4 @NW   4,4 @E   3,5 +SE   4,5 @SW   6,5 +EN]],
}
