-- Ready-made machines to try, take apart and learn from. Each board is written the way
-- board.lua saves one. The tests check that every one of them does what its text says.

local Examples = {}

Examples.LIST = {
    { id = "strong", name = "Strong and weak",
      text = "What changes when the bolt gets another color?",
      board = "1;12,10,WALL,glass;12,14,WALL,glass;12,6,WALL,glass;3,10,SOURCE,RE;3,14,SOURCE,RE;3,6,SOURCE,RE;"
        .. "6,10,BOOSTER,WEN;6,12,SOURCE,BS;6,14,BOOSTER,WEN;6,6,BOOSTER,WEN;6,8,SOURCE,RS" },
    { id = "split", name = "Mix and split",
      text = "Together, then apart again.",
      board = "1;10,10,PRISM,WNES;10,13,WALL,glass;10,7,WALL,glass;13,10,WALL,glass;4,10,SOURCE,RE;6,10,ORB,E;"
        .. "6,12,SOURCE,BN;6,8,SOURCE,GS" },
    { id = "distance", name = "Distance",
      text = "Move one source closer. Watch the mix.",
      board = "1;1,19,SOURCE,RE;11,7,SOURCE,BW;15,3,SOURCE,BW;5,15,SOURCE,RE;7,11,SOURCE,RE;7,3,SOURCE,RE;"
        .. "7,7,SOURCE,RE;8,10,WALL,glass;8,11,ORB,N;8,14,WALL,glass;8,15,ORB,N;8,18,WALL,glass;8,19,ORB,N;"
        .. "8,2,WALL,glass;8,3,ORB,N;8,6,WALL,glass;8,7,ORB,N;9,11,SOURCE,BW;9,15,SOURCE,BW;9,19,SOURCE,BW" },
    { id = "shift", name = "Color shift",
      text = "One mix can change in two ways.",
      board = "1;12,10,WALL,glass;12,14,WALL,glass;12,6,WALL,glass;3,10,SOURCE,RE;3,14,SOURCE,RE;3,6,SOURCE,RE;"
        .. "4,10,ORB,E;4,13,SOURCE,GS;4,14,ORB,E;4,5,SOURCE,GS;4,6,ORB,E;4,9,SOURCE,GS;7,10,BOOSTER,WEN;"
        .. "7,12,SOURCE,GS;7,14,BOOSTER,WEN;7,6,BOOSTER,WEN;7,8,SOURCE,RS" },
    { id = "memory", name = "Memory",
      text = "Turn the upper source away for three seconds, then back.",
      board = "1;10,12,SOURCE,GW;4,8,SOURCE,RE;5,12,MIRROR,NE;5,8,BOOSTER,WES;6,7,WALL,glass;6,8,ORB,EN;"
        .. "8,12,ORB,WS;8,13,WALL,glass;9,12,BOOSTER,EWN,1.0000,0.0000,0.0000;9,8,MIRROR,NE" },
    { id = "rhythm", name = "Rhythm",
      text = "Each beam dims the next.",
      board = "1;10,11,SOURCE,BW;10,9,WALL,glass;5,8,SOURCE,RE;6,11,MIRROR,NE;6,8,BOOSTER,WES;7,7,WALL,glass;"
        .. "7,8,ORB,EN;8,11,ORB,WS;8,12,WALL,glass;9,11,BOOSTER,EWN;9,7,SOURCE,GS;9,8,BOOSTER,NSW;9,9,ORB,SE" },
    { id = "wheel", name = "Color wheel",
      text = "Watch the glass change color.",
      board = "1;10,11,SOURCE,BW;6,9,SOURCE,RE;7,11,MIRROR,NE;7,9,BOOSTER,WES;8,10,WALL,glass;8,11,ORB,WN;"
        .. "8,9,ORB,ES;9,10,ORB,SW;9,11,BOOSTER,EWN;9,8,SOURCE,GS;9,9,BOOSTER,NSW" },
    { id = "tempo", name = "Fast and slow",
      text = "What makes one machine slower?",
      board = "1;10,14,BOOSTER,NSW;10,17,BOOSTER,EWN;10,2,SOURCE,GS;10,3,BOOSTER,NSW;10,6,BOOSTER,EWN;"
        .. "10,9,SOURCE,GS;11,6,SOURCE,BW;15,17,SOURCE,BW;2,14,SOURCE,RE;6,3,SOURCE,RE;7,14,BOOSTER,WES;"
        .. "7,17,MIRROR,NE;7,3,BOOSTER,WES;7,6,MIRROR,NE;8,13,WALL,glass;8,14,ORB,EN;8,2,WALL,glass;8,3,ORB,EN" },
    { id = "half", name = "Half speed",
      text = "One flashes twice for every flash of the other.",
      board = "1;10,13,SOURCE,GS;10,14,ORB,SE;10,15,BOOSTER,NSW;10,18,BOOSTER,EWN;10,2,SOURCE,GS;10,3,BOOSTER,NSW;"
        .. "10,6,BOOSTER,EWN;11,18,ORB,WS;11,6,SOURCE,BW;12,18,SOURCE,BW;4,15,SOURCE,RE;5,15,ORB,ES;"
        .. "5,3,SOURCE,RE;6,15,BOOSTER,WES;6,18,MIRROR,NE;6,3,BOOSTER,WES;6,6,MIRROR,NE;7,18,ORB,WS;"
        .. "7,19,WALL,glass;7,2,SOURCE,RS;7,3,BOOSTER,WEN;8,15,ORB,E;8,2,WALL,glass;8,3,ORB,ESN;"
        .. "9,18,BOOSTER,EWS;9,19,SOURCE,BN" },
    { id = "chase", name = "Chase",
      text = "Follow the change around the circle.",
      board = "1;10,10,BOOSTER,NSW;10,11,ORB,SE;10,12,BOOSTER,EWN;10,9,SOURCE,RS;11,11,WALL,glass;11,12,SOURCE,GW;"
        .. "5,8,SOURCE,RE;6,12,MIRROR,NE;6,8,BOOSTER,WES;7,10,SOURCE,BE;7,7,WALL,glass;7,8,ORB,EN;"
        .. "7,9,WALL,glass;8,10,BOOSTER,WEN;8,7,SOURCE,GS;8,8,BOOSTER,NSW;8,9,ORB,SW;9,10,ORB,ES;"
        .. "9,11,WALL,glass;9,12,ORB,WS;9,13,WALL,glass" },
    { id = "stop", name = "Stop and go",
      text = "Turn the lowest source up, then away again.",
      board = "1;10,11,SOURCE,BW;5,8,SOURCE,RE;6,11,MIRROR,NE;6,8,BOOSTER,WES;7,11,ORB,W;7,14,SOURCE,BS;"
        .. "7,7,WALL,glass;7,8,ORB,EN;9,11,BOOSTER,EWN;9,7,SOURCE,GS;9,8,BOOSTER,NSW" },
    { id = "both", name = "Together",
      text = "Can you make the glass glow?",
      board = "1;10,13,WALL,glass;11,10,SOURCE,GW;3,10,SOURCE,GE;5,10,BOOSTER,WEN;5,13,SOURCE,BE;5,7,SOURCE,RN;"
        .. "7,10,ORB,S;7,13,BOOSTER,WEN;9,10,BOOSTER,EWN;9,7,SOURCE,RN" },
}

local byId = {}
for _, e in ipairs(Examples.LIST) do byId[e.id] = e end
function Examples.get(id) return byId[id] end

return Examples
