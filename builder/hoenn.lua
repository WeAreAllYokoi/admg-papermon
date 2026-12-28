-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Hoenn: shapes and heights from the Emerald voxel mod's builder, in Papermon's own vertex format, materials and grid, with
-- Papermon's trees, tall grass and flowers standing in it. Papermon has no shapes for Emerald's tiles itself.
local H, B, Made = require('host'), require('bake'), require('made')
local bit = require('bit')
-- Trainer Hill's mazes: the boxes by the floor they stand on, what else stands in them, and the floor without the tip of a box in the
-- block below, which the game's picture has
local NONE = {}
-- Trainer Hill's boxes, by the floor they stand on; `made.lua` builds them on it. The rest is what the voxel mod gets in place of a block.
local HILL = {
  boxes = {
    [0x23B] = {0x22B, 0x22C, 0x223, 0x224, 0x233, 0x234}, [0x273] = {0x263, 0x264, 0x25B, 0x25C, 0x26C},
    [0x29B] = {0x283, 0x284, 0x28B, 0x28C, 0x293, 0x294}, [0x2BB] = {0x2A3, 0x2A4, 0x2AB, 0x2AC, 0x2B3, 0x2B4},
    [0x2DB] = {0x2C3, 0x2C4, 0x2CB, 0x2CC, 0x2D3, 0x2D4}, [0x2FB] = {0x2E3, 0x2E4, 0x2EB, 0x2EC, 0x2F3, 0x2F4},
  },
  low = {
    {0x2A1, 0x2B0, 0x2B2, high = 4, ground = 0x2BB, floor = {0x63ADEF, 0x7BBDF7, 0x9CD6FF}},
  },
  plain = {
    [0x21B] = 0x213, [0x21C] = 0x214, [0x21D] = 0x215, [0x21F] = 0x217,
    [0x225] = 0x238, [0x226] = 0x239, [0x22D] = 0x231, [0x22E] = 0x23A, [0x235] = 0x23B, [0x248] = 0x240, [0x249] = 0x241, [0x24A] = 0x242,
    [0x24B] = 0x243, [0x25D] = 0x270, [0x25E] = 0x271, [0x265] = 0x269, [0x266] = 0x272, [0x26D] = 0x273, [0x285] = 0x298, [0x286] = 0x299,
    [0x28D] = 0x291, [0x28E] = 0x29A, [0x295] = 0x29B, [0x2A5] = 0x2B8, [0x2A6] = 0x2B9, [0x2AD] = 0x2B1, [0x2AE] = 0x2BA, [0x2B5] = 0x2BB,
    [0x2C5] = 0x2D8, [0x2C6] = 0x2D9, [0x2CD] = 0x2D1, [0x2CE] = 0x2DA, [0x2D5] = 0x2DB, [0x2E5] = 0x2F8, [0x2E6] = 0x2F9, [0x2ED] = 0x2F1,
    [0x2EE] = 0x2FA, [0x2F5] = 0x2FB,
  },
}
local BOXES = {}
for ground, boxes in pairs(HILL.boxes) do
  for _, mid in ipairs(boxes) do HILL.plain[mid], BOXES[mid] = ground, true end
end
-- Emerald draws a tree that stands against water or a bank with blocks of its own, which the voxel mod doesn't know as trees: a top
-- with a pond's edge behind it, two roots that touch, a tip over a pond or the sea, and a small one before a fence. Each here with the plain block for it.
-- The tree a secret base can be in, two blocks wide and two high, stands where a round one would. `SECRET` has its lower left
-- block, before and after a player makes a base there.
local SECRET = {[0x026] = true, [0x036] = true}
-- Islands under open sky that the game counts as indoors or underground
local ISLANDS = {EM_BIRTH_ISLAND_EXTERIOR = true, EM_FARAWAY_ISLAND_ENTRANCE = true, EM_FARAWAY_ISLAND_INTERIOR = true, EM_NAVEL_ROCK_EXTERIOR = true,
  EM_NAVEL_ROCK_TOP = true}
-- Entrances to caves in a tileset's own rock, and the wall whose colours the arch round them has
local CAVES = {general__lavaridge = {[0x25E] = 0x274}, general__fallarbor = {[0x261] = 0x265, [0x34F] = 0x269}, general__fortree = {[0x2AF] = 0x07C},
  general__sootopolis = {[0x221] = 0x2E1}}
-- The single trees in Mossdeep and on Birth Island, three blocks wide and three high: Papermon's tree again, larger. `root` has the block at
-- the middle of the foot, and how far into it the trunk stands. The other blocks get the ground the tree hides, where
-- the voxel mod doesn't put grass already.
local BIG = {
  general__mossdeep = {root = {[0x313] = .5}, [0x2F2] = 0x170, [0x2F3] = 0x170, [0x2F4] = 0x170},
  general__dewford = {root = {[0x339] = .5, [0x33D] = 0}, [0x328] = 0x170, [0x329] = 0x170, [0x32A] = 0x170, [0x330] = 0x001, [0x331] = 0x001,
    [0x332] = 0x001, [0x338] = 0x001, [0x339] = 0x001, [0x33A] = 0x001, [0x32B] = 0x001, [0x32C] = 0x001, [0x32D] = 0x001, [0x32E] = 0x1D8,
    [0x333] = 0x001, [0x334] = 0x001, [0x335] = 0x001, [0x336] = 0x1E0, [0x33B] = 0x001, [0x33C] = 0x001, [0x33D] = 0x001, [0x33E] = 0x001,
    [0x32F] = 0x1DA, [0x337] = 0x1E2, [0x33F] = 0x001, [0x340] = 0x001, [0x348] = 0x001, [0x350] = 0x001},
}
local TREES = {[0x01E] = 0x1D6, [0x01F] = 0x1D7, [0x026] = 0x1E6, [0x027] = 0x1E7, [0x036] = 0x1E6, [0x037] = 0x1E7,
  [0x040] = 0x00F, [0x1FC] = 0x1D4, [0x1FD] = 0x1D5, [0x1F3] = 0x1E6, [0x1F2] = 0x1E7, [0x1FE] = 0x0A1, [0x1FF] = 0x0A1, [0x1F6] = 0x170, [0x1F7] = 0x170}
-- Plain water below Route 120's north bridge, and the cliff that the back of the Weather Institute's roof is painted on
local FORTREE = {[0x2F4] = 0x0A1, [0x2AE] = 0x07C, [0x2D9] = 0x07C, [0x2DA] = 0x07C, [0x2A0] = 0x07C, [0x2A1] = 0x07C,
  [0x2A2] = 0x07C, [0x2A4] = 0x07C, [0x2A5] = 0x07C}
-- The rooms of Pokémon Centers, Marts and some houses have their corners cut off, with the slanted wall painted on their corner blocks.
-- Those blocks get the plain wall and floor here, and `CORNERS` puts a wall across the corner. A potted plant's tips aren't painted on the
-- wall behind it either: the plant stands there itself.
local CENTER = {[0x208] = 0x20B, [0x20F] = 0x20B, [0x210] = 0x213, [0x217] = 0x213, [0x218] = 0x2C3, [0x21F] = 0x2C3, [0x262] = 0x2C3,
  [0x228] = 0x202, [0x237] = 0x202, [0x273] = 0x274, [0x275] = 0x274, [0x2B7] = 0x274, [0x2D8] = 0x274}
local MART = {[0x210] = 0x212, [0x215] = 0x212, [0x218] = 0x21A, [0x21D] = 0x21A, [0x220] = 0x20A, [0x214] = 0x20A, [0x21C] = 0x201}
-- Pacifidlog's houses, then Fortree's
local HOUSE = {[0x390] = 0x391, [0x392] = 0x391, [0x398] = 0x399, [0x39A] = 0x399, [0x3A0] = 0x3A1, [0x3A2] = 0x3A1, [0x3E6] = 0x3A3, [0x3E7] = 0x3A3,
  [0x3C8] = 0x3C9, [0x3CA] = 0x3C9, [0x3D0] = 0x3D1, [0x3D2] = 0x3D1, [0x3D8] = 0x3D9, [0x3DA] = 0x3D9, [0x3ED] = 0x3D9, [0x3EF] = 0x3D9,
  [0x3CC] = 0x3D9, [0x3CD] = 0x3D9}
-- Jagged Pass has the small tree on its own red ground, which the voxel mod has no shape for: Papermon's tree stands there
local PINES = {[0x2DE] = 0x271, [0x2DF] = 0x271, [0x2D8] = 0x271, [0x2D9] = 0x271, [0x2E2] = 0x271, [0x2E3] = 0x271,
  -- The same tree under ash: its middle, its foot and its tip, on the ground or before a cliff
  [0x2C0] = 0x271, [0x2C1] = 0x271, [0x2C2] = 0x271, [0x2C3] = 0x271, [0x2CE] = 0x274, [0x2CF] = 0x274, [0x2C8] = 0x271, [0x2C9] = 0x271,
  [0x2CA] = 0x271, [0x2CB] = 0x271, [0x2B6] = 0x271, [0x2B7] = 0x271, [0x2BE] = 0x271, [0x2BF] = 0x271, [0x2D0] = 0x271, [0x2D1] = 0x271,
  [0x2D2] = 0x274, [0x2D3] = 0x274, [0x2D4] = 0x274, [0x2D5] = 0x274}
-- Team Aqua's Wailmer in the bay at Lilycove, which the game puts in while they block the way: the upper left block of each
local WAILMER = {[0x290] = true, [0x298] = true}
-- What the voxel mod leaves in the air: a cliff's corner on Route 114, from the block at {column, row}
local LOOSE = {MAP_ROUTE114 = {{0x23A, 13, 36}}}
local ROOMS = {building__pokemon_center = CENTER, building__shop = MART, building__generic_building = HOUSE}
-- The blocks that mean a cut corner: back left, back right, front left, front right
local CORNERS = {building__pokemon_center = {0x208, 0x20F, 0x228, 0x237}, building__shop = {0x210, 0x215, 0x214, 0x21C}}
local HOUSE_CORNERS = {{0x390, 0x392, 0x3E6, 0x3E7}, {0x3C8, 0x3CA, 0x3CC, 0x3CD}}
-- Emerald's leafy potted plant looks the same in every room, and it's Papermon's own model here, in Emerald's colours. The voxel mod's
-- recipes for it, by the start of their names; each says which two blocks it's drawn on. Three more reach up onto a wall.
local PALMS = {'center', 'lavapc', 'mart', 'store', 'safari', 'frontier', 'lounge', 'lounge_centre', 'gate_palm', 'gamecorner', 'dome', 'factory', 'fanclub'}
local function isPalm(name)
  for _, room in ipairs(PALMS) do if (name .. '_'):find('^em_' .. room .. '_plant_') then return true end end
  return false
end
local WALL_PALMS = {building__pokemon_center = {{0x209, 0x211, 0x219}, {0x2B0, 0x2B8, 0x2C0}, {0x2B2, 0x2BA, 0x2C2}}}
-- Furniture that the voxel mod paints on a house's back wall, with its feet flat on the floor, by the blocks its feet are on
local FEET = {
  building__generic_building = {0x240, 0x270, 0x271, 0x272, 0x273, 0x274, 0x275, 0x27E, 0x27F, 0x288, 0x289, 0x28A, 0x2A8, 0x2A9, 0x2AA, 0x2AB, 0x2AC, 0x2AD, 0x2B5, 0x2B6, 0x2B7,
    0x2C0, 0x2C1, 0x2C2, 0x2C3, 0x2C4, 0x2CE, 0x2CF, 0x2D5, 0x2D8, 0x2D9, 0x336, 0x350, 0x351, 0x352, 0x353, 0x35E, 0x35F, 0x376, 0x377, 0x388, 0x389, 0x38A,
    0x39B, 0x3A7, 0x3B0, 0x3B1, 0x3C0, 0x3C1, 0x3C2, 0x3C3, 0x3C4, 0x3C5, 0x3D3, 0x3E8, 0x3EB, 0x3EC},
  building__mystery_events_house = {0x224, 0x225, 0x22D, 0x237},
  building__oceanic_museum = {0x218, 0x219},
  building__lab = {0x298, 0x299},
  building__pokemon_school = {0x218, 0x219, 0x21A, 0x230, 0x231, 0x232, 0x233},
}
-- Where a piece's picture starts, how far down its feet reach and how many rows are its top, for those the wall's picture can't tell: the
-- school's pillars, its windows, which are set back from them, and the cupboards under its board
local SHAPED = {building__generic_building = {[0x2B6] = {11, 7, 5, {0x316, 0x2AE}}, [0x2B7] = {11, 7, 5, {0x317, 0x2AF}}}, building__pokemon_school = {[0x218] = {8, 11, 11}, [0x219] = {8, 5, 5}, [0x21A] = {8, 5, 5}, [0x230] = {32, 15, 5}, [0x231] = {32, 15, 5},
  [0x232] = {32, 15, 5}, [0x233] = {32, 15, 5}}}
-- Chairs that are Papermon's own model here: the blocks of those with their back on the left, on the right and at the back, their cushion's
-- colour and the shine on their legs'
local CHAIRS = {
  building__generic_building = {left = {0x22B, 0x2E1, 0x2DD, 0x345}, right = {0x22C, 0x2E2, 0x2DE, 0x344}, pad = '0xF78C63', leg = '0x8C8C94'},
  building__mystery_events_house = {left = {0x210}, right = {0x211}, pad = '0xF78C63', leg = '0x8C8C94'},
  building__lab = {left = {0x249, 0x25E, 0x257}, right = {0x241, 0x256}, back = {0x239}, pad = '0x8CE673', leg = '0x52B542'},
}
-- Floors under furniture that stands on a rug, by the furniture's blocks
local RUG = {[0x2E1] = 0x23E, [0x2E2] = 0x23E, [0x23A] = 0x23E, [0x331] = 0x23E, [0x32F] = 0x23E, [0x384] = 0x23E, [0x3B6] = 0x23E, [0x3FD] = 0x23E}
-- The rugs in the players' houses have no block without furniture or an edge: they get the colour of one pixel, in the middle of a block
local INK = {}
for _, mid in ipairs({0x219, 0x21A, 0x21B, 0x21C, 0x221, 0x222, 0x223, 0x224}) do INK[mid] = 0x218 end
for _, mid in ipairs({0x2B9, 0x2BA, 0x2C0, 0x2C1, 0x2C2, 0x2C3}) do INK[mid] = 0x2A3 end
-- Round bushes, and the front edge of long grass, that the voxel mod leaves flat or out
local ROUND = {general__slateport = {0x243}, general__battle_frontier_outside_east = {0x202, 0x203}, general__battle_frontier_outside_west = {0x202, 0x203},
  general__ever_grande = {0x220, 0x23B, 0x23F}}
-- Rocks in the sea two blocks wide and two high, by their top left block
local ROCKS = {[0x15E] = {0x15E, 0x15F, 0x17A, 0x17C}, [0x348] = {0x348, 0x349, 0x350, 0x351}, [0x338] = {0x338, 0x33A, 0x348, 0x34A},
  [0x33B] = {0x33B, 0x33D, 0x17D, 0x17E}}
-- Lava's blocks
local LAVA = {[0x2BD] = true, [0x332] = true, [0x333] = true, [0x334] = true}
-- The blocks with the Cycling Road's edge or its shadow that one can walk or surf on. The voxel mod counts them as the road, `ROAD_HIGH`
-- blocks up, and draws them on the ground.
local ROADSIDE, ROAD_HIGH = {}, 3
for _, mid in ipairs({0x2EF, 0x2F8, 0x2FC, 0x306, 0x307, 0x309, 0x30A, 0x32C, 0x32D, 0x334, 0x336, 0x337, 0x35D, 0x35E, 0x35F, 0x36E, 0x3AA, 0x3AB}) do
  ROADSIDE[mid] = true
end
-- The blocks with the railings of the Cycling Road's stairs, and the grass under them
local STAIR_SIDES = {[0x33C] = 0x001, [0x33F] = 0x001, [0x364] = 0x001, [0x369] = 0x001, [0x36A] = 0x001, [0x37B] = 0x001}
-- What the ground is made of
local GROUND = {flat = true, cliff = true, flowers = true, water = true, caveWall = true}
-- The block with nothing but the side of a cliff, where it isn't the common brown one
local CLIFF = {general__cave = 0x219, general__fallarbor = 0x264, general__lavaridge = 0x274, general__meteor_falls = 0x231, general__mirage_tower = 0x219,
  general__mossdeep = 0x2B9, general__rusturf_tunnel = 0x219, general__sootopolis = 0x2E1, general__underwater = 0x21E}
-- What a rock can be to the voxel mod, which takes one in the sea for water
local ROCKY = {cliff = true, caveWall = true, rock = true, water = true}
-- The blocks of Seafloor Cavern's cliffs and of the ground on top of them
local function SEAFLOOR(mid)
  return mid >= 0x2E5 and mid <= 0x2FF or mid >= 0x302 and mid <= 0x307 or mid == 0x30A or mid == 0x30B or mid == 0x30E or mid >= 0x312 and mid <= 0x316
end
-- The sides of a rock in the sea, which it takes for flat ground where two rocks meet
local COAST = {[0x17A] = true, [0x17B] = true, [0x17C] = true, [0x182] = true, [0x184] = true}
-- The game's own mark for a puddle
local PUDDLE = 0x16
-- The north edge of a shoal, and two of its corners: half sea, half wet sand. The voxel mod takes them for ground, and the other edges for water.
-- The second three lie in the current of Routes 132 to 134.
local SHOAL, CURRENT = {[0x1AE] = true, [0x19B] = true, [0x19C] = true}, {[0x246] = true, [0x23E] = true, [0x23F] = true}
local function shoal(c) return SHOAL[c.mid] and c.pair:sub(1, 9) == 'general__' or CURRENT[c.mid] and c.pair == 'general__pacifidlog' end
local function shallow(c) return c.behavior == PUDDLE or shoal(c) end
-- The sea, and the sea under a bridge, by the game's own marks
local SEA = {[0x15] = true, [0x70] = true}
-- The blocks with a rock in the water
local WET = {[0x150] = true, [0x151] = true, [0x158] = true, [0x159] = true, [0x15A] = true, [0x15B] = true, [0x164] = true, [0x165] = true, [0x16C] = true, [0x16D] = true}
-- The round bush, whose crown is a ball
local BUSHES = {generic = true, soot = true, rust = true, trick = true, mev = true}
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local P = {ROUND = 1.25}
-- What can be walked on or surfed, among the engine's codes: ground, grass, water, cave floor, doors and other ways out
local OPEN = {[0] = true, [0x18] = true, [0x29] = true, [0x2B] = true, [0x71] = true, [0x72] = true}

-- The voxel mod keeps things from the maps it built before, and the shapes of some fences and market goods then depended on which maps
-- those were. Every map gets it freshly started; only the read files are kept.
local LOADED, TEXTS = {}, {}
-- The voxel mod's files run in a world of their own: its engine stand-ins and Papermon's have the same names
local function voxels(folder)
  local E = setmetatable({}, {__index = _G})
  E._G = E
  E.love = setmetatable({}, {__index = love})
  E.load = function(text, name)
    local kept, f, e = LOADED[name], nil, nil
    if kept and kept.text == text then f = kept.code else f, e = loadstring(text, name) end
    if not f then return nil, e end
    if name then LOADED[name] = {text = text, code = f} end
    return setfenv(f, E)
  end
  E.loadstring = E.load
  -- Lua goes through a table in an order of its own each time it runs, and the voxel mod's shapes for a few fences and ledges depend on
  -- which cell comes first. Its files get the same order every time, so that every setup builds the same maps.
  E.pairs = function(t)
    local keys, n = {}, 0
    for k in next, t do
      local kind = type(k)
      if kind ~= 'string' and kind ~= 'number' then return next, t, nil end
      n = n + 1
      keys[n] = k
    end
    table.sort(keys, function(x, y)
      local a, b = type(x), type(y)
      if a ~= b then return a < b end
      return x < y
    end)
    local i = 0
    return function()
      while i < n do
        i = i + 1
        local v = t[keys[i]]
        if v ~= nil then return keys[i], v end
      end
    end, t, nil
  end
  local HOST = {}
  local function swap(t, from, to)
    local a, b = t:find(from, 1, true)
    assert(a, 'the voxel mod has changed: ' .. from)
    return t:sub(1, a - 1) .. to .. t:sub(b + 1)
  end
  -- A building's faces are ten numbers each, the eighth and ninth being the place in its picture that each has its colour from. Those from
  -- the places `from` in the picture's top row get theirs from x, y.
  local function repaint(t, from, x, y)
    local head, body, tail = t:match('^(.-quads={)(.-)(}.*)$')
    local v, n = {}, 0
    for number in body:gmatch('[^,%s]+') do v[#v + 1] = number end
    for i = 1, #v, 10 do
      for _, at in ipairs(from) do
        if tonumber(v[i + 7]) == at and tonumber(v[i + 8]) == 0 then v[i + 7], v[i + 8], n = tostring(x), tostring(y), n + 1 break end
      end
    end
    assert(#v % 10 == 0 and n > 0, "the voxel mod has changed: a building's corners")
    return head .. table.concat(v, ',') .. tail
  end
  -- What's changed in the text of its files as they're loaded
  local EXPOSE = {
  -- A building's own model is looked for where the building stands, but on its own map only in the one place. A mod can have moved it.
  ['lib/BuildingVoxels.lua'] = function(text)
    return swap(text, [[  elseif m and m.map==mapId and matches(0,0) then
   place(0,0)
]], [[  elseif m and m.map==mapId and matches(0,0) then
   place(0,0)
  elseif m and m.map==mapId and anchor[1] and CHANGED(mapId) then
   local a=anchor[1]
   for _,c in pairs(cells)do
    if c.mid==a[3] and not c.bldModel and matches(c.cx-a[1],c.cy-a[2]) then place(c.cx-a[1],c.cy-a[2]) end
   end
]])
  end,
  -- The railing beside the white house at the top of Sootopolis: rock with a railing on it like the others, no house
  ['lib/Gen3Parapet.lua'] = function(text)
    return swap(text, ' -- the gate frame round the cave door', ' [0x255]={posts={{1,7,2,16,1,7}}},[0x25F]={posts={{1,7,0,16,1,7}}},[0x25C]={bars={{0,7}},posts={{1,7,0,2,1,7}},capR=true},\n -- the gate frame round the cave door')
  end,
  ['lib/Gen3Scene.lua'] = function(text)
    -- Past the edge of an island the sea or the wood goes on, as on a route. Past Navel Rock's top there's only sky.
    text = swap(text, '  if isVoid and Pairs.outdoor(def) then', '  local open=Pairs.outdoor(def) or V.islands[def.id] and def.id~="EM_NAVEL_ROCK_TOP"\n  if isVoid and open then')
    text = swap(text, '  if mid and pair and not (isVoid and not Pairs.outdoor(def)) then', '  if mid and pair and not (isVoid and not open) then')
    -- The labs' walls wear one of FireRed's blocks there. Emerald's have their own, some with notes pinned up.
    local a, b, c
    text, a = text:gsub('local uv=uvFor%(c%.ts,0x69%)', 'local uv,foot=LAB(c.mid);uv,foot=uv and uvFor(c.ts,uv),foot and uvFor(c.ts,foot)')
    text, b = text:gsub('local u,t=%(uv%[1%]%[1%]%+uv%[2%]%[1%]%)%*%.5,uv%[1%]%[2%]%+%(uv%[3%]%[2%]%-uv%[1%]%[2%]%)%*%.8\n', '\n')
    text, c = text:gsub('swatch%(c%.ts,u,t%)%)\n  end\n end end', 'foot)\n  end\n end end')
    assert(a == 1 and b == 1 and c == 1, "the voxel mod has changed: the labs' walls")
    -- The Safari Zone's long house has a wing on the next map, which its model leaves out: a roof five blocks wide that runs south to the
    -- map's edge. Here the wing is plain ground, and `hoenn` builds it below.
    text = swap(text, ' local bldModels=BuildingModels.prepare(cells,def,regions)', [[
 do
  local function at(x,y)local c=cells[x..':'..y];return c and (c.pair or c.ts and c.ts.pair)=='general__lilycove' and c.mid end
  local function row(x,y)return at(x,y)==0x330 and at(x+1,y)==0x331 and at(x+2,y)==0x331 and at(x+3,y)==0x331 and at(x+4,y)==0x332 end
  local found={}
  for _,c in pairs(cells)do
   local x,y=c.cx,c.cy
   if row(x,y) and not row(x,y-1) and at(x-1,y-1)==0x339 and at(x+4,y-1)==0x332 then
    local last=y
    while row(x,last+1)do last=last+1 end
    local west=x-1
    while at(west-1,y-2)==0x331 do west=west-1 end
    if at(west-1,y-2)==0x330 then found[#found+1]={west=west-1,x=x,first=y,last=last} end
   end
  end
  table.sort(found,function(a,b)return a.x<b.x or a.x==b.x and a.first<b.first end)
  for _,w in ipairs(found)do
   for y=w.first-3,w.last do for x=y<w.first+2 and w.x-1 or w.x,w.x+4 do
    local c=cells[x..':'..y]
    if c then c.mid=0x001;c.shape={kind='flat',reviewedSurface=true,groundMid=0x001} end
   end end
  end
  cache.wings=found
 end
 local bldModels=BuildingModels.prepare(cells,def,regions)
 -- The cliff behind the Weather Institute isn't part of it. The voxel mod laid flat ground there, far below the ground
 -- beside it, and took some of the painted roof for rock, which stood on the ground behind the building.
 for _,b in ipairs(bldModels)do if b.name=='weather_institute' then
  local flat
  for _,c in ipairs(b.claimed)do if c.shape and c.shape.kind=='flat' then flat=c.shape;break end end
  for n=#b.claimed,1,-1 do
   local c=b.claimed[n]
   if c.mid==0x07C or c.mid==0x091 then c.bldModel,c.civic=nil,nil;table.remove(b.claimed,n)
   elseif flat and c.shape and c.shape.kind=='cliff' then c.shape=flat end
  end
 end end]])
    -- The blocks a map draws its own way are drawn that way from the maps beside it too, but for those with a fixed height
    text = swap(text, "       if type(o)=='table' and o.kind=='lathe' and o.lathe", [[
       local way=o
       if type(way)=='function' then way=way(lx,ly,collision) end
       if not way and rs and rs.at then way=rs.at(lx,ly,mid,collision) end
       if type(way)=='table' and way.kind~='lathe' and not way.level and ((collision or 0)~=0 or way.kind~='extrude' and (way.kind~='obwall' or way.walkOk)) then
        c.shape=way;c.noFurniture=way.noFurniture end
       if type(o)=='table' and o.kind=='lathe' and o.lathe]])
    -- Fortree's tree houses, bridges and treetops are built the same where the town is seen from the routes beside it, whose heights differ
    for _, change in ipairs({
      -- The trees stand on the town's own ground, not on the lowest the wood reaches
      {"    for _,a in ipairs(group)do\n     if def.id=='EM_ROUTE119' then", [[
    local lowTown
    if not fortreeMap then for _,a in ipairs(group)do if a.homeMap=='EM_FORTREE_CITY' then
     for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
      local n=cells[(a.cx+d[1])..':'..(a.cy+d[2])]
      if n and n.homeMap==a.homeMap and not (n.shape and n.shape.canopy) and n.base and ((n.collision or 0)==0 or a.shape.fortree and not n.bldModel) then
       lowTown=math.min(lowTown or n.base,n.base) end
     end
    end end end
    for _,a in ipairs(group)do
     if lowTown and a.homeMap=='EM_FORTREE_CITY' then a.canopyBottom=lowTown
     elseif (a.homeMap or def.id)=='EM_ROUTE119' then]]},
      {"   local fv2=FORTREE_V2 and def and def.id=='EM_FORTREE_CITY'\n   local treeY", "   local fv2=FORTREE_V2 and def and (c.homeMap or def.id)=='EM_FORTREE_CITY'\n   local treeY"},
      {"if CANOPY_TREES and (def.id=='EM_ROUTE119' or fv2 or (not shape.fortree and (def and def.id)~='EM_FORTREE_CITY' and",
        "if CANOPY_TREES and ((c.homeMap or def.id)=='EM_ROUTE119' or fv2 or (not shape.fortree and"},
      {"local outside=fv2 and (not (c.cx>=0", "local outside=fv2 and (not (c.homeMap=='EM_FORTREE_CITY' or c.cx>=0"},
      {"   local fv2=FORTREE_V2 and def and def.id=='EM_FORTREE_CITY'\n   local fortreeOutside=fv2 and not (c.cx>=0", "   local fv2=FORTREE_V2 and def and (c.homeMap or def.id)=='EM_FORTREE_CITY'\n   local fortreeOutside=fv2 and not (c.homeMap=='EM_FORTREE_CITY' or c.cx>=0"},
      {"(fortreeOutside and 0 or -(c.base or 0))", "(fortreeOutside and 0 or (c.homeMap=='EM_FORTREE_CITY' and c.joinHeight or 0)-(c.base or 0))"},
      {"(fv2 and not fortreeOutside) and 0 or (c.base or 0)", "(fv2 and not fortreeOutside) and (c.homeMap=='EM_FORTREE_CITY' and c.joinHeight or 0) or (c.base or 0)"},
      -- A wood has a tree on every second square of a row. Each map counts its own, so that a map beside it has them in the same places.
      {"local k=0;while can(-k-1,0) and k<512 do k=k+1 end", "local k,two,crowded=WOOD_ROW(cells,c,can)"},
      {"if rowHere and k%2==0 then bigX=can(1,0) and 16 or 8 end", "if rowHere and k%2==0 and not crowded then bigX=two and 16 or 8 end"},
      {"local drop=FORTREE_V2 and def and def.id=='EM_FORTREE_CITY' and", "local drop=FORTREE_V2 and def and (def.id=='EM_FORTREE_CITY' or c.homeMap=='EM_FORTREE_CITY') and"},
      {"if FORTREE_V2 and def and def.id=='EM_FORTREE_CITY' and not c.stageHidden", "if FORTREE_V2 and def and (def.id=='EM_FORTREE_CITY' or c.homeMap=='EM_FORTREE_CITY') and not c.stageHidden"},
      {"local ftree=FORTREE_V2 and def and def.id=='EM_FORTREE_CITY' and", "local ftree=FORTREE_V2 and def and (def.id=='EM_FORTREE_CITY' or c.homeMap=='EM_FORTREE_CITY') and"},
      {"if FORTREE_V2 and def and def.id=='EM_FORTREE_CITY' and n.shape.kind=='tree' and shape.kind~='tree' and n.cx>=0 and n.cy>=0\n      and n.cx<def.midLayout.width and n.cy<def.midLayout.height then",
        "if FORTREE_V2 and def and n.homeMap=='EM_FORTREE_CITY' and n.shape.kind=='tree' and shape.kind~='tree' then"},
      {"then low=n.canopyBottom or 0 end", "then low=n.canopyBottom or n.joinHeight or 0 end"},
      {"(FORTREE_V2 and def and def.id=='EM_FORTREE_CITY' and V.require('Gen3Fortree').bridgeDrop(c))", "(FORTREE_V2 and def and (def.id=='EM_FORTREE_CITY' or c.homeMap=='EM_FORTREE_CITY') and V.require('Gen3Fortree').bridgeDrop(c))"},
    }) do text = swap(text, change[1], change[2]) end
    -- A tree beside a slope, a ledge or another map stands no higher than its own ground
    text, a = text:gsub('else a%.canopyBottom=near%[a%] or low end', 'else a.canopyBottom=math.min(near[a] or low or 0,a.base or 0) end')
    assert(a == 1, 'the voxel mod has changed: the ground under trees')
    -- Higher ground seen from behind keeps the line the game draws along its edge, which says why it covers what stands behind it
    text, a = text:gsub('sh%.groundMid=0x001;c%.shape=sh', 'sh.groundMid=0x002;c.shape=sh')
    assert(a == 1, 'the voxel mod has changed: the edges of higher ground')
    -- A boulder right behind such an edge stands nearly as high as it, so that all of it shows, as the game draws it. Its foot,
    -- out of sight, stays on the ground.
    text = swap(text, "V.require('Gen3Cave').rock(c,function(v,t,shade,anchor)", "local edge=cells[c.cx..':'..(c.cy+1)]\n"
      .. "   local up=edge and edge.mid==0x002 and edge.primary=='general' and (edge.base or 0)-(c.base or 0)-3 or 0\n"
      .. "   V.require('Gen3Cave').rock(c,function(v,t,shade,anchor)if up>5 then for _,p in ipairs(v)do if p[2]>0 then p[2]=p[2]+up end end end ")
    -- The Battle Frontier's flowers are a layer of their own, which it leaves on the lowest ground
    text = swap(text, 'local starts={#b.v,#b.rv,#b.pv,#b.wv,#leaf}', 'local starts={#b.v,#b.rv,#b.pv,#b.wv,#leaf,#b.cv}')
    text = swap(text, '  if walkCanopy then local cs=#b.cv;', '  Elevation.lift(b.cv,starts[6],base,setBack)\n  if walkCanopy then local cs=#b.cv;')
    -- The doorway in the Fossil Maniac's Tunnel is cliff like the block beside it, with Papermon's arch in front of it. The map has no
    -- heights, because the game counts it as a house, so `MOUTH` doesn't reach it.
    text = swap(text, " if V.require('Gen3Rock').CAVES[def.id or ''] then\n", " for _,c in pairs(cells)do if c.pair=='general__fallarbor' and (c.mid==0x34F or c.mid==0x347) then\n"
      .. "  local n=cells[(c.cx-1)..':'..c.cy];if n and n.shape and n.shape.kind=='cliff' then c.mid,c.collision,c.shape=0x269,7,setmetatable({},{__index=n.shape}) end end end\n"
      .. " if V.require('Gen3Rock').CAVES[def.id or ''] then\n")
    -- The heights it sets for a ship's decks, a roof and the Battle Pyramid are written over again by the ones from before
    -- The Trick House's fourth puzzle and Trainer Hill's mazes have one level floor, whose low walls it takes for the edges of higher ground
    text, a = text:gsub("\n V%.require%('Gen3Blocks'%)%.restoreHeights%(cells%)\n", "\n if def and (def.id=='EM_ROUTE110_TRICK_HOUSE_PUZZLE4' or def.id:find('^EM_TRAINER_HILL_[1-4]F$')) then\n"
      .. "  cache.floorRegions=nil for _,c in pairs(cells)do c.base=0;c.floorHigh=nil;c.slope=nil;if c.floor then c.floor.height=0;c.floor.slope=nil end;if c.prop then c.prop.groundHeight=0 end end\n"
      .. " elseif not (def and Decks.MAPS[def.id]) then V.require('Gen3Blocks').restoreHeights(cells) end\n"
      -- One block of this square's floor has elevation 0, and the voxel mod took it for a slope down to the corner behind it
      .. " if def and def.id=='EM_BATTLE_PYRAMID_SQUARE08' then for _,c in pairs(cells)do if c.mid==0x28D then\n"
      .. "  c.base=16;c.floorHigh=nil;c.slope=nil;local f=c.floor;if f then f.height=16;f.slope=nil;f.low=nil;f.high=nil end end end end\n")
    assert(a == 1, 'the voxel mod has changed: the decks')
    return text
  end,
    -- A house on the next map stands as high as the ground there is drawn, where the two maps count their heights from different places
    ['lib/BuildingModels.lua'] = function(t)
      t = swap(t, '   local off = 0\n', '   local join = bld.claimed[1].joinHeight or 0\n   local off = join\n')
      -- The cell a house says it stands on moves with it to the maps beside its own. Other houses of the same kind stand on their own ground.
      t = swap(t, '   local so = bld.voxels.standOn\n', '   local so, one = bld.voxels.standOn, bld.claimed[1]\n'
        .. '   if one.homeX and (one.homeMap ~= bld.voxels.map or one.homeX - one.cx ~= bld.voxels.x0 - bld.cx or one.homeY - one.cy ~= bld.voxels.y0 - bld.cy) then so = nil end\n')
      t = swap(t, "cells[so[1] .. ':' .. so[2]]", "cells[(so[1] + bld.cx - bld.voxels.x0) .. ':' .. (so[2] + bld.cy - bld.voxels.y0)]")
      return swap(t, 'best, off = sc.floor.height, 0 end', 'best, off = sc.floor.height, join end')
    end,
    -- A box can wear another block's picture, and a block can name the colours of its own floor (Trainer Hill, below)
    ['lib/Gen3ObliqueWall.lua'] = function(t)
      t = swap(t, 'local s=ts.midToSlot[c.mid];if not s or not ts.imageData', 'local s=ts.midToSlot[c.shape.as or c.mid];if not s or not ts.imageData')
      t = swap(t, 'local t=n and uvFor(n.ts,n.mid)', 'local t=n and uvFor(n.ts,n.shape and n.shape.as or n.mid)')
      return swap(t, '   if pal then\n    local c=cells', "   local own=cells[key(math.floor(X/16),math.floor(Y/16))].shape.floor\n"
        .. "   if own then return not own[math.floor(r*255+.5)*65536+math.floor(g*255+.5)*256+math.floor(b*255+.5)] end\n   if pal then\n    local c=cells")
    end,
    -- The room builder keeps its wallpaper to itself
    ['lib/InteriorDiorama.lua'] = function(t)
      -- A side wall starts an eighth of a pixel early, so past an empty corner its last step was a wall that thin, with both of its posts
      t = swap(t, "     if open and not l then l=a elseif not open and l then run(l,math.min(a,finish));l=nil end",
        "     if open and not l then if a<finish-.5 then l=a end elseif not open and l then run(l,math.min(a,finish));l=nil end")
      return (t:gsub('return M%s*$', 'M.wallpaper=texture\nreturn M\n'))
    end,
    -- It makes a ball, such as the two on a Pokémon Center's counter, of bars that run from front to back, which draw each pixel of
    -- the picture out into a stripe. Here it's a round one that wears the picture on the side the camera sees.
    ['lib/Gen3Furniture.lua'] = function(t) return swap(t, 'Pixel.append(p,x,z,pixel,colours,source,box,sample)', 'Pixel.append(p,x,z,pixel,colours,source,box,sample,emit)') end,
    ['lib/Gen3PixelFurniture.lua'] = function(t)
      -- The game animates the lightning in Mauville's gym, so it is a picture on the floor and no shape cut from one moment of it
      local bolts
      t, bolts = t:gsub("add%('em_mauville_lightning'.-{lift=0,maxH=5}%)", '')
      assert(bolts == 1, 'the voxel mod has changed: em_mauville_lightning')
      t = swap(t, 'function M.append(p,x,z,pixel,colours,source,box,sample)', 'function M.append(p,x,z,pixel,colours,source,box,sample,emit)')
      t = swap(t, '\n local r=p.recipe\n', '\n local r=p.recipe\n if PALM(r.name) or CHAIR(r) then return end\n DARK=function(x,y) local r,g,b=pixel(x,y) return r*.3+g*.59+b*.11<.4 end\n')
      t = swap(t, 'for _,part in ipairs(r.parts)do\n', 'for n,part in ipairs(r.parts)do\n  part=CROWN(r,n) or part\n')
      -- The voxel mod makes its furniture taller than it's drawn by repeating one row of its front, which smears books and drawers
      t = swap(t, 'M.LIFT=.6', 'M.LIFT=0')
      -- The furniture's own dark outline is often one of the floor's colours too. It's the floor's only where the floor has it.
      t = swap(t, 'not floor[key(cr,cg,cb)])', '(not floor[key(cr,cg,cb)] or LINE(p,px,py,cr,cg,cb)))')
      -- A box ends where its top does in the picture, not further back
      t = swap(t, " local mat=material(front+1,front+h,math.floor((x0+x1)/2),math.min(front+1,D-1))\n   local zback=part[7] and z+part[7] or zb",
        " local mat=material(front+1,front+h,math.floor((x0+x1)/2),math.min(front+1,D-1))\n   local zback=part[7] and (part[16] and z+part[7] or math.max(z+part[7],zb)) or zb")
      -- Behind its top's picture a box goes on in the top's colour, not its front's
      t = swap(t, ' box(x+x0,0,zback,x+x1,H,zf,mat)\n', ' box(x+x0,0,zback,x+x1,H,zf,mat)\n   BEHIND(emit,sample,is,x,z,x0,x1,first,front,h,H+(part[11] or 0),zback+(part[11] or 0),part[11] or 0)\n')
      t = swap(t, " keepMode=part[9] and true or false\n", " keepMode=part[9] and true or false\n  if solid~=nil then x0,x1,front,h=REACH(is,part,x0,x1,front,h,W,D) end\n")
      return swap(t, 'local zc=z+cyp\n', 'local zc=z+cyp\n   BALL(emit,sample,is,x,z,B,R,cxp,cyp,(r.name:find("center_desk",1,true) or r.name:find("league",1,true)),part[15]) goto nextpart\n')
    end,
    -- The counters: each ball is 12 pixels wide, and the wall seen over the keyboard isn't part of the laptop
    -- A straw mat floor's edge is drawn as a low step. The voxel mod lifts the whole room by it, which leaves the doormat in a hole and
    -- everything half a block from where the game has it.
    ['lib/Gen3Elevation.lua'] = function(t)
      t = swap(t, 'c.floor=floor;c.base=', 'c.floor=floor;c.joinHeight=r.floorOffset;c.homeMap=r.def.id;c.homeX=c.cx-r.x;c.homeY=c.cy-r.y;c.base=')
      -- Its height maps are of Emerald's own maps. A hack's map of another size gets its heights from its blocks, as maps without one do.
      t = swap(t, "if drawn and drawn.cells then\n  assert(l.width>=drawn.w and l.width<=drawn.w+1 and l.height>=drawn.h and l.height<=drawn.h+1,'Height-map dimensions disagree with '..def.id)\n",
        'if drawn and drawn.cells and l.width>=drawn.w and l.width<=drawn.w+1 and l.height>=drawn.h and l.height<=drawn.h+1 then\n')
      t = swap(t, 'local raised=M.RAISED[def.id]\n', 'local raised\n')
      -- The way up to the Battle Arena and the floor under its machine are as high as the rest of that floor
      t = swap(t, 'steps={},\n mids={[0x201]=true,', 'steps={},\n mids={[0x2A2]=true,[0x280]=true,[0x201]=true,')
      -- The machine itself stands on the lower floor
      t = swap(t, 'local d=def and M.DAIS[def.id];if not d then return end\n if d.low then', 'local d=def and M.DAIS[def.id];if not d then return end\n'
        .. ' if def.id=="EM_BATTLE_FRONTIER_BATTLE_ARENA_LOBBY" then for _,c in pairs(cells)do if c.mid==0x280 and c.prop then c.prop.groundHeight=0 end end end\n if d.low then')
      -- Lavaridge's gym has ledges of a few pixels between walls that are drawn straight on past them
      t = swap(t, 'local drop={[0x38]', 'local drop=l.pair=="building__lavaridge_gym" and {} or {[0x38]')
      t = swap(t, "elseif raw and raw.coll~=7 then pins[x..':'..y]=0 end", "elseif raw and raw.coll~=7 then pins[x..':'..y]=dais.fall and y>4 and dais.fall(y,l.height) or 0 end")
      return swap(t, "if not raised and tostring(l.pair):find('generic_building') then", 'if false then')
    end,
    -- Lavaridge's walls seen from above run into the walls across them: they start at those walls' fronts, not two blocks behind, and
    -- go on to the next one or to the statue at their end
    ['lib/Gen3Partition.lua'] = function(t)
      t = swap(t, " local x,z=c.cx*16,c.cy*16\n", " local x,z=c.cx*16,c.cy*16\n local z0,z1,open=z,z+16\n if c.secondary=='lavaridge_gym' then z0,z1,open=JOINT(cells,c,z) if not z0 then return end end\n")
      t = swap(t, 'quad({{x0,H,z},{x1,H,z},{x1,H,z+16},{x0,H,z+16}},topTex,1)', 'quad({{x0,H,z0},{x1,H,z0},{x1,H,z1},{x0,H,z1}},topTex,1)')
      t = swap(t, 'quad({{sx,y1,z},{sx,y1,z+16},{sx,y0,z+16},{sx,y0,z}},uv,d[3])', 'quad({{sx,y1,z0},{sx,y1,z1},{sx,y0,z1},{sx,y0,z0}},uv,d[3])')
      t = swap(t, 'quad({{sx,y1,z+16},{sx,y1,z},{sx,y0,z},{sx,y0,z+16}},uv,d[3])', 'quad({{sx,y1,z1},{sx,y1,z0},{sx,y0,z0},{sx,y0,z1}},uv,d[3])')
      t = swap(t, "if not wall(cells[c.cx..':'..(c.cy+1)]) then\n  local zf=z+16", "if not open and not wall(cells[c.cx..':'..(c.cy+1)]) then\n  local zf=z1")
      return swap(t, "if not wall(cells[c.cx..':'..(c.cy-1)]) then", "if z0==z and not wall(cells[c.cx..':'..(c.cy-1)]) then")
    end,
    -- The Pokémon Centers' stairs have rails, whose picture is the teal wall with an orange edge on both sides of the steps
    ['lib/Gen3Stairs.lua'] = function(t)
      local from = t:find("  local rail=solid(source(r.east and 29 or 2,15))", 1, true)
      local to = t:find("  return\n end\n local s=c.shape", 1, true)
      assert(from and to, 'the voxel mod has changed: Gen3Stairs')
      t = t:sub(1, from - 1) .. [[
  local function pixel(x,y)local mid,u,v=source(x,y);return tex(mid,u+.5,v+.5)end
  local function strip(a,b,c,d,x,y,shade)local u=pixel(x,y);face({a,b,c,d},{u,u,u,u},shade)end
  for _,s in ipairs({{11,0},{depth-8,24}})do
   local Z,rows=oz+s[1],s[2]
   for x=0,30 do
    local q=math.floor(x/2)
    local edge=rows+(r.down and math.max(8,14-q)or math.min(8,q))
    local function top(X)
     if r.down then return X<22 and 8-(22-X)*20/24 or 8 end
     return math.max(8,26-X*20/24)
    end
    local L,R=ox+x,ox+x+1
    local a,b=top(x),top(x+1)
    for n=0,2 do
     strip({L,a,Z-3+n},{R,b,Z-3+n},{R,b,Z-2+n},{L,a,Z-2+n},x,edge+n,1)
    end
    local low=r.down and x<x1 and -20 or 0
    for n=0,4 do
     strip({L,a-n,Z},{R,b-n,Z},{R,n==4 and low or b-n-1,Z},{L,n==4 and low or a-n-1,Z},x,edge+3+n,.92)
     strip({R,b-n,Z-3},{L,a-n,Z-3},{L,n==4 and low or a-n-1,Z-3},{R,n==4 and low or b-n-1,Z-3},x,edge+3+n,.75)
    end
   end
   strip({ox+31,8,Z},{ox+31,8,Z-3},{ox+31,0,Z-3},{ox+31,0,Z},24,rows+13,.8)
  end
]] .. t:sub(to)
      -- The players' own houses have their stairs behind a doorway as well. It's a row further forward than the rest of the wall, which the
      -- voxel mod evens out: with the doorway's picture as it is, and no ladder in its place.
      local a, b, c, d
      t, a = t:gsub("and M%.wallKind%(s%)=='up' then", 'and s.mid==0x211 then')
      t, b = t:gsub('if n and n~=s and n%.pair==s%.pair and n%.collision==7 and not n%.prop and not M%.wallKind%(n%) then', 'if n and n.pair==s.pair and (n==s or n.collision==7) and not n.prop then')
      t, c = t:gsub('local u0,u1=dx==1 and %.25 or nil,dx==%-1 and %.75 or nil', 'local u0,u1')
      t, d = t:gsub('if t and t%.pair==n%.pair and t%.collision==7 and not t%.prop and not M%.wallKind%(t%) then', 'if t and t.pair==n.pair and not t.prop then')
      assert(a == 1 and b == 1 and c == 1 and d == 1, "the voxel mod has changed: the stairs in the players' houses")
      return t
    end,
    -- Where a harbor's fence turns the corner it is a rail in its own colours with daylight under it, not a solid grey block
    ['lib/Gen3Fence.lua'] = function(t)
      return swap(t, 'box(X+x,h1-1,zf-d,X+x+1,h1,zf,bodySw or swatch(x,y))',
        'if y<top+3 or h1<4 then local k=x<8 and ({0,1,3,0,3,0})[x-1] or 15-({0,1,3,0,3,0})[14-x] box(X+x,h1-1,zf-d,X+x+1,h1,zf,swatch(k,4)) end')
    end,
    -- Under the trees and tall grass on Mirage Island is grass. Its tileset is the caves', whose ground is a cave's floor.
    ['lib/Gen3EmeraldShapes.lua'] = function(t)
      t = 'local PLANTS={} for _,m in ipairs({0x00D,0x00E,0x00F,0x016,0x017,0x0C6,0x0C7}) do PLANTS[m]=true end\n' .. t
      return swap(t, ' local ground=(sec and sec.ground) or G.grass', " local ground=not (secondary=='cave' and PLANTS[mid]) and sec and sec.ground or G.grass")
    end,
    -- A ladder down is a hole in the floor, as the game draws it, not a ladder that stands on it like the ones up
    ['lib/Gen3TileShape.lua'] = function(t)
      t = 'local HOLES={sootopolis_gym={[0x21C]=true},cave={[0x205]=true,[0x23F]=true,[0x33D]=true},meteor_falls={[0x20D]=true},'
        .. 'mirage_tower={[0x205]=true,[0x23F]=true},navel_rock={[0x23F]=true}}\n' .. t
      return swap(t, 'if behavior==0x61 then', 'if behavior==0x61 and not (HOLES[secondary] or {})[mid] then')
    end,
    -- Mossdeep's trees overlap. The block with one tree's lower left and the next one's upper right doesn't start a tree: its mirror image
    -- does. The voxel mod has the two the wrong way round, and doesn't know the blocks of a tree on a shoal or on sand.
    ['lib/Gen3TreeStamps.lua'] = function(t)
      t = swap(t, "[0x324]=true,[0x355]=true}", "[0x325]=true,[0x356]=true,[0x2F0]=true,[0x308]=true}")
      t = swap(t, "[0x325]=true,[0x326]=true,[0x327]=true,[0x356]=true}", "[0x324]=true,[0x326]=true,[0x327]=true,[0x355]=true,[0x2F1]=true,[0x2F8]=true,[0x2F9]=true,"
        .. "[0x309]=true,[0x310]=true,[0x311]=true}")
      t = swap(t, "root=cluster.roots[mid] or false,ground=ground,", "root=cluster.roots[mid] or false,"
        .. "ground=(mid<0x300 or mid==0x324 or mid==0x325) and 0x19E or mid<0x312 and 0x124 or ground,")
      return swap(t, "function M.claim(cells)\n", [[
function M.claim(cells)
 -- Where trees overlap on grass or sand, the ground is that
 for _,c in pairs(cells)do if c.secondary=='mossdeep' and (c.mid==0x324 or c.mid==0x325 or c.mid==0x355 or c.mid==0x356) and c.shape and c.shape.kind=='tree' then
  for _,o in ipairs({{-1,0},{1,0},{0,-1},{0,1}})do local n=cells[(c.cx+o[1])..':'..(c.cy+o[2])]
   if n and (n.mid>=0x31A and n.mid<=0x323 or n.mid==0x355 or n.mid==0x356) then c.shape.ground=0x001
   elseif n and n.mid>=0x308 and n.mid<=0x311 then c.shape.ground=0x124 end end
 end end
]])
    end,
    -- The game draws the crown of a palm in Fortree three blocks wide, on a trunk not much higher than the trees around
    ['lib/Gen3Fortree.lua'] = function(t)
      local count
      t = 'local function lift(c)return c.homeMap=="EM_FORTREE_CITY" and c.joinHeight or 0 end\n' .. t
      t, count = t:gsub('([%a]+)%.base==32', '(%1.base or 0)-lift(%1)==32')
      assert(count == 3, "the voxel mod has changed: the decks in Fortree")
      t, count = t:gsub('local b=c%.base or 0\n', 'local b=(c.base or 0)-lift(c)\n')
      assert(count == 2, "the voxel mod has changed: the palms in Fortree")
      t = swap(t, 'c.cy*16,-(c.base or 0)', 'c.cy*16,lift(c)-(c.base or 0)')
      t = swap(t, '(c.base or 0)>0 and', '(c.base or 0)>lift(c) and')
      t = swap(t, 'c.mid==M.RAIL_FOOT and (c.base or 0)==0', 'c.mid==M.RAIL_FOOT and (c.base or 0)==lift(c)')
      return swap(swap(swap(t, 'M.UNDER=66', 'M.UNDER=46'), 'M.RISE=20', 'M.RISE=16'), 'M.CROWN_RX,M.CROWN_RZ=42,28', 'M.CROWN_RX,M.CROWN_RZ=26,20')
    end,
    -- The Cycling Road has no railing across the top of its stairs
    ['lib/Gen3CyclingRoad.lua'] = function(t)
      return swap(t, 'if open(0,1) then railing(', "if open(0,1) and (cells[c.cx..':'..(c.cy+1)] or c).mid~=0x2D4 then railing(")
    end,
    -- The red rock of Route 112 is that map's own. The rock on the maps beside it isn't red, and Route 112's stays red when seen from there.
    ['lib/Gen3Rock.lua'] = function(t)
      return swap(t, ' local fu=uvFor(c.ts,R.cleanFace) or own\n local finfo=tile(c.ts,R.cleanFace) or ownInfo\n',
        " local front=M.FACE_TILE[c.homeMap or ''] or c.homeMap and c.homeMap~=mass.mapId and M.FACE_TILE[mass.mapId or ''] and 0x079 or R.cleanFace\n"
        .. ' local fu=uvFor(c.ts,front) or own\n local finfo=tile(c.ts,front) or ownInfo\n')
    end,
    -- A rock in the sea with walls of its own is no boulder, and isn't turned into a round one
    ['lib/Gen3Mass.lua'] = function(t)
      return swap(t, ' if not M.DOME then return end\n', [[
 if not M.DOME then return end
 if mass.seaBoulders then for _,m in ipairs(mass.members or {})do
  if m.mid==0x17A or m.mid==0x17C or m.mid==0x079 or m.mid==0x0A9 then return end end end
]])
    end,
    -- The hills and the sky far below Navel Rock's top are flat ground, not rock as high as the top
    ['lib/Gen3Cave.lua'] = function(t)
      return swap(t, "   local pit,boulder=M.PIT[c.pair],M.BOULDER[c.pair]\n", [[
   local pit,boulder=M.PIT[c.pair],M.BOULDER[c.pair]
   if c.pair=='general__navel_rock' and cells['0:0'] and cells['0:0'].mid==0x33C then pit={[0x33C]=1,[0x343]=1,[0x344]=1,[0x345]=1,[0x346]=1,[0x347]=1,[0x34C]=1,[0x35B]=1,[0x35C]=1,[0x35D]=1,[0x363]=1,[0x365]=1} end
]])
    end,
    -- A boulder two blocks wide is taken off the ground, so that this is level there. It's put back as a round stone further on.
    ['lib/Gen3Blocks.lua'] = function(t)
      t = swap(t, "local forced=Rock.FACE_TILE[Rock.mapId or '']", "local forced=Rock.FACE_TILE[c.homeMap or Rock.mapId or '']")
      -- A doorway in a map's top row has no block behind it, so its arch lay flat on the floor. It stands at the back, with rock over it up to
      -- the walls beside it. The black wall round a cave comes 0.8 of a pixel into the map, so they stand one pixel in front of the edge.
      t = swap(t, " local door=doorAt(c,nb)\n", [[
 local door=doorAt(c,nb)
 local wall=not nb[4] and nb[1] and nb[2] and nb[1].blocks and nb[2].blocks and nb[3] and not nb[3].blocks and faceMid(c,cells)==c.mid
  and darkHole(c.ts,c.mid) and math.min(nb[1].base,nb[2].base)
 if wall and wall>T+15.75 then
  door=true
  face(emit,fuv,M.SHADE[3],x,z+1,x+16,z+1,0,-1,T,T+16,nil,true)
  if wall>T+16.25 then face(emit,M.ledgeFaceUV(c,cells,uvFor) or fuv,M.SHADE[3],x,z+1,x+16,z+1,0,-1,T+16,wall,nil,true) end
 end
]])
      -- The rock of Navel Rock's top: the picture for the top of each block, and the one for its side. Its own has the hills or the sky in it
      -- where the rock ends. Left to choose from what's nearby, the rock takes the hills' picture.
      t = swap(t, "function M.ledgeFaceUV(", [[
-- Meteor Falls' loose rocks, and the ends of its cliffs and ledges, have their own picture on top. The lower corners take the middle row,
-- since theirs has the front of the rock in it. 0x219 is that front.
M.POINTED={[0x28D]=0x28D,[0x28E]=0x28E,[0x295]=0x295,[0x296]=0x296,[0x29D]=0x295,[0x29E]=0x296,[0x219]=0x219}
M.TOWER={}
for top,list in pairs({[0x210]={0x210,0x350,0x358,0x370},[0x212]={0x212,0x352,0x35A,0x372},[0x218]={0x218},[0x21A]={0x21A},
 [0x219]={0x219,0x393,0x394,0x39B,0x39C},[0x3C1]={0x3C1,0x3A3,0x3A4},[0x36C]={0x36C,0x3AB,0x3AC}}) do
 for _,mid in ipairs(list) do M.TOWER[mid]={top,top>0x300 and top or 0x219} end
end
function M.ledgeFaceUV(]])
      t = swap(t, "fuv=M.ledgeFaceUV(c,cells,uvFor) or fuv end -- a notched corner tile: the ridge's clean rock instead\n",
        "fuv=M.ledgeFaceUV(c,cells,uvFor) or fuv end\n if tower then fuv=uvFor(c.ts,tower[2]) end\n")
      -- The top of a rock takes the picture of what's nearby when its own has something dark or blue in it. In Seafloor Cavern's two rooms with a
      -- current that put plain ground on the walls, and took the line off the edge of the ground above them (0x276). Block 0x286 is the foot of a wall,
      -- with water in its picture, which showed above the sea too. 0x281 is the same rock without water.
      t = swap(t, " local fm=faceMid(c,cells)\n local E=V.require('Gen3Elevation')", " local fm=faceMid(c,cells)\n"
        .. " if c.pair=='general__pacifidlog' and (fm or c.mid)==0x286 then fm=0x281 end\n local E=V.require('Gen3Elevation')")
      t = swap(t, " local uv=best and cropWater(ts,best,uvFor(ts,best)) or nil\n c[slot]=uv", " if best==0x286 and c.pair=='general__pacifidlog' then best=0x281 end\n"
        -- These blocks have a shoal or the sea in them
        .. " if best and best>=0x15E and best<=0x16F and c.pair:sub(1,9)=='general__' then best=lid and 0x071 or 0x079 end\n"
        .. " local uv=best and cropWater(ts,best,uvFor(ts,best)) or nil\n c[slot]=uv")
      t = swap(t, " if c.ts and c.mid and wet(c.ts,c.mid)>.005 then lid=lidUV0(c,cells,uvFor,c.mass and massStats(c.mass) or nil,true) or lid\n elseif c.floor and", [[
 local cavern=c.pair=='general__pacifidlog' and c.shape.kind or nil
 local tower=c.pair=='general__navel_rock' and cells['0:0'] and cells['0:0'].mid==0x33C and M.TOWER[c.mid]
 local own=c.pair=='general__meteor_falls' and M.POINTED[c.mid]
 if tower then lid=uvFor(c.ts,tower[1])
 elseif own then lid=uvFor(c.ts,own)
 elseif cavern and c.mid==0x276 then lid=uvFor(c.ts,c.mid)
 elseif cavern and c.mid==0x286 then lid=uvFor(c.ts,0x281)
 elseif c.ts and c.mid and wet(c.ts,c.mid)>.005 then lid=lidUV0(c,cells,uvFor,c.mass and massStats(c.mass) or nil,true) or lid
 elseif cavern~='caveWall' and c.floor and]])
      -- A boulder at the map's edge isn't let down to the sea behind it
      t = swap(t, "     if nb and not (nb.shape and nb.shape.stoneMask) and ((nb.collision or 0)==0 or (nb.shape and nb.shape.kind=='water')) then",
        "     if nb and nb.hmap and not (nb.shape and nb.shape.stoneMask) and ((nb.collision or 0)==0 or (nb.shape and nb.shape.kind=='water')) then")
      -- The end of Route 114's green rock that's level with the rest is plain rock on top, without the picture of a wall
      t = swap(t, "     if a and c.shape and c.shape.stoneMask then", [[
     if not a and c.pair=='general__fallarbor' and (c.mid==0x23A or c.mid==0x242) and (c.heightmapBase or 0)>0 then
      c.mid=0x241;c.shape={kind='flat',reviewedSurface=true};c.object,c.objectTop,c.objectOwner=nil,nil,nil end
     if a and c.shape and c.shape.stoneMask then]])
      return swap(t, " local seen={}\n for _,c in pairs(cells)do if not seen[c] and stone(c) then", [[
 -- The same picture on rock, on sand, on grass, on wet sand, in the desert and in green, and the block for the ground of each
 local found,FOUR={},{{[0x093]=0x071,[0x0A3]=0x121,[0x083]=0x001,[0x068]=0x001,[0x15E]=0x19E},{[0x094]=0x071,[0x0A4]=0x121,[0x084]=0x001,[0x06A]=0x001,[0x082]=0x121,[0x15F]=0x19E},
  {[0x09B]=0x071,[0x0AB]=0x121,[0x08B]=0x001,[0x16E]=0x19E},{[0x09C]=0x071,[0x0AC]=0x121,[0x08C]=0x001,[0x16F]=0x19E}}
 local OTHER={general__mauville={[0x24B]={0x24B,0x24C,0x090,0x092,ground=0x251},[0x21B]={0x21B,0x21D,0x22B,0x22D,ground=0x221}},
  general__lavaridge={[0x26B]={0x26B,0x26D,0x273,0x275,ground=0x001},[0x268]={0x268,0x26A,0x278,0x27A,ground=0x271}},
  general__fallarbor={[0x238]={0x238,0x23A,0x248,0x24A,ground=0x001},[0x253]={0x253,0x254,0x25B,0x25C,ground=0x241},
   [0x201]={0x201,0x203,0x211,0x213,ground=0x218}}}
 for _,c in pairs(cells)do
  -- Four corner blocks of raised rock with nothing between them are a boulder too
  local other=(OTHER[c.pair] or {})[c.mid] or c.mid==0x06B and {0x06B,0x06D,0x07B,0x07D,ground=0x071}
  if (other or FOUR[1][c.mid]) and c.pair:sub(1,9)=='general__' and c.floor and c.collision==7 then
   local four,whole={c,cells[key(c.cx+1,c.cy)],cells[key(c.cx,c.cy+1)],cells[key(c.cx+1,c.cy+1)]},true
   for n=1,4 do local q=four[n]
    whole=whole and q and q.pair==c.pair and q.floor and q.floor.height==c.floor.height and (other and q.mid==other[n] or not other and FOUR[n][q.mid]) end
   if whole then four.ground=other and other.ground;found[#found+1]=four end
  end
 end
 -- A cave's entrance and the arch over it are wall like the blocks beside them. Papermon's own arch stands in front of it. The voxel mod
 -- makes two flat steps of them, and the entrance is a slit that's open at the top.
 local GREY={[0x079]=0x079,[0x091]=0x091}
 local MOUTH={general__lavaridge={[0x25E]={0x256,0x274}},general__fallarbor={[0x261]={0x259,0x265},[0x34F]={0x347,0x269}},general__fortree={[0x2AF]={0x2A7}},
  general__sootopolis={[0x221]={0x25B,0x2E1}}}
 for _,c in pairs(cells)do local up,own=c.pair:sub(1,9)=='general__' and cells[key(c.cx,c.cy-1)],(MOUTH[c.pair] or {})[c.mid]
  local front=cells[key(c.cx,c.cy+1)]
  -- Where the height map has no rock, as on Route 131 once Sky Pillar is there, the entrance stays as it is
  if up and front and (c.mid==0x0A7 and (up.mid==0x09F or up.mid==0x064) or own and up.mid==own[1]) and (c.base or 0)>(front.base or 0) then
   local wall=own and own[2]
   for _,q in ipairs({c,up})do
    local n,o=cells[key(q.cx-1,q.cy)],cells[key(q.cx+1,q.cy)]
    if not (n and n.shape and n.shape.kind=='cliff') then n=o end
    if n and n.shape and n.shape.kind=='cliff' then
     q.mid=wall or GREY[n.mid] or 0x07C;q.shape=setmetatable({},{__index=n.shape})
     q.collision=7;q.object,q.objectTop,q.objectOwner=nil,nil,nil
     if q.floor then local f={};for k,v in pairs(q.floor)do f[k]=v end;f.object=nil;q.floor=f end
    elseif q.mid==0x256 then q.mid=0x274 end
   end
  end
 end
 -- Lilycove's walls with a shoal beside them and sea behind are the plain walls
 for _,c in pairs(cells)do if c.pair=='general__lilycove' and (c.mid==0x1FA or c.mid==0x1FB) then c.mid=c.mid==0x1FA and 0x17A or 0x17C end end
 -- The lower blocks of a boulder in the sea are a bigger rock's corners too, with that rock beside or above them
 local corners={}
 for _,c in pairs(cells)do if (c.mid==0x17D or c.mid==0x17E) and c.pair:sub(1,9)=='general__' and c.collision==7 then
  local left=c.mid==0x17D
  local beside,above=cells[key(c.cx+(left and 1 or -1),c.cy)],cells[key(c.cx,c.cy-1)]
  local other,half=beside and beside.mid,above and above.mid
  if beside and beside.collision==7 and (other~=(left and 0x17E or 0x17D) or half and half~=(left and 0x175 or 0x176) and half~=(left and 0x33B or 0x33D)) then
   corners[#corners+1]=c end
 end end
 for _,c in ipairs(corners)do
  c.mid=c.mid==0x17D and 0x182 or 0x184;c.shape={kind='cliff',height=32,ground=0x170,cap=0x071,side=0x079};c.object,c.objectTop,c.objectOwner=nil,nil,nil
  if c.floor then local f={};for k,v in pairs(c.floor)do f[k]=v end;f.object=nil;c.floor=f end
 end
 -- A wall beside the sea is drawn like any other wall of rock. The voxel mod puts half a block or a whole one on top of it,
 -- or on Routes 104 to 106 makes a round lump of each block. One that it can't build as an object of its own, as beside a boulder or
 -- in a long wall, it takes for a bank, lower or rounded off, though there's rock behind it.
 local ROCK={[0x088]=1,[0x089]=1,[0x093]=1,[0x094]=1,[0x09B]=1,[0x09C]=1,[0x0B4]=1,[0x0BE]=1,[0x17A]=1,[0x17C]=1,[0x33E]=1}
 for i=0x068,0x07D do ROCK[i]=1 end
 for _,c in pairs(cells)do local s=c.shape
 local behind=s and s.bank and (cells[key(c.cx+(c.mid==0x17A and 1 or -1),c.cy)] or {}).mid or 0
 if s and ((c.mid==0x17A or c.mid==0x17C) and (s.seaRock or s.reef or s.kind=='rock' and c.pair=='general__rustboro' or ROCK[behind]) or c.mid==0x175 and c.pair=='general__rustboro' and (cells[key(c.cx,c.cy+1)] or {}).mid==0x17A or (c.mid==0x182 or c.mid==0x184) and s.reef)
  and c.floor and not c.floor.object and c.collision==7 then
  -- Rustboro's shore is one block high, as the town behind it is
  local town=(cells[key(c.cx+(c.mid==0x17C and -1 or 1),c.cy)] or {}).mid or 0
  local low=c.pair=='general__rustboro' and not ROCK[town]
  c.shape={kind='cliff',height=low and 16 or 32,ground=s.ground or 0x170,cap=low and 0x001 or 0x071,side=0x079};c.object,c.objectTop,c.objectOwner=nil,nil,nil
 end end
 -- The far edge of a rock in the sea is flat rock. The voxel mod takes it for a boulder in the water, and makes a disc of it.
 -- On a shoal too, where the height map has it above the sea, unless a higher step begins right there or the edge is part of a slope.
 local edges={}
 local function edge(c)
  if c.mid~=0x157 and c.mid~=0x15E and c.mid~=0x15F then return false end
  local below=(cells[key(c.cx,c.cy+1)] or {}).mid or 0
  local beside=(cells[key(c.cx+(c.mid==0x15F and -1 or 1),c.cy)] or {}).mid or 0
  return not (below>=0x06B and below<=0x06D or below==0x0BE or below==0x0BF) and (c.mid==0x157 or beside==0x157)
 end
 for _,c in pairs(cells)do edges[c]=edge(c) end
 for _,c in pairs(cells)do if (c.mid==0x17B or edges[c] or c.mid==0x33C and (c.pair=='general__mossdeep' or c.pair=='general__pacifidlog') or c.mid==0x0B4)
  and c.pair:sub(1,9)=='general__' and c.floor and (c.floor.height or 0)>0 and c.collision==7 and not c.arrow
  and ((cells[key(c.cx,c.cy+1)] or {}).shape or {kind='water'}).kind~='water' then
  c.shape={kind='flat',reviewedSurface=true};c.mid=0x071;c.object,c.objectTop,c.objectOwner=nil,nil,nil
  for i=-1,1 do for j=-1,1 do local n=cells[key(c.cx+i,c.cy+j)]
   if n and (n.mid==0x172 or n.mid==0x174 or n.mid==0x33B or n.mid==0x33D) then n.object,n.objectTop,n.objectOwner=nil,nil,nil end end end
 end end
 -- One in the sea that lies across the border of two maps, where the voxel mod draws two halves: with different tilesets, or Mossdeep's own kind
 for _,c in pairs(cells)do local own=c.mid==0x33B and c.pair=='general__mossdeep'
 if (c.mid==0x175 or own) and c.floor then
  local four,whole,split={c,cells[key(c.cx+1,c.cy)],cells[key(c.cx,c.cy+1)],cells[key(c.cx+1,c.cy+1)]},true,false
  for n,mid in ipairs(own and {0x33B,0x33D,0x17D,0x17E} or {0x175,0x176,0x17D,0x17E})do local q=four[n]
   whole=whole and q and q.mid==mid and q.floor and (q.base or 0)==(c.base or 0);split=split or q and (q.pair~=c.pair or own and q.homeMap~=c.homeMap) end
  if whole and split then
   for i=-1,2 do for j=-1,2 do local n=cells[key(c.cx+i,c.cy+j)]
    if n and (n.mid==0x170 or own and n.mid==0x214) and n.shape and n.shape.kind=='water' then four.water=n.shape end end end
   if four.water then four.ground=0x170;found[#found+1]=four end
  end
 end end
 -- One on wet sand can be three blocks long, with two peaks, one behind the other
 for _,c in pairs(cells)do if c.mid==0x166 and c.pair:sub(1,9)=='general__' then
  local six={cells[key(c.cx,c.cy-1)],cells[key(c.cx+1,c.cy-1)],c,cells[key(c.cx+1,c.cy)],cells[key(c.cx,c.cy+1)],cells[key(c.cx+1,c.cy+1)]}
  local whole=true
  for n,mid in ipairs({0x15E,0x15F,0x166,0x167,0x16E,0x16F})do local q=six[n];whole=whole and q and q.mid==mid and q.pair==c.pair end
  if whole then six.long=true;found[#found+1]=six end
 end end
 -- The small rocks on wet sand have a line of white foam round them, and the voxel mod takes their colour from that
 for _,c in pairs(cells)do if c.mid==0x194 and c.pair:sub(1,9)=='general__' then
  c.stone={0x194};c.mid=0x19E;c.shape={kind='flat',reviewedSurface=true};c.object,c.objectTop,c.objectOwner=nil,nil,nil
 end end
 -- A shoal, and the corners and sides it ends in
 local wides,SHOAL={},{[0x19E]=1,[0x23E]=1,[0x23F]=1,[0x24E]=1,[0x24F]=1,[0x25E]=1,[0x25F]=1,[0x246]=1,[0x247]=1}
 -- A wider rock comes off the water or the shoal too
 for _,c in pairs(cells)do if c.pair:sub(1,9)=='general__' then
  local wide,deep,mids=V.wideRock(function(x,z)local q=cells[key(x,z)];return q and V.rockBlock(q.mid,q.pair) end,c.cx,c.cy)
  if wide then
   local water,shoal
   for i=-1,wide do for j=-1,deep do local n=cells[key(c.cx+i,c.cy+j)]
    if n and n.mid==0x170 and n.shape and n.shape.kind=='water' then water=n.shape elseif n and SHOAL[n.mid] then shoal=true end end end
   -- Lilycove's two stand on a shoal with their front half, and in the sea behind it
   if mids.cone then mids.sea,water,shoal=water,nil,true end
   if water or shoal then wides[#wides+1]={c,wide,deep,water,mids} end
  end
 end end
 for _,r in ipairs(wides)do
  local c,mids=r[1],r[5]
  for j=0,r[3]-1 do for i=0,r[2]-1 do
   local q=cells[key(c.cx+i,c.cy+j)]
   mids.pairs=mids.pairs or {};mids.pairs[#mids.pairs+1]=q.pair
   -- The white ones keep their own picture
   if q.pair=='general__mossdeep' and q.mid>=0x338 and q.mid<=0x34A then mids[#mids.pairs]=q.mid end
   local f={};for k,v in pairs(q.floor or {})do f[k]=v end;f.object=nil;q.floor=f;q.object,q.objectTop,q.objectOwner=nil,nil,nil
   local water=r[4] or j<2 and mids.sea
   q.mid=water and 0x170 or 0x19E;q.shape=water or {kind='flat',reviewedSurface=true}
  end end
  c.stone=mids
 end
 -- And one of any other outline
 local seen,lumps={},{}
 local order={}
 for _,c in pairs(cells)do if c.pair:sub(1,9)=='general__' then order[#order+1]=c end end
 table.sort(order,function(a,b)return a.cy<b.cy or a.cy==b.cy and a.cx<b.cx end)
 for _,c in ipairs(order)do
  local lump=V.lump(function(x,z)local q=cells[key(x,z)];return q and V.rockBlock(q.mid,q.pair) end,c.cx,c.cy,seen)
  if lump then lumps[#lumps+1]={c,lump} end
 end
 for _,r in ipairs(lumps)do
  local c,lump=r[1],r[2]
  local water
  for _,at in ipairs(lump.cells)do for i=-1,1 do for j=-1,1 do local n=cells[key(at[1]+i,at[2]+j)]
   if n and n.shape and n.shape.kind=='water' and (not water or n.mid==0x170) then water=n end end end end
  for _,at in ipairs(lump.cells)do
   local q=cells[key(at[1],at[2])];at[3],at[4]=q.mid,q.pair
   local f={};for k,v in pairs(q.floor or {})do f[k]=v end;f.object=nil;q.floor=f;q.object,q.objectTop,q.objectOwner=nil,nil,nil
   q.mid=water and water.mid or 0x19E;q.shape=water and water.shape or {kind='flat',reviewedSurface=true}
  end
  c.stone={lump=lump}
 end
 for _,four in ipairs(found)do
  four[1].stone={four[1].mid,four[2].mid,four[3].mid,four[4].mid}
  if four.long then four[3].stone,four.ground={four[3].mid,four[4].mid,four[5].mid,four[6].mid},0x19E end
  for n,q in ipairs(four)do
   local f={};for k,v in pairs(q.floor or {})do f[k]=v end;f.object=nil;q.floor=f;q.object,q.objectTop,q.objectOwner=nil,nil,nil
   q.mid=four.ground or FOUR[n][q.mid]
   if four.water then q.shape=four.water
   elseif q.mid~=0x071 and q.mid~=0x241 then q.shape={kind='flat',reviewedSurface=true} end
  end
 end
 local seen={}
 for _,c in pairs(cells)do if not seen[c] and stone(c) then]])
    end,
    -- Two hedges side by side are two, with ground between them, as beside Petalburg's gym
    ['lib/Gen3Canopy.lua'] = function(t) return swap(t, 'M.HEDGE_JOIN=6', 'M.HEDGE_JOIN=0') end,
    ['lib/Gen3Outdoor.lua'] = function(t) return swap(t, 'M.HEDGE_JOIN=6', 'M.HEDGE_JOIN=0') end,
    -- Blocks of Magma Hideout's ground and cliffs with a glint on them are no rocks
    ['data/gen3_emerald_auto.lua'] = function(t)
      -- The hills and the sky below Navel Rock's top don't take the height of the rock beside them. Only its top has these blocks.
      local first, last = t:find("%['navel_rock'%]={.-},\n  }")
      local rock = t:sub(first, last)
      for _, mid in ipairs({'0x33C,', '0x343,', '0x344,', '0x345,', '0x34C,', '0x35C,'}) do rock = swap(rock, mid, '') end
      t = t:sub(1, first - 1) .. rock .. t:sub(last + 1)
      -- The walls of Seafloor Cavern's two rooms with a current. The table has them as rock, which nothing reads from it, so they got no slopes.
      t = swap(t, "  ['pacifidlog']={floor=0x263,\n", "  ['pacifidlog']={floor=0x263,\n   caveWall={0x275,0x277,0x278,0x27A,0x27D,0x27F,0x280,0x281,0x282,0x285,0x286,0x287,"
        .. "0x288,0x289,0x28A,0x28D,0x28E,0x28F,0x290,0x292,0x297,0x29C,0x2C3,0x2C5},\n")
      local from = t:find("['sootopolis']={", 1, true)
      local head, town = t:sub(1, from - 1), t:sub(from)
      for _, mid in ipairs({'0x255,', '0x25F,'}) do town = swap(town, mid, '') end
      t = head .. swap(town, 'rock={', 'rock={0x255,0x25F,')
      return swap(swap(swap(t, '0x319,0x323,0x32D,0x34D,', '0x319,'), '0x30D,0x312,0x313,0x318', '0x30D,0x318'),
        '0x31A,0x31B,0x31C,0x31E,0x32A', '0x31A,0x31B,0x31C,0x31E,0x323,0x32D,0x34D,0x32A')
    end,
    -- The ridge of Mossdeep's red houses repeated the top row of their picture, with bits of the sea in it. The roof's stripes go on over it.
    ['lib/BuildingRoof.lua'] = function(t)
      return swap(t, 'local py=math.max(0,math.min(p.rows-1,p.rows-1-(h-p.wall)-math.floor(math.min(-z-1,z-back))))',
        'local up=p.rows-1-(h-p.wall)-math.floor(math.min(-z-1,z-back))\n  local py=math.min(p.rows-1,m.tiles[2][3]==0x295 and math.max(1,math.abs(up)) or math.max(0,up))')
    end,
    -- Trainer Hill's door is built below, as high as the game has it
    ['data/buildings/x_trainerhill_entrance.lua'] = function(t) return swap(t, 'anchor={{31,111,1017}', 'anchor={{31,111,-1}') end,
    -- This house stood on the railing in front of it
    ['data/buildings/sootopolis_box2.lua'] = function(t) return swap(t, 'anchor=', 'standOn={5,9},anchor=') end,
    -- These buildings' pictures have the sea at their cut-off corners, and so had their models. They get the colour beside it.
    ['data/buildings/x_frontier_factory.lua'] = function(t) return repaint(t, {72, 87}, 96, 3) end,
    ['data/buildings/b118_route110_trickhouseentrance.lua'] = function(t) return repaint(t, {0, 7}, 17, 1) end,
    ['data/buildings/b145_battlefrontier_scottshouse.lua'] = function(t) return repaint(t, {0, 7}, 8, 2) end,
    ['data/gen3_pixel_furniture_b.lua'] = function(t)
      t = t:gsub('{3,14,20,0,true,8,nil,"ball"', '{3,15,20,0,true,8,nil,"ball"'):gsub('{82,93,20,0,true,8,nil,"ball"', '{81,93,20,0,true,8,nil,"ball"')
      local n
      t, n = t:gsub('{65,79,%-4,16,true,%-7}', '{69,79,-4,16,true,-7},{65,69,-1,13,true,-2}')
      assert(n == 2, 'the voxel mod has changed: the Pokémon Center counters')
      local function change(name, parts)
        local count
        t, count = t:gsub('({"' .. name .. '","[%w_]+",{.-}},)(%b{})(,[^\n]*)', function(before, _, after)
          return before .. parts .. after
        end)
        assert(count == 1, 'the voxel mod has changed: ' .. name)
      end
      -- The teacher's desk starts at its own top edge
      change('em_school_teacher_desk', '{{0,32,22,8,true,10}}')
      -- The cot's own grey and white aren't the floor's
      t, n = t:gsub('({"em_rust_cot"[^\n]-){892,908,812,811,570}', '%1{900}')
      assert(n == 1, 'the voxel mod has changed: em_rust_cot')
      -- The lobby's furniture stands on the floor that is round it, not all on the wooden one
      t, n = t:gsub('({"em_arena_[^\n]-{513,514,515,516,517,523,522}[^\n]-{)lift=0}', '%1floorFrom="neighbour",lift=0}')
      assert(n > 10, 'the voxel mod has changed: the Battle Arena')
      -- The screen on a stand in front of the Battle Palace's sofas
      for _, last in ipairs({680, 683}) do
        t, n = t:gsub('({"em_palace_sofa_a_[^\n]-{662,561,' .. last .. '})},{({0,32,30,9)', '%1,{670,513,513}},{{0,16,29,26,true,28,53,"card"},%2')
        assert(n == 1, 'the voxel mod has changed: the Battle Palace')
      end
      -- Its colours aren't the floor's
      t, n = t:gsub('({"em_palace_sofa_a_[^\n]-513,515,519,527,534,546),670}', '%1}')
      assert(n == 2, 'the voxel mod has changed: the Battle Palace')
      -- This table stands on a rug as well
      t, n = t:gsub('({"em_rust_small_table"[^\n]-){{2,30,22,9,false,1}},{892,908,812,811}', '%1{{2,30,22,9,false,0}},{892,908,812,811,574,566}')
      assert(n == 1, 'the voxel mod has changed: em_rust_small_table')
      -- Each of those sofas has a corner, 24 pixels wide, and a seat beside it
      t, n = t:gsub('({"em_palace_sofa_a_[^\n]-){0,32,30,9([^\n]-){32,48,30,9', '%1{0,24,30,9%2{24,48,30,9')
      assert(n == 2, 'the voxel mod has changed: the sofas on the left')
      t, n = t:gsub('({"em_palace_sofa_b_[^\n]-){0,16,30,9([^\n]-){16,48,30,9', '%1{0,24,30,9%2{24,48,30,9')
      assert(n == 2, 'the voxel mod has changed: the sofas on the right')
      -- Between their legs it's as dark as their outline, not the seat's white
      for part, dark in pairs({['a_2A8'] = '{32,36}', ['a_2AB'] = '{32,36}', ['b_2AA'] = '{11,36}', ['b_2AD'] = '{11,36}'}) do
        t, n = t:gsub('({"em_palace_sofa_' .. part .. '"[^\n]-){%d+,%d+}}(,{[^\n]-){%d+,%d+}}}', '%1' .. dark .. '}%2' .. dark .. '}}')
        assert(n == 1, 'the voxel mod has changed: the sofas in the Battle Palace')
      end
      -- The contest stage has a row of seats round it. The mat beside them lies flat
      for _, kerb in ipairs({{'268', '{{0,8,15,3,true,0},{8,16,4,3,true,0}}'}, {'269', '{{0,16,4,3,true,0}}'},
        {'26A', '{{8,16,15,3,true,0},{0,8,4,3,true,0}}'}, {'270', '{{0,8,15,3,true,0}}'}, {'272', '{{8,16,15,3,true,0}}'},
        {'278', '{{0,8,7,3,true,0},{0,16,12,3,true,8}}'}, {'279', '{{0,16,12,3,true,8}}'},
        {'27A', '{{8,16,7,3,true,0},{0,16,12,3,true,8}}'}}) do
        for _, last in ipairs({'', '_g'}) do change('em_contest_kerb_' .. kerb[1] .. last, kerb[2]) end
      end
      -- The pyramid's stone cones are part of the wall's picture
      t, n = t:gsub('{"em_pyramid_fire_20C"[^\n]*\n', '')
      assert(n == 1, 'the voxel mod has changed: em_pyramid_fire_20C')
      -- Devon's glass cases: the glass, and the shelf it stands on
      change('em_devon_showcase', '{{0,16,21,9,false,21},{0,16,12,8,true,3,nil,nil,true,nil,9}}')
      t, n = t:gsub('({"em_devon_showcase"[^\n]-),15,nil,{lift=0}}', '%1,17,nil,{lift=0}}')
      assert(n == 1, 'the voxel mod has changed: em_devon_showcase')
      -- Low tables get their legs
      change('em_hall_oval_table', '{{2,46,23,4,true,0,nil,nil,true,nil,3},{5,10,27,3,true,25,nil,nil,true},{38,43,27,3,true,25,nil,nil,true}}')
      change('em_rust_table', '{{2,46,23,4,true,0,nil,nil,true,nil,3},{5,10,27,3,true,25,nil,nil,true},{38,43,27,3,true,25,nil,nil,true}}')
      change('em_rest_table', '{{2,30,23,4,true,0,nil,nil,true,nil,3},{5,10,27,3,true,25,nil,nil,true},{22,27,27,3,true,25,nil,nil,true}}')
      t, n = t:gsub('({"em_rest_table"[^\n]-,nil),8},', '%1,4,nil,{lift=0}},')
      assert(n == 1, 'the voxel mod has changed: em_rest_table')
      change('em_gb_tea_table', '{{2,30,23,4,true,3,nil,nil,true,nil,3},{4,7,27,3,true,25,nil,nil,true},{25,28,27,3,true,25,nil,nil,true}}')
      change('em_gb_tea_table_b', '{{2,30,23,4,true,3,nil,nil,true,nil,3},{4,7,27,3,true,25,nil,nil,true},{25,28,27,3,true,25,nil,nil,true}}')
      -- The cot on Rustboro's rug, from its own top edge
      change('em_rust_cot', '{{12,36,9,8,true,0,nil,nil,true},{12,36,22,6,false,10,nil,nil,true}}')
      -- So do the ship's green beds
      change('em_ship_bed_w', '{{8,31,9,7,true,4,nil,nil,true},{8,31,26,5,false,10,nil,nil,true}}')
      change('em_ship_bed_e', '{{1,24,9,7,true,4,nil,nil,true},{1,24,26,5,false,10,nil,nil,true}}')
      -- The fan club's sofas and table stand on its rug: the plain part of it, not the yellow floor or the rug's edge
      for _, name in ipairs({'em_fanclub_sofa', 'em_fanclub_armchair_w', 'em_fanclub_armchair_e'}) do
        t, n = t:gsub('({"' .. name .. '"[^\n]-){553,561,', '%1{561,553,')
        assert(n == 1, 'the voxel mod has changed: ' .. name)
      end
      t, n = t:gsub('({"em_fanclub_table"[^\n]-){513,', '%1{561,513,')
      assert(n == 1, 'the voxel mod has changed: em_fanclub_table')
      change('em_fanclub_cabinet_242', '{{0,32,8,22,true,0,nil,nil,true}}')
      local function blocks(from, to)
        t, n = t:gsub(from, to)
        assert(n > 0, 'the voxel mod has changed: ' .. from)
      end
      -- The League's counters run into corners that are plain floor by now, and Steven's table has a book on it in this block set
      blocks('("em_league_center_desk","pokemon_center",{{)627,', '%1628,')
      blocks('("em_league_counter_e","pokemon_center",{{592,637,553,628,)629}', '%1628}')
      change('em_league_counter_e', '{{1,16,20,11,true,-7,nil,nil,true},{1,80,20,11,true,13,nil,nil,true},{3,15,20,0,true,8,nil,"ball",true,nil,11}}')
      -- Two of Trainer Hill's challenges have round posts
      local posts = ''
      for _, post in ipairs({{0x287, 0x28F, 0x297, 0x29B}, {0x2C7, 0x267, 0x2D7, 0x2DB}}) do
        posts = posts .. ('{"em_th_post_%x","trainer_hill",{{%d},{%d},{%d}},{{0,16,20,26,true,8,nil,"disc"}},{%d},nil,26,nil,{lift=0,maxH=26}},\n')
          :format(post[1], unpack(post))
      end
      t = swap(t, '{"em_th_stool"', posts .. '{"em_th_stool"')
      -- The Battle Pike has a doorway here
      t, n = t:gsub('{"em_pike_table"[^\n]*\n', '')
      assert(n == 1, 'the voxel mod has changed: em_pike_table')
      -- The gold of a rug's edge isn't the floor behind a statue with a gold ball on it
      blocks('("em_pike_armchair_[^\n]-{705,729,730),734,736,739,742,832,856,706,724', '%1')
      -- The Day Care's pickets are thin
      change('em_daycare_fence', '{{0,16,0,15,true,0,13,"card"}}')
      change('em_daycare_fence_corner', '{{8,16,0,15,true,0,13,"card"},{0,8,5,10,true,-9,nil,nil,true}}')
      blocks('("em_steven_table","generic_building",{{744,745,745,746},{752,753,)753', '%1721')
      change('em_steven_table', '{{2,62,23,4,true,0,nil,nil,true,nil,3},{4,9,27,3,true,25,nil,nil,true},{55,60,27,3,true,25,nil,nil,true}}')
      blocks('("em_steven_table"[^\n]-,nil),6}', '%1,4,nil,{lift=0}}')
      -- Each arm of the battle tents' counters ends where it does in the picture
      change('em_tent_counter_left', '{{1,6,50,6,true,0},{6,12,53,6,true,0},{12,24,56,6,true,0},{15,32,15,6,true,0},{24,56,56,6,true,44},{24,56,69,2,true,63,nil,nil,true},{56,64,56,6,true,44}}')
      -- The Battle Dome's have a panel on the inside
      change('em_tent_counter_right', '{{0,40,56,6,true,44},{40,52,56,6,true,0},{52,58,53,6,true,0},{58,63,50,6,true,0},{32,49,15,6,true,0}}')
      change('em_dome_counter_w', '{{0,16,56,7,true,0,nil,nil,true},{0,32,56,7,true,48,nil,nil,true},{16,24,47,3,true,8}}')
      change('em_dome_counter_e', '{{16,32,56,7,true,0,nil,nil,true},{0,32,56,7,true,48,nil,nil,true},{8,16,47,3,true,8}}')
      local extra = {
        -- May's television, switched off
        '{"em_may_tv_off","brendans_mays_house",{{2},{691}},{{0,16,3,20,true,-3,11}},{513},nil,20,nil,{lift=0}},',
        -- The Exchange Service Corner's middle shelf and its counter, whose sides are as high as its front
        '{"em_exchange_shelf","battle_frontier",{{776,777,778},{784,785,786}},{{0,48,7,24,true,1,0,nil,true}},{953},nil,24,nil,{lift=0,maxH=28}},',
        '{"em_exchange_side_w","battle_frontier",{{752},{902},{902},{902},{902},{1016}},{{0,16,85,10,true,8,nil,nil,true}},{953},nil,10,nil,{lift=0}},',
        '{"em_exchange_side_e","battle_frontier",{{754},{902},{902},{902},{902},{1020}},{{0,16,85,10,true,8,nil,nil,true}},{953},nil,10,nil,{lift=0}},',
        '{"em_exchange_front","battle_frontier",{{1010}},{{0,16,5,10,true,-4,nil,nil,true}},{953},nil,10,nil,{lift=0}},',
        -- The low blocks in Mossdeep's gym have the wall's colours, but they are no walls
        '{"em_mossdeep_block","mossdeep_gym",{{532}},{{0,16,10,5,true,0,nil,nil,true}},{522},nil,5,nil,{lift=0}},',
        -- The machine in this lounge stands in front of the wall
        '{"em_lounge_machine","battle_frontier",{{917},{2},{933}},{{0,16,20,19,true,14,nil,nil,true}},{968,969},nil,19,nil,{lift=0}},',
        -- The low walls in Lilycove's fan club, each with something in front of it
        '{"em_fan_wall_w","generic_building",{{777,763,764},{771,771,772},{643,644,780},{651,652,548}},{{0,47,21,24,true,10,nil,nil,true},{1,31,58,4,false,41,nil,nil,true}},{547,548,569},nil,24,nil,{lift=0,maxH=24}},',
        '{"em_fan_wall_e","generic_building",{{762,763,763},{770,771,771},{778,616,617},{549,624,625}},{{1,48,21,24,true,10,nil,nil,true},{17,31,40,15,true,33},{33,47,40,15,true,33}},{547,548,569},nil,24,nil,{lift=0,maxH=24}},',
        -- One of the Trick House's jars stands right at the wall
        '{"em_trick_pot_215","trick_house_puzzle",{{533}},{{1,15,6,9,true,0,nil,"disc"}},{528},nil,9,nil,{lift=0}},',
        -- The partitions between the counters upstairs in a Pokémon Center: from the wall to the machine at their end
        '{"em_center_link_wall_a","pokemon_center",{{575},{583},{591},{731},{739}},{{1,15,55,16,true,10,nil,nil,true},{2,14,72,6,true,71},{1,15,59,11,true,56,nil,nil,nil,nil,6}},{514,531,523},nil,16,32,{lift=0,maxH=32}},',
        '{"em_center_link_wall_b","pokemon_center",{{575},{583},{591},{730},{738}},{{1,15,55,16,true,10,nil,nil,true},{2,14,72,6,true,71},{1,15,59,11,true,56,nil,nil,nil,nil,6}},{514,531,523},nil,16,32,{lift=0,maxH=32}},',
        '{"em_center_link_wall_pc","pokemon_center",{{575},{583},{678},{4},{694}},{{1,15,39,16,true,10,nil,nil,true},{0,16,63,5,true,57},{0,16,47,9,true,48,nil,"card",nil,nil,5}},{514,531,523},nil,16,32,{lift=0,maxH=32}},',
        -- The Trick House's doors are one block high
        '{"em_trick_door","trick_house_puzzle",{{617}},{{0,16,2,13,true,0,nil,nil,true}},{520},nil,13,nil,{lift=0}},',
        -- The screen in the Hall of Fame stands out from the wall
        '{"em_hof_screen","cable_club",{{720,721,721,722,723},{728,729,729,730,731},{736,737,737,738,739}},{{8,72,23,24,true,21,nil,nil,true}},{758},nil,24,nil,{lift=0,maxH=24}},',
        -- The stairs' hut on the department store's roof
        '{"em_store_roof_hut","shop",{{590,591,565},{598,599,573},{606,607,581}},{{0,48,15,32,true,0,nil,nil,true}},{586},nil,32,nil,{lift=0,maxH=32}},',
        -- Lanette's other shelves, with other things in front of them, and the box on top of one
        '{"em_lan_shelf_232","lab",{{536,537},{544,545},{552,562}},{{0,32,2,21,true,0,nil,nil,true},{0,15,34,12,true,25},{17,31,39,8,true,32}},{514},nil,21,nil,{lift=0,maxH=30}},',
        '{"em_lan_shelf_23A","lab",{{536,537},{544,545},{552,570},{562,578}},{{0,32,2,21,true,0,nil,nil,true},{0,15,34,12,true,25},{17,31,47,16,true,32},{1,15,55,8,true,48}},{514},nil,21,nil,{lift=0,maxH=30}},',
        '{"em_lan_low_shelf","lab",{{566,549},{556,557},{564,565}},{{0,32,26,20,true,5,nil,nil,true,nil,nil,{2,20}},{8,23,8,7,true,2,nil,nil,nil,nil,20}},{514},nil,20,nil,{lift=0}},',
      }
      t, n = t:gsub('({"em_lab_low_shelf_236")', function(line) return table.concat(extra, '\n') .. '\n' .. line end)
      assert(n == 1, 'the voxel mod has changed: em_lab_low_shelf_236')
      -- The ring in Dewford's gym ends where its steps do
      change('em_dewford_ring', '{{1,63,8,7,true,0},{1,6,1,6,true,0,nil,nil,nil,nil,7},{58,63,1,6,true,0,nil,nil,nil,nil,7}}')
      -- The ropes hang between thin posts
      for mid = 0x2DB, 0x2E0 do change(('em_dome_rope_%X'):format(mid), '{{0,16,0,15,true,0,13,"card"}}') end
      -- The game corner's prize counter reaches back to the wall under its roof (`KIOSK`)
      change('em_mgc_prize_counter', '{{0,16,26,12,true,0,0,nil,true,[16]=true},{96,112,26,12,true,0,0,nil,true,[16]=true},{16,96,26,12,true,14,nil,nil,true}}')
      -- The half door in Mossdeep's counter stands shut
      change('em_mgc_bench', '{{0,48,9,4,false,-3,nil,nil,true},{64,112,9,4,false,-3,nil,nil,true},{48,64,0,11,true,0,nil,nil,true}}')
      -- The beach house's machine stands on a table
      change('em_seashore_stool', '{{0,16,24,3,true,16,nil,nil,true,nil,4},{1,5,27,4,true,25,nil,nil,true},{11,15,27,4,true,25,nil,nil,true},{2,14,3,19,true,1,nil,nil,true,nil,7}}')
      t, n = t:gsub('({"em_seashore_stool","seashore_house",){{551}}(.-){556,530,542},nil,8,', '%1{{543},{551}}%2{556,530,542,522,514},nil,4,')
      assert(n == 1, 'the voxel mod has changed: em_seashore_stool')
      -- The urns in the Battle Tower's battle rooms stand on those rooms' own yellow floor
      t, n = t:gsub('({"em_tower_bin_%x+","battle_frontier",.-},){512,513,514,515,516},nil,16', '%1{570,571,572,512,513,514,515,516},nil,16')
      assert(n == 4, 'the voxel mod has changed: em_tower_bin')
      -- The Battle Dome's screens stand on the end of the counter
      for _, name in ipairs({'em_dome_capsule_392', 'em_dome_capsule_393'}) do
        change(name, '{{0,16,24,7,true,16,nil,nil,true},{1,15,6,18,true,4,nil,nil,true,nil,7}}')
      end
      -- The lab's computers stand on the desk, which goes on behind them, without the floor's colour on top
      for _, name in ipairs({'em_lab_side_desk_230', 'em_lab_side_desk_23B'}) do
        change(name, '{{0,16,39,7,false,16},{0,16,15,7,true,9,nil,nil,nil,nil,nil,{4,39}},{1,15,8,7,true,1,nil,nil,nil,nil,7,{4,4}}}')
      end
      -- And Lanette's and the Weather Institute's, two to a desk or one
      local function computers(name, front, wide, ink)
        local width = wide and 32 or 16
        change(name, ('{{0,%d,%d,7,false,16},{0,%d,15,7,true,9,nil,nil,nil,nil,nil,{4,%d}},{1,15,8,7,true,1,nil,nil,nil,nil,7,{4,5}}%s}'):format(
          width, front, width, ink, wide and ',{17,31,8,7,true,1,nil,nil,nil,nil,7,{20,5}}' or ''))
        t, n = t:gsub('({"' .. name .. '"[^\n]-,nil),7},', '%1,7,nil,{lift=0}},')
        assert(n <= 1)
        t = t:gsub('({"' .. name .. '"[^\n]-,nil),17,nil,{lift=0}},', '%1,7,nil,{lift=0}},')
      end
      -- The Battle Pike's statues: a gold head on a column, two blocks tall. The voxel mod took them for armchairs, and lone blocks for cushions
      local count, statues = 0, {}
      t = t:gsub('{"em_pike_%l-_[%x_]+","battle_pike",[^\n]+\n', function(line)
        if not (line:find('_chair_', 1, true) or line:find('_seat_', 1, true) or line:find('_armchair_', 1, true)) then return end
        count = count + 1
        return ''
      end)
      assert(count == 19, 'the voxel mod has changed: the statues of the Battle Pike')
      for _, pair in ipairs({
        {0x204, 0x20C}, {0x205, 0x20D}, {0x206, 0x20C}, {0x214, 0x21C}, {0x216, 0x21E}, {0x224, 0x22C}, {0x225, 0x22C}, {0x2DB, 0x22C}, {0x2DB, 0x2DC},
        {0x31B, 0x22D}, {0x31B, 0x31C}, {0x234, 0x23C}, {0x234, 0x23E}, {0x235, 0x23D}, {0x237, 0x23E}, {0x314, 0x23E}, {0x2DD, 0x2F9}, {0x30D, 0x2F9},
      }) do
        statues[#statues + 1] = ('{"em_pike_statue_%X_%X","battle_pike",{{%d},{%d}},{{2,14,28,4,true,18,nil,nil,true},{3,13,16,12,true,6,nil,nil,true,nil,4},'
          .. '{1,15,13,3,true,1,nil,nil,true,nil,16}},{%s},nil,19,nil,{lift=0}},\n'):format(pair[1], pair[2], pair[1], pair[2],
          pair[1] < 0x210 and '706,724' or '705,729,730,734,736,739,742,832,856,706,724')
      end
      t = t:gsub('}%s*$', function(last) return table.concat(statues) .. last end)
      computers('em_lab_table', 39, true, 36)
      computers('em_lab_table_264', 39, true, 36)
      computers('em_wi_desk', 39, false, 36)
      computers('em_lan_table', 23, true, 21)
      computers('em_lan_appliance', 23, false, 21)
      return t
    end,
  }
  -- Papermon's camera looks down at this angle; a face with this shade is wound the way it faces already
  local lean = math.rad(90 - 48.68)
  E.PALM = isPalm
  -- How many squares of the wood in the same map are to the left of this one, also past the edge of what's built; whether the next square
  -- belongs to it too; and whether it's a single square with another map's wood to its left that ends in a single tree as well. A tree there
  -- would stand only one square from that one.
  local WOOD = {[0x0C6] = true, [0x0C7] = true, [0x0CE] = true}
  local function within(c)
    local m = c.homeMap and HOST.maps['MAP_' .. c.homeMap:sub(4)]
    return m and c.homeX >= 0 and c.homeY >= 0 and c.homeX < m.width and c.homeY < m.height and m
  end
  local function run(cells, c, can, from)
    local first = cells[(c.cx + from) .. ':' .. c.cy]
    local home, k = within(first), 0
    local function same(dx)
      local n = cells[(c.cx + from + dx) .. ':' .. c.cy]
      if n then return can(from + dx, 0) and n.homeMap == first.homeMap and within(n) == home end
      return home and first.homeX + dx >= 0 and first.homeX + dx < home.width and WOOD[home.mid(first.homeX + dx, first.homeY)]
    end
    while k < 512 and same(-k - 1) do k = k + 1 end
    return k, same(1)
  end
  function E.WOOD_ROW(cells, c, can)
    local k, two = run(cells, c, can, 0)
    local left = cells[(c.cx - 1) .. ':' .. c.cy]
    local beside = k == 0 and not two and left and can(-1, 0) and within(left)
    return k, two, beside and run(cells, c, can, -1) % 2 == 0
  end
  -- Whether a mod changed the blocks of this map
  function E.CHANGED(id) return H.raw()[id] and H.raw()[id].from ~= nil end
  function E.LAB(top)
    -- The Weather Institute's walls are built like other rooms'
    if top < 0x250 then return top == 0x209 and top or 0x208, 0x20A end
  end
  local UPPER, LOWER = {[0x206] = true, [0x22B] = true}, {[0x20E] = true, [0x233] = true}
  function E.JOINT(cells, c, z)
    local function beside(set)
      for d = -1, 1, 2 do
        local n = cells[(c.cx + d) .. ':' .. c.cy]
        if n and set[n.mid] then return true end
      end
    end
    -- One that comes from further back goes straight through
    local function through(rows)
      local n = cells[c.cx .. ':' .. (c.cy - rows)]
      return n and n.mid == 0x20C
    end
    if beside(UPPER) and not through(1) then return end
    local from = beside(LOWER) and not through(2) and z + 12 or z
    local s = cells[c.cx .. ':' .. (c.cy + 1)]
    if s and s.mid == 0x214 then return from, z + 44, true end
    if s and s.mid == 0x215 then return from, z + 32 end
    return from, z + 16
  end
  function E.LINE(p, x, y, r, g, b)
    if r * .3 + g * .59 + b * .11 > .4 then return false end
    local ts = p.ts
    for _, mid in ipairs(p.recipe.pixelGround or {}) do
      local u, v = mid % ts.cols * 16 + x % 16, floor(mid / ts.cols) * 16 + y % 16
      if v < ts.rows * 16 then
        local R, G, B, A = ts.imageData:getPixel(u, v)
        local r2, g2, b2, a2 = ts.overImageData:getPixel(u, v)
        if a2 > .5 then R, G, B = r2, g2, b2 end
        if abs(R - r) + abs(G - g) + abs(B - b) < .01 then return false end
      end
    end
    return true
  end
  function E.BEHIND(emit, sample, is, x, z, x0, x1, first, front, h, H, zback, raise)
    local near = z + first + h + raise
    if near - zback < .1 or first > front then return end
    local px, py = floor((x0 + x1) / 2), min(front, first + 1)
    while px < x1 and not is(px, py) do px = px + 1 end
    if px == x1 then return end
    emit({{x + x0, H + .01, zback}, {x + x1, H + .01, zback}, {x + x1, H + .01, near}, {x + x0, H + .01, near}}, sample(px, py), 1)
  end
  -- A part's box stops a pixel short of its dark outline in some of the voxel mod's recipes: it reaches over it here
  function E.REACH(is, part, x0, x1, front, h, W, D)
    if part[8] or part[11] then return x0, x1, front, h end
    local top, last = max(0, part[6] or 0), min(D - 1, front + h)
    local function dark(x, y) return is(x, y) and E.DARK(x, y) end
    local function column(x)
      if x < 0 or x >= W then return end
      local n = 0
      for y = top, last do if dark(x, y) then n = n + 1 end end
      return n > (last - top + 1) * .7
    end
    if not column(x0) and column(x0 - 1) then x0 = x0 - 1 end
    if not column(x1 - 1) and column(x1) then x1 = x1 + 1 end
    local function row(y)
      if y >= D then return end
      local n = 0
      for x = x0, x1 - 1 do if dark(x, y) then n = n + 1 end end
      return n > (x1 - x0) * .7
    end
    if not row(last) and row(last + 1) then h = h + 1 end
    return x0, x1, front, h
  end
  function E.CHAIR(recipe)
    local chairs = CHAIRS['building__' .. (recipe.secondary or '')]
    if not chairs or #recipe.rows ~= 1 or #recipe.rows[1] ~= 1 then return false end
    for _, side in ipairs({'left', 'right', 'back'}) do
      for _, mid in ipairs(chairs[side] or {}) do if mid == recipe.rows[1][1] then return true end end
    end
    return false
  end
  function E.CROWN(recipe, n)
    local room = n == 2 and recipe.name:match('^em_(%a+)_plant')
    if room and BUSHES[room] then
      -- It stands over the middle of its pot, on a short stem
      local pot = recipe.parts[1]
      return {0, 16, 16, 0, true, 1, nil, 'ball', nil, nil, pot[4] + 3, [15] = (pot[6] + pot[3] + 1) / 2 + pot[4]}
    end
  end
  function E.BALL(emit, sample, is, x, z, height, R, px, py, counter, middle)
    local X, Y, Z = x + px, height + R, z + (middle or py + height)
    local s, c = math.cos(lean), math.sin(lean)
    -- The counter's picture has the ball in it too, and that part gets the counter's own colour
    if counter then
      for j = floor(py - R), math.ceil(py + R) - 1 do for i = floor(px - R), math.ceil(px + R) - 1 do
        if (i + .5 - px) ^ 2 + (j + .5 - py) ^ 2 < (R + .8) ^ 2 then
          local a, b = x + i, z + j + height
          emit({{a, height + .05, b}, {a + 1, height + .05, b}, {a + 1, height + .05, b + 1}, {a, height + .05, b + 1}}, sample(px, 4), 1)
        end
      end end
    end
    local function at(u, v)
      local d = math.sqrt(u * u + v * v)
      if d > R then u, v = u * R / d, v * R / d end
      local w = math.sqrt(max(0, R * R - u * u - v * v))
      return {X + u, Y - v * c + w * s, Z + v * s + w * c}
    end
    for j = floor(py - R), math.ceil(py + R) - 1 do for i = floor(px - R), math.ceil(px + R) - 1 do
      local u, v = i - px, j - py
      -- A pixel with a corner inside the outline
      local near = max(0, u, -u - 1) ^ 2 + max(0, v, -v - 1) ^ 2
      if near < R * R - .5 and is(i, j) then emit({at(u, v), at(u + 1, v), at(u + 1, v + 1), at(u, v + 1)}, sample(i, j), P.ROUND) end
    end end
  end
  function HOST.source(rel)
    if not TEXTS[rel] then
      local text = H.read(folder .. '/' .. rel):gsub('\r\n', '\n')
      TEXTS[rel] = EXPOSE[rel] and EXPOSE[rel](text) or text
    end
    return TEXTS[rel]
  end
  function HOST.note() end
  function HOST.progress() end
  function HOST.load() return H.chunk('behaviors', E)() end
  function HOST.atlas(pair)
    local ts = H.Tiles.get(pair)
    local a = assert(loadstring(H.read(H.data .. '/atlas/' .. pair .. '.lua')))()
    return {cols = ts.cols, rows = ts.rows, mids = a.mids, behaviors = a.behaviors, image = ts.imageData, over = ts.overImageData}
  end
  local names = {'NONE', 'TOWN', 'CITY', 'ROUTE', 'UNDERGROUND', 'UNDERWATER', 'OCEAN_ROUTE', 'UNKNOWN', 'INDOOR', 'SECRET_BASE'}
  HOST.maps = setmetatable({}, {__index = function(t, id)
    local raw = H.raw()['EM_' .. id:gsub('^MAP_', '')]
    if not raw then return end
    local w, blocks = raw.width, raw.blocks
    local m = {width = w, height = raw.height, pair = raw.pair, mapType = 'MAP_TYPE_' .. names[raw.mapType + 1]}
    -- What the game repeats past the map's edge
    m.border, m.borderWidth, m.borderHeight = raw.border, raw.borderWidth, raw.borderHeight
    local layout = H.maps()['EM_' .. id:gsub('^MAP_', '')].midLayout
    -- The sea's own block goes where a rock stands
    m.rocks = {}
    local sea = {}
    if raw.pair:sub(1, 9) == 'general__' then
      local function at(x, y) return x >= 0 and y >= 0 and x < w and y < raw.height and bit.band(blocks[y * w + x + 1], 0x3FF) end
      for y = 0, raw.height - 2 do for x = 0, w - 2 do
        local k = ROCKS[at(x, y)]
        -- Elsewhere those numbers are the Battle Factory's wall and the roof of Lilycove's harbor
        if k == ROCKS[0x348] and raw.pair ~= 'general__fallarbor' then k = nil end
        if k and at(x + 1, y) == k[2] and at(x, y + 1) == k[3] and at(x + 1, y + 1) == k[4] then
          m.rocks[#m.rocks + 1] = {x, y, k}
          for j = 0, 1 do for i = 0, 1 do sea[(y + j) * w + x + i] = 0x170 end end
        end
      end end
    end
    -- Lilycove Museum's partitions, whose tops are painted over the wall and the floor behind them: what they hide goes there, and `P.build`
    -- makes them. And a bookshelf in the Fossil Maniac's house that is painted partly on the wall (`SHAPED`).
    local hidden = {}
    m.partitions, m.pines, m.stones, m.mounds, m.signs, m.secrets, m.vines, m.bridges, m.subs, m.flags = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
    m.big, m.mouths, m.wailmer = {}, {}, {}
    local big = BIG[raw.pair]
    for i = 1, w * raw.height do
      local x, y, mid = (i - 1) % w, floor((i - 1) / w), bit.band(blocks[i], 0x3FF)
      if raw.pair == 'general__lavaridge' and mid == 0x2D8 then m.pines[#m.pines + 1] = {x, y} end
      if raw.pair == 'general__lavaridge' and (mid == 0x2C0 or mid == 0x2C2 or mid == 0x2CE) then m.pines[#m.pines + 1] = {x, y + 1, true} end
      if raw.pair == 'general__lilycove' then
        if WAILMER[mid] then m.wailmer[#m.wailmer + 1] = {x, y, mid} end
        if mid == 0x290 or mid == 0x291 then hidden[i - 1] = 0x1BE
        elseif mid == 0x298 or mid == 0x299 or mid == 0x2A0 or mid == 0x2A1 then hidden[i - 1] = 0x170 end
      end
      local middle, open
      if raw.pair == 'general__lavaridge' then middle, open = Made.mound(function(a, b) return bit.band(blocks[(y + b) * w + x + a + 1] or 0, 0x3FF) end) end
      if middle then
        m.mounds[#m.mounds + 1] = {x = x, z = y, pair = raw.pair, middle = middle}
        -- The block with the top of the mouth stays: the arch in the cliff below is made from it
        for j = 0, 1 do for a = 0, 2 do if j == 0 or a ~= 1 or not open then hidden[(y + j) * w + x + a] = 0x271 end end end
      end
      if Made.isSub(raw.pair, mid) then
        m.subs[#m.subs + 1] = {x = x, z = y}
        for j = 0, 2 do for a = 0, 3 do hidden[(y + j) * w + x + a] = Made.SUB_FLOOR end end
      end
      if big and big[mid] then hidden[i - 1] = big[mid] end
      if big and big.root[mid] then m.big[#m.big + 1] = {x + big.root[mid], y} end
      local cave = raw.pair:sub(1, 9) == 'general__' and (mid == 0x0A7 and 0x07C or (CAVES[raw.pair] or {})[mid])
      if cave then m.mouths[#m.mouths + 1] = {x, y, cave, mid} end
      -- The game's level 15: whoever comes keeps the level they had, on the bridge or below it
      if bit.rshift(blocks[i], 12) == 15 then m.bridges[#m.bridges + 1] = {x, y} end
      if SECRET[mid] and raw.pair:sub(1, 9) == 'general__' then m.secrets[#m.secrets + 1] = {x, y} end
      -- The fence beside Verdanturf's Mart, for which the voxel mod puts up a tower, is the common one that runs north
      if raw.pair == 'general__mauville' and (mid == 0x3B0 or mid == 0x34E or mid == 0x323) then hidden[i - 1] = 0x140 end
      if raw.pair == 'general__battle_frontier_outside_west' then
        if mid == Made.FLAG then
          m.flags[#m.flags + 1] = {x = x, z = y, pair = raw.pair}
          for j = 0, 1 do for a = 0, 1 do hidden[(y + j) * w + x + a] = Made.SEA end end
        -- The voxel mod's dome is whole, and would get a house's roof as well from the tip of its picture
        elseif mid >= 0x279 and mid <= 0x27E then hidden[i - 1] = mid == 0x279 and 0x272 or 0x001 end
      end
      if Made.isVine(raw.pair, mid) then m.vines[#m.vines + 1] = {x = x, z = y, pair = raw.pair, mid = mid} end
      local under = Made.gymSign(raw.pair, mid, bit.band(blocks[i + w] or 0, 0x3FF))
      if under then
        m.signs[#m.signs + 1] = {x = x, z = y, pair = raw.pair, mid = mid, below = bit.band(blocks[i + w], 0x3FF)}
        hidden[i - 1], hidden[i - 1 + w] = under, under
      end
      -- Those railings stand there themselves. The same blocks are the road's corners where no stairs are beside them
      if raw.pair == 'general__mauville' and STAIR_SIDES[mid] and (bit.band(blocks[i - 1] or 0, 0x3FF) == 0x2D4 or bit.band(blocks[i + 1] or 0, 0x3FF) == 0x2D4) then
        hidden[i - 1] = STAIR_SIDES[mid]
      end
      if Made.isStone(raw.pair, mid) then m.stones[#m.stones + 1] = {x = x, z = y, pair = raw.pair, mid = mid} end
      if raw.pair == 'building__lilycove_museum' and mid == 0x204 and bit.band(blocks[i + w] or 0, 0x3FF) == 0x20C then
        local from = y
        while from > 0 do
          local up = bit.band(blocks[(from - 1) * w + x + 1], 0x3FF)
          if up ~= 0x211 and up ~= 0x212 and up ~= 0x28B then break end
          from = from - 1
        end
        m.partitions[#m.partitions + 1] = {x = x, from = from, to = y}
        for j = from, y + 2 do hidden[j * w + x] = j == 0 and 0x20B or j == 1 and 0x213 or j == 2 and 0x203 or 0x202 end
      elseif id == 'MAP_ROUTE114_FOSSIL_MANIACS_HOUSE' then
        if mid == 0x316 or mid == 0x317 then hidden[i - 1] = 0x21D elseif mid == 0x2AE or mid == 0x2AF then hidden[i - 1] = 0x221 end
      end
    end
    -- The voxel mod's height maps raise some rocks out of the sea
    local levels = #m.rocks > 0 and P.levels()['EM_' .. id:gsub('^MAP_', '')]
    if levels then
      local tokens = {}
      for token in levels[3]:gmatch('%S+') do tokens[#tokens + 1] = token end
      for _, rock in ipairs(m.rocks) do
        local x, y = rock[1], rock[2]
        local beside
        for _, d in ipairs({{-1, 0}, {2, 0}, {0, 2}, {0, -1}}) do
          local u, v = x + d[1], y + d[2]
          local height = u >= 0 and v >= 0 and u < w and v < raw.height and not sea[v * w + u] and tonumber(tokens[v * w + u + 1])
          if height and (not beside or height < beside) then beside = height end
        end
        if beside then
          for j = 0, 1 do for i = 0, 1 do tokens[(y + j) * w + x + i + 1] = tostring(beside) end end
        end
      end
      levels[3] = table.concat(tokens, ' ')
    end
    local trees = raw.pair:sub(1, 9) == 'general__' and TREES or ROOMS[raw.pair] or {}
    local floors = id:find('TRAINER_HILL_%dF$') and HILL.plain or raw.pair == 'building__mauville_gym' and Made.COIL_FLOOR
      or Made.stoneFloor(raw.pair) or NONE
    local pines = raw.pair == 'general__lavaridge' and PINES or raw.pair == 'general__fortree' and FORTREE or NONE
    function m.mid(x, y)
      if sea[y * w + x] then return sea[y * w + x] end
      if hidden[y * w + x] then return hidden[y * w + x] end
      local mid = bit.band(blocks[y * w + x + 1], 0x3FF)
      -- A small tree cut off by the map's south edge gets its root there, so that it's whole
      if y == raw.height - 1 and (mid == 0x0C6 or mid == 0x0C7) and trees == TREES then return 0x016 end
      if y == raw.height - 1 and mid == 0x239 and raw.pair == 'general__dewford' then return 0x124 end
      -- The shop's tables stand in its corners
      if id == 'MAP_FORTREE_CITY_DECORATION_SHOP' and (mid == 0x3ED or mid == 0x3EF) then return mid end
      -- One of Trainer Hill's challenges is a room in the dark, where the voxel mod would put up walls as around a map
      if mid == 0x208 and floors == HILL.plain and x < w - 1 and y > 4 and y < raw.height - 1 then return 0x001 end
      return trees[mid] or pines[mid] or floors[mid] or mid
    end
    -- The voxel mod reads the engine's own codes, where 7 is solid, not the map's two bits: every wall and piece of furniture hangs on it
    -- A secret base's rock is seen from above, and as walls the voxel mod would leave out all but their fronts
    local seenFromAbove = raw.pair:sub(1, 11) == 'secret_base'
    function m.coll(x, y)
      if sea[y * w + x] or hidden[y * w + x] and y > 1 then return 0 end
      local own = bit.band(blocks[y * w + x + 1], 0x3FF)
      -- Ground with a glint on it is ground where nobody gets to as well, and no rock
      if pines == PINES and (PINES[own] or own == 0x312 or own == 0x313) then return 0 end
      local code = layout:collAt(x, y)
      -- A cabin's door is part of its wall, though it can be walked into
      if raw.pair:sub(-11) == 'inside_ship' and bit.band(blocks[y * w + x + 1], 0x3FF) == 0x297 then return 7 end
      return seenFromAbove and code == 7 and 1 or code
    end
    function m.elev(x, y)
      if sea[y * w + x] then return 1 end
      local level = bit.rshift(blocks[y * w + x + 1], 12)
      -- No level of its own, as doormats and furniture have, isn't a level below the room's
      return level == 0 and raw.pair == 'building__generic_building' and 3 or level
    end
    rawset(t, id, m)
    return m
  end})
  return H.chunk('voxelhost', E)(HOST), E
end

-- Papermon's models, which its own maps place by FireRed's tile numbers
local function models(module)
  local env = setmetatable({}, {__index = _G})
  local function peek(name, extra, change)
    local text = H.read(H.folder .. '/' .. name .. '.lua'):gsub('return %w+%s*$', '') .. extra
    if change then text = change(text) end
    return assert(loadstring(text, '@papermon/' .. name .. '.lua'))(nil, module)
  end
  local canopy = peek('canopy', 'return {pines=pines,broad=broadLeaf,hash=hash}')
  -- Leaves are lit as greenery, which turns ash blue. The trees under ash are the same shape, lit like anything else.
  canopy.ashen = {}
  for n, pine in ipairs(canopy.pines) do
    canopy.ashen[n] = function(m)
      pine(m)
      for _, v in ipairs(m.vertices) do if v[9] == 1 then v[9] = 0 end end
    end
  end
  local cover = peek('groundcover', 'return {grass=grass,shrub=shrub,blossom=blossom}')
  -- It finds a flower by its middle, the brightest of its red pixels. Emerald's have a dark red middle and pale petals.
  cover.dark = peek('groundcover', 'return blossom', function(text)
    local a, b, c
    text, a = text:gsub('light=r%+g%*2%+b', 'light=-(r+g*2+b)')
    text, b = text:gsub('local best=%-1(%s)', 'local best=-math.huge%1')
    -- And its leaves' two greens from fixed places, where Emerald has petals
    text, c = text:gsub('local leaf,shade=', 'local leaf,shade=t.leaf,t.shade --')
    assert(a == 1 and b == 1 and c == 1, "Papermon's flowers have changed")
    return text
  end)
  -- Nor has it blue or yellow ones: there the caller names the petals' colours, and the brightest of each flower's
  cover.hued = peek('groundcover', 'return blossom', function(text)
    local a, b, c
    text, a = text:gsub('if r>g%+36 and r>b%+25 then', 'if t.petals[c] then')
    text, b = text:gsub('light=r%+g%*2%+b', 'light=t.middles[c] and 1 or 0')
    text, c = text:gsub('local leaf,shade=', 'local leaf,shade=t.leaf,t.shade --')
    assert(a == 1 and b == 1 and c == 1, "Papermon's flowers have changed")
    return text
  end)
  -- Papermon's orange chair, in the colours of Emerald's
  local seats = {}
  for pair, chairs in pairs(CHAIRS) do
    seats[pair] = peek('seating', 'return S', function(text)
      local a, b
      text, a = text:gsub('local red={pad=0x%x+,leg=0x%x+}', 'local red={pad=' .. chairs.pad .. ',leg=' .. chairs.leg .. '}')
      text, b = text:gsub('local blue={pad=0x%x+', 'local blue={pad=' .. chairs.pad)
      assert(a == 1 and b == 1, "Papermon's chairs have changed")
      return text
    end)
  end
  return canopy, cover, seats
end

local EMPTY = {}
-- Rock and low walls seen from above, with floor on more than one side: {how high they stand, the floor's block, the blocks the floor shows
-- through at the edges, blocks the voxel mod makes already}
local LOW = {
  -- From `made` on they are decorations, which the voxel mod has shapes for, but for those that hang on the wall
  secret_base = {high = 16, floor = 0x20A, made = 0x224, wall = {0x2D1, 0x2D3, 0x2D5, 0x2D7, 0x283, 0x286, 0x2E1, 0x2E3, 0x2F1, 0x2F3, 0x31C, 0x31D, 0x31E, 0x31F, 0x324, 0x325, 0x326,
    0x327, 0x32C, 0x32D, 0x32F, 0x330, 0x331, 0x332, 0x333, 0x334}, open = {0x20A, 0x221, 0x214, 0x20E, 0x204, 0x220, 0x222, 0x223}, edges = {0x205, 0x207, 0x209, 0x20B, 0x20D, 0x20F}},
  building__battle_pyramid = {high = 4, floor = 0x28D, open = {0x28D, 0x28E}, edges = {}},
  EM_NEW_MAUVILLE_ENTRANCE = {high = 16, floor = 0x3D0, open = {0x3D0, 0x3CE, 0x3CF, 0x3C7, 0x2C3, 0x2C4, 0x2C5, 0x2CB, 0x2CC, 0x2CD}, edges = {}},
}
-- Rooms with one wall behind another, two blocks high each: {the back one's first column, its last, the row of floor the front one's foot meets}
local BEHIND = {
  EM_MT_PYRE_4F = {{0, 6, 6}},
  EM_MT_PYRE_5F = {{6, 12, 6}},
}
-- Rooms whose back wall steps forward, or is taller than the voxel mod's two blocks: {first column, last column, the row of floor its
-- foot meets, how many rows of the picture it stands}. What the picture has above those rows is the wall's top. `plain` names the
-- block behind furniture where no bare one can be seen, `y` the height of the floor the wall stands on, `clip` how many pixels at
-- the top of the picture are empty.
local WALLS = {
  EM_LITTLEROOT_TOWN_BRENDANS_HOUSE_1F = {{0, 6, 2, 2}, {7, 10, 3, 2}},
  EM_LITTLEROOT_TOWN_MAYS_HOUSE_1F = {{0, 3, 3, 2}, {4, 10, 2, 2}},
  EM_MAUVILLE_CITY_GAME_CORNER = {{0, 17, 2, 2}, {18, 21, 3, 2}},
  EM_RUSTBORO_CITY_DEVON_CORP_1F = {{0, 2, 5, 2}, {3, 8, 2, 2}, {9, 12, 5, 2}, {13, 15, 2, 2}, {16, 18, 5, 2}},
  EM_LILYCOVE_CITY_CONTEST_HALL = {{0, 4, 8, 4}, {5, 9, 6, 4}, {10, 40, 4, 4}, {41, 45, 6, 4}, {46, 50, 8, 4}},
  EM_LILYCOVE_CITY_LILYCOVE_MUSEUM_2F = {{0, 3, 3, 2}, {4, 17, 2, 2}, {18, 21, 3, 2}},
  EM_SLATEPORT_CITY_POKEMON_FAN_CLUB = {{0, 13, 2, 2}, clip = 8},
  EM_BATTLE_FRONTIER_BATTLE_DOME_LOBBY = {{0, 22, 5, 5}},
  EM_BATTLE_FRONTIER_BATTLE_FACTORY_LOBBY = {{0, 18, 5, 5}},
  EM_BATTLE_FRONTIER_BATTLE_ARENA_LOBBY = {{0, 15, 3, 3}, y = 8},
  EM_BATTLE_FRONTIER_BATTLE_ARENA_BATTLE_ROOM = {{0, 15, 3, 3}},
}
WALLS.EM_EVER_GRANDE_CITY_CHAMPIONS_ROOM = {{0, 4, 4, 4}, {5, 7, 3, 3}, {8, 12, 4, 4}}
WALLS.EM_BATTLE_FRONTIER_BATTLE_PALACE_LOBBY = {{0, 24, 5, 5}}
-- The pyramid's back wall is on its upper floor, and its pillars stand a block in front of it
WALLS.EM_BATTLE_FRONTIER_BATTLE_PYRAMID_LOBBY = {{0, 1, 4, 4}, {2, 2, 6, 6}, {3, 11, 4, 4}, {12, 12, 6, 6}, {13, 14, 4, 4}, y = 48, deck = true}
WALLS.EM_BATTLE_FRONTIER_RANKING_HALL = {{3, 4, 7, 3}, {5, 11, 5, 3}, {12, 13, 7, 3}, {14, 18, 9, 3}, {19, 20, 7, 3}, {21, 22, 4, 3}, {23, 29, 3, 3},
  {30, 31, 4, 3}, {32, 33, 7, 3}, {34, 38, 9, 3}, {39, 40, 7, 3}, {41, 47, 5, 3}, {48, 49, 7, 3}}
WALLS.EM_LILYCOVE_CITY_DEPARTMENT_STORE_ELEVATOR = {{0, 4, 3, 3}, clip = 8}
WALLS.EM_SLATEPORT_CITY_OCEANIC_MUSEUM_1F = {{0, 19, 2, 2}}
WALLS.EM_BATTLE_FRONTIER_BATTLE_TOWER_MULTI_CORRIDOR = {{0, 16, 2, 2}}
WALLS.EM_TRADE_CENTER = {{0, 11, 3, 3}, clip = 8}
WALLS.EM_BATTLE_COLOSSEUM_2P = {{0, 13, 3, 3}, clip = 8}
WALLS.EM_BATTLE_COLOSSEUM_4P = WALLS.EM_BATTLE_COLOSSEUM_2P
WALLS.EM_RECORD_CORNER = {{3, 16, 2, 2}}
-- Rooms with an empty corner at the back, where the voxel mod's wall further in would hang at the very back: how many blocks high the picture of
-- that wall is, or 0 where there is none
local INNER = {EM_TRAINER_HILL_ENTRANCE = 1, EM_TRAINER_HILL_1F = 2, EM_TRAINER_HILL_2F = 2, EM_TRAINER_HILL_3F = 2, EM_TRAINER_HILL_4F = 2,
  EM_MAUVILLE_CITY_GYM = 2, EM_PETALBURG_CITY_GYM = 2, EM_MT_PYRE_1F = 2, EM_ROUTE110_TRICK_HOUSE_CORRIDOR = 2,
  EM_MOSSDEEP_CITY_GYM = 0, EM_BATTLE_FRONTIER_BATTLE_ARENA_CORRIDOR = 0, EM_SS_TIDAL_CORRIDOR = 0, EM_ABANDONED_SHIP_ROOMS_1F = 0,
  EM_ABANDONED_SHIP_ROOMS2_B1F = 0, EM_ABANDONED_SHIP_HIDDEN_FLOOR_ROOMS = 0}
-- Rooms whose pictures are black past their slanted corners: {how much of the first and last blocks is black too, how deep a corner is at the
-- side, how much less for each pixel towards the middle}
local SLANTED = {EM_TRADE_CENTER = {8, 8, .5}, EM_BATTLE_COLOSSEUM_2P = {8, 8, .5}, EM_BATTLE_COLOSSEUM_4P = {8, 8, .5}, EM_RECORD_CORNER = {8, 8, .5},
  EM_UNION_ROOM = {0, 8, .5}, EM_EVER_GRANDE_CITY_CHAMPIONS_ROOM = {0, 46, 1}}
-- Rooms with black beside their walls, against the dark blue round the room
local BLACK = {EM_BATTLE_FRONTIER_RANKING_HALL = true, EM_MAUVILLE_CITY_GYM = true, EM_MOSSDEEP_CITY_GYM = true, EM_EVER_GRANDE_CITY_HALL_OF_FAME = true,
  EM_TRAINER_HILL_1F = true, EM_TRAINER_HILL_2F = true, EM_TRAINER_HILL_3F = true, EM_TRAINER_HILL_4F = true}
WALLS.EM_BATTLE_FRONTIER_LOUNGE1 = {{0, 8, 2, 2}, plain = {[1] = 0x3C5}}
for _, who in ipairs({'SIDNEYS', 'PHOEBES', 'GLACIAS', 'DRAKES'}) do WALLS['EM_EVER_GRANDE_CITY_' .. who .. '_ROOM'] = {{0, 12, 3, 3}} end
for n = 1, 5 do WALLS['EM_EVER_GRANDE_CITY_HALL' .. n] = {{0, 10, 3, 3}, y = 24} end
WALLS.EM_BATTLE_FRONTIER_BATTLE_PIKE_CORRIDOR = {{0, 13, 4, 4}, plain = {[3] = 0x2B9}}
WALLS.EM_BATTLE_FRONTIER_BATTLE_PIKE_ROOM_FINAL = {{0, 4, 4, 4}}
for _, room in ipairs({'ROOM_NORMAL', 'ROOM_WILD_MONS', 'THREE_PATH_ROOM', 'LOBBY'}) do WALLS['EM_BATTLE_FRONTIER_BATTLE_PIKE_' .. room] = {{0, 99, 4, 4}, plain = {[3] = 0x2B9}} end
-- How high the stairs in the Elite Four's halls are at a row of the picture: 24 pixels at the platform, none at the way in
local function SLOPE(z, deep) return 24 * (1 - max(0, min(1, (z - 80) / (deep - 80)))) end
local voxel, own, cover, seats
-- Blocks with open sea in them: the small rocks and the boulders in the water, and the far corners of bigger rocks
local AT_SEA = {}
for _, mid in ipairs({0x150, 0x151, 0x158, 0x159, 0x172, 0x174, 0x175, 0x176, 0x17D, 0x17E}) do AT_SEA[mid] = true end
-- Whole stretches of rock whose heights in the voxel mod's height map are a jumble: where they start, and each cell in the map's own words. A dot
-- leaves a cell as it is. Worked out from the blocks, which show where a wall goes up. A stretch that's only in one version of a map also has a
-- cell and the block that has to be there.
local TERRACES = {
  -- The rock in front of two ways out hid the light that shows them
  EM_MAGMA_HIDEOUT_3F_1R = {{0, 23, [[
    2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2]]}},
  EM_MAGMA_HIDEOUT_3F_3R = {{0, 23, [[
    2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2]]}},
  -- The top of Sky Pillar: two terraces, the wall and the stairs between them, and the tower's own wall below
  EM_SKY_PILLAR_TOP = {{0, 0, [[
    5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5
    5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5
    5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5
    5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5
    5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5
    5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5
    5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5
    5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5
    5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5
    5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5
    5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5
    5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5
    5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5 5
    N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5 N4:5
    N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4 N3:4
    3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3
    3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3
    3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3
    N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3
    N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2
    N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]]}},
  -- The cliffs on both sides lose three steps where the ledge begins. They keep their height along the walls, and the steps by the ledge are higher.
  EM_NAVEL_ROCK_BOTTOM = {
    {0, 12, [[
      W10:11 W9:10 W8:9 W7:8 W6:7 W5:6 W3.5:5 W2:3.5 W1:2 . . . . . E1:2 E2:3.5 E3.5:5 E5:6 E6:7 E7:8 E8:9 E9:10
      W10:11 W9:10 W8:9 W7:8 W5:7 W3:5 W1:3 . . . . . . . . . E1:3 E3:5 E5:7 E7:8 E8:9 E9:10
      W10:11 W9:10 W8:9 W7:8 W5:7 W3:5 W1:3 . . . . . . . . . E1:3 E3:5 E5:7 E7:8 E8:9 E9:10
      W10:11 W9:10 W8:9 W7:8 W5:7 W3:5 W1:3 . . . . . . . . . E1:3 E3:5 E5:7 E7:8 E8:9 E9:10
      W10:11 W9:10 W8:9 W7:8 W5:7 W3:5 W1:3 . . . . . . . . . E1:3 E3:5 E5:7 E7:8 E8:9 E9:10
      W10:11 W9:10 W8:9 W7:8 W5:7 W3:5 W1:3 . . . . . . . . . E1:3 E3:5 E5:7 E7:8 E8:9 E9:10
      W10:11 W9:10 W8:9 W7:8 W5:7 W3:5 W1:3 . . . . . . . . . E1:3 E3:5 E5:7 E7:8 E8:9 E9:10
      W10:11 W9:10 W8:9 W7:8 W5:7 W3:5 W1:3 . . . . . . . . . E1:3 E3:5 E5:7 E7:8 E8:9 E9:10
      W10:11 W9:10 W8:9 W7:8 W5:7 W3:5 W1:3 . . . . . . . . . E1:3 E3:5 E5:7 E7:8 E8:9 E9:10]]},
  },
  -- The sea in the south-west is the one the western half has, not a block higher
  EM_BATTLE_FRONTIER_OUTSIDE_EAST = {
    {0, 28, [[
      N1.5:3 N1.5:3 N1.5:3 N1.5:3 NEi1.5:3
      N0:1.5 N0:1.5 N0:1.5 NEi0:1.5 E1.5:3
      0 0 0 E0:1.5 E1.5:3
      0 0 0 E0:1.5 E1.5:3
      0 0 0 E0:1.5 E1.5:3
      0 0 0 E0:1.5 E1.5:3
      0 0 0 E0:1.5 NEo1.5:3 N1.5:3 N1.5:3 N1.5:3 N1.5:3 N1.5:3 N1.5:3
      0 0 0 NEo0:1.5 N0:1.5 N0:1.5 N0:1.5 N0:1.5 N0:1.5 N0:1.5 N0:1.5
      0 0 0 0 0 0 0 0 0 0 0
      0 0 0 0 0 0 0 0 0 0 0
      0 0 0 0 0 0 0 0 0 0 0]]},
  },
  EM_EVER_GRANDE_CITY = {
    {22, 78, [[
      . 1 .
      NEo0:1 N0:1 NWo0:1]]},
    {19, 76, [[
      . 1 . . . .
      E0:1 1 W0:1 . . .
      NEo0:1 N0:1 NWo0:1 . . .
      . . . . . .]]},
    {27, 72, [[
      . 1 .
      E0:1 1 W0:1
      NEo0:1 N0:1 NWo0:1]]},
  },
  EM_LILYCOVE_CITY = {
    {73, 29, [[
      . 1 .
      E0:1 1 W0:1
      E0:1 1 W0:1
      NEo0:1 N0:1 NWo0:1]]},
  },
  EM_MOSSDEEP_CITY = {
    {0, 34, [[
      1 1 1 1 1 1 1 1 . . . . . . . . . . . . . . . . .
      1 1 1 1 1 1 1 1 1 . . . . . . . . . . . . . . . .
      1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 . . . .
      2 2 2 1 1 1 1 1 1 1 1 1 2 2 2 2 2 2 2 2 1 1 . . .
      2 2 2 2 1 1 1 1 1 1 1 2 2 2 3 3 3 3 2 2 2 1 W0:1 . .
      2 2 2 W1:2 1 1 1 1 1 1 1 E1:2 2 3 3 3 3 3 3 2 W1:2 1 W0:1 . .]]},
    {4, 0, [[
      E0:1 1 1 NEo1:2 N1:2 N1:2 NWo1:2 1 1 1 W0:1
      NEo0:1 N0:1 NEi0:1 1 1 1 1 1 NWi0:1 N0:1 NWo0:1
      . . NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 . .]]},
    {73, 35, [[
      . . . . .
      . . 1 W0:1 .
      . E0:1 1 W0:1 .
      . 1 1 1 .
      E0:1 1 2 2 W0:1]]},
  },
  EM_ROUTE105 = {
    {30, 22, [[
      . . . 1 1 .
      . . 1 1 W0:1 .
      . . E0:1 1 W0:1 .
      . . E0:1 1 W0:1 .
      . . E0:1 1 W0:1 .
      . 1 1 1 W0:1 .
      . E0:1 1 1 W0:1 .
      . E0:1 1 1 W0:1 .
      . E0:1 E1:2 W1:2 W0:1 .
      . E0:1 E1:2 W1:2 W0:1 .
      . E0:1 E1:2 W1:2 1 1
      . E0:1 E1:2 W1:2 1 W0:1
      . E0:1 E1:2 2 W1:2 W0:1
      . E0:1 E1:2 2 W1:2 W0:1
      1 1 E1:2 2 W1:2 W0:1
      E0:1 1 E1:2 NWi1:2 1 W0:1
      E0:1 E1:2 2 W1:2 NWi0:1 NWo0:1
      E0:1 E1:2 2 W1:2 W0:1 .
      E0:1 1 NEi1:2 W1:2 W0:1 .
      NEo0:1 NEi0:1 E1:2 W1:2 W0:1 .
      . E0:1 1 1 W0:1 .
      . E0:1 1 NWi0:1 NWo0:1 .
      . E0:1 1 W0:1 . .
      . E0:1 1 W0:1 . .
      . E0:1 NWi0:1 NWo0:1 . .
      . E0:1 W0:1 . . .
      . E0:1 W0:1 . . .
      . NEo0:1 NWo0:1 . . .]]},
    {29, 7, [[
      . . . . . .
      . . 1 W0:1 . .
      . E0:1 1 W0:1 . .
      . E0:1 1 W0:1 . .
      . E0:1 1 W0:1 . .
      . E0:1 1 W0:1 . .
      . 1 1 W0:1 . .
      E0:1 1 NWi0:1 NWo0:1 . .
      E0:1 1 W0:1 . . .
      E0:1 1 W0:1 . 1 W0:1
      E0:1 NWi0:1 NWo0:1 E0:1 1 W0:1
      E0:1 W0:1 . NEo0:1 N0:1 NWo0:1
      E0:1 W0:1 . . . .
      NEo0:1 NWo0:1 . . . .]]},
    {30, 60, [[
      . . 1 .
      . E0:1 1 W0:1
      . 1 1 W0:1
      E0:1 1 1 W0:1
      E0:1 E1:2 W1:2 W0:1
      E0:1 E1:2 W1:2 W0:1
      E0:1 E1:2 W1:2 W0:1
      E0:1 1 1 W0:1
      E0:1 1 NWi0:1 NWo0:1
      E0:1 1 W0:1 .
      E0:1 NWi0:1 NWo0:1 .
      E0:1 W0:1 . .
      E0:1 W0:1 . .
      NEo0:1 NWo0:1 . .]]},
  },
  EM_ROUTE107 = {
    {9, 14, [[
      1 1 1 1
      NEo0:1 N0:1 NEi0:1 W0:1
      . . NEo0:1 NWo0:1]]},
    {29, 14, [[
      . 1 . .
      E0:1 1 1 .
      NEo0:1 NEi0:1 1 W0:1
      . NEo0:1 NEi0:1 W0:1
      . . NEo0:1 NWo0:1]]},
    {47, 13, [[
      . 1 1 .
      E0:1 1 1 W0:1
      NEo0:1 N0:1 N0:1 NWo0:1]]},
  },
  EM_ROUTE109 = {
    {3, 27, [[
      . . 1 .
      . 1 1 W0:1
      E0:1 1 1 W0:1
      E0:1 1 NWi0:1 NWo0:1
      NEo0:1 N0:1 NWo0:1 .]]},
    {32, 54, [[
      . . 1 .
      . 1 1 W0:1
      E0:1 1 NWi0:1 NWo0:1
      NEo0:1 N0:1 NWo0:1 .]]},
    {36, 22, [[
      . . 1 .
      . 1 1 W0:1
      E0:1 1 NWi0:1 NWo0:1
      E0:1 1 W0:1 .
      NEo0:1 N0:1 NWo0:1 .]]},
  },
  EM_ROUTE124 = {
    {17, 5, [[
      . 1 .
      E0:1 NWi0:1 NWo0:1
      NEo0:1 NWo0:1 .]]},
    {26, 15, [[
      1 1 1
      E0:1 1 W0:1
      NEo0:1 N0:1 NWo0:1]]},
    {2, 1, [[
      . . . 1 . . . . . . . .
      . 1 1 1 W0:1 . . . . . . .
      E0:1 2 2 2 W0:1 . . . . . . .
      E0:1 E1:2 2 W1:2 W0:1 . . . . . . .
      E0:1 E1:2 2 W1:2 1 . . . . . . .
      E0:1 E1:2 2 2 2 W0:1 . . . . . .
      E0:1 E1:2 2 2 W1:2 W0:1 . . . . . .
      E0:1 NEo1:2 NEi1:2 2 W1:2 W0:1 . . . . . .
      NEo0:1 NEi0:1 E1:2 2 W1:2 1 . . . . . .
      . E0:1 NEo1:2 NEi1:2 W1:2 1 W0:1 . . . . .
      . NEo0:1 NEi0:1 NEo1:2 NWo1:2 1 1 . . . . .
      . . NEo0:1 NEi0:1 1 1 1 W0:1 . 1 . .
      . . . NEo0:1 NEi0:1 1 1 W0:1 E0:1 1 1 .
      . . . . E0:1 1 NWi0:1 NWo0:1 E0:1 1 1 W0:1
      . . . . NEo0:1 N0:1 NWo0:1 . NEo0:1 N0:1 N0:1 NWo0:1]]},
    {5, 33, [[
      . 1 1 . . . . . . . . . .
      E0:1 1 1 1 1 1 . . . . . . .
      E0:1 1 1 1 1 1 W0:1 . . . . . .
      NEo0:1 N0:1 NEi0:1 1 1 1 1 1 1 1 1 1 W0:1
      . . NEo0:1 NEi0:1 1 1 1 1 1 1 1 1 W0:1
      . . . NEo0:1 NEi0:1 1 1 1 1 1 1 NWi0:1 NWo0:1
      . . . . NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 .]]},
    {14, 49, [[
      . 1 . .
      E0:1 1 1 .
      E0:1 1 1 W0:1
      NEo0:1 NEi0:1 1 W0:1
      . NEo0:1 N0:1 NWo0:1]]},
    {21, 46, [[
      . . . . . . . . 1 1 1 1 1 1 . . . . . .
      . . . . . 1 . E0:1 1 1 2 2 2 2 1 1 1 . . .
      . . . . E0:1 1 W0:1 E0:1 1 1 E1:2 2 2 2 2 2 2 W0:1 . .
      . . . . NEo0:1 N0:1 NWo0:1 NEo0:1 N0:1 NEi0:1 NEo1:2 N1:2 N1:2 NEi1:2 2 2 W1:2 1 . .
      . 1 1 1 . . . . . NEo0:1 N0:1 N0:1 NEi0:1 NEo1:2 N1:2 N1:2 NWo1:2 1 W0:1 .
      E0:1 2 2 2 W0:1 . . . . . . . NEo0:1 N0:1 NEi0:1 1 1 1 1 .
      E0:1 NEo1:2 NEi1:2 W1:2 W0:1 . . . . . . . . . NEo0:1 N0:1 NEi0:1 1 1 W0:1
      NEo0:1 NEi0:1 NEo1:2 NWo1:2 W0:1 . . . . . . . . . . . E0:1 1 1 W0:1
      . NEo0:1 N0:1 N0:1 NWo0:1 . . . . . . . . . . . NEo0:1 N0:1 N0:1 NWo0:1]]},
    {26, 7, [[
      1 1 1 1
      E0:1 1 1 W0:1
      E0:1 1 1 W0:1
      NEo0:1 NEi0:1 1 W0:1
      . NEo0:1 N0:1 NWo0:1]]},
    {31, 2, [[
      . . . 1 1 1 . . . .
      . . 1 1 1 1 1 . . .
      . 1 2 2 2 2 1 W0:1 . .
      E0:1 1 E1:2 2 2 2 2 W0:1 . .
      E0:1 2 2 3 3 3 W1:2 1 . .
      E0:1 E1:2 3 3 3 W2:3 2 2 W0:1 .
      E0:1 E1:2 E2:3 3 3 W2:3 2 W1:2 1 .
      E0:1 E1:2 E2:3 3 3 W2:3 2 W1:2 1 W0:1
      E0:1 E1:2 NEo2:3 N2:3 N2:3 NWo2:3 NWi1:2 NWo1:2 1 W0:1
      E0:1 NEo1:2 NEi1:2 2 2 NWi1:2 NWo1:2 1 1 W0:1
      E0:1 1 NEo1:2 N1:2 N1:2 NWo1:2 1 1 1 W0:1
      NEo0:1 N0:1 NEi0:1 1 1 1 1 1 1 W0:1
      . . NEo0:1 NEi0:1 1 1 1 NWi0:1 N0:1 NWo0:1
      . . . NEo0:1 N0:1 N0:1 N0:1 NWo0:1 . .]]},
    {32, 72, [[
      . 1 1 1 .
      E0:1 1 1 1 W0:1
      NEo0:1 NEi0:1 1 1 W0:1
      . NEo0:1 N0:1 N0:1 NWo0:1]]},
    {40, 60, [[
      . 1 1 . . .
      E0:1 1 1 W0:1 . .
      E0:1 1 1 1 . .
      E0:1 2 2 2 W0:1 .
      E0:1 E1:2 2 W1:2 W0:1 .
      E0:1 E1:2 2 W1:2 1 .
      E0:1 NEo1:2 NEi1:2 W1:2 1 W0:1
      NEo0:1 NEi0:1 E1:2 W1:2 1 W0:1
      . E0:1 NEo1:2 NWo1:2 NWi0:1 NWo0:1
      . NEo0:1 N0:1 N0:1 NWo0:1 .]]},
    {42, 15, [[
      . . . . . . . 1 1 1 . . . . .
      . . . . . . 1 2 2 2 1 1 . . .
      . . . . 1 1 2 2 2 2 2 2 1 1 .
      . 1 . E0:1 1 1 E1:2 2 2 2 2 W1:2 1 1 W0:1
      E0:1 1 W0:1 E0:1 1 1 NEo1:2 NEi1:2 2 2 NWi1:2 NWo1:2 1 1 W0:1
      NEo0:1 N0:1 NWo0:1 NEo0:1 N0:1 NEi0:1 1 NEo1:2 N1:2 N1:2 NWo1:2 1 1 1 W0:1
      . . . . . NEo0:1 N0:1 NEi0:1 1 1 1 1 NWi0:1 N0:1 NWo0:1
      . . . . . . . NEo0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 . .]]},
    {51, 7, [[
      1 1 1 1 1
      E0:1 2 2 2 W0:1
      E0:1 E1:2 2 W1:2 W0:1
      E0:1 NEo1:2 NEi1:2 W1:2 W0:1
      NEo0:1 NEi0:1 NEo1:2 NWo1:2 W0:1
      . NEo0:1 NEi0:1 1 W0:1
      . . NEo0:1 N0:1 NWo0:1]]},
    {53, 2, [[
      . 1 1 1 .
      E0:1 1 1 1 W0:1
      NEo0:1 N0:1 NEi0:1 1 W0:1
      . . NEo0:1 N0:1 NWo0:1]]},
    {63, 1, [[
      . 1 1 1 . . . . .
      E0:1 1 1 1 1 . . . .
      NEo0:1 NEi0:1 1 1 1 W0:1 . . .
      . NEo0:1 N0:1 N0:1 N0:1 NWo0:1 . 1 .
      . . . . . . E0:1 1 W0:1
      . . . . . . NEo0:1 N0:1 NWo0:1]]},
    {65, 18, [[
      . . . . . . 1 . . . . . . . .
      . . . . . 1 1 W0:1 . . . . . . .
      . . . . E0:1 1 1 1 . . . . . . .
      . . . . E0:1 1 1 1 1 1 . . . . .
      . . . . E0:1 1 1 1 1 1 W0:1 . . . .
      . . . . 1 1 2 2 2 1 1 . . . .
      . . . E0:1 1 2 2 2 2 2 2 1 . . .
      . 1 1 1 1 E1:2 2 2 2 2 W1:2 1 1 1 1
      E0:1 1 1 2 2 2 2 2 2 2 2 2 2 1 1
      E0:1 1 1 E1:2 2 2 2 2 2 2 2 2 2 2 1
      NEo0:1 N0:1 NEi0:1 E1:2 2 2 2 2 2 2 2 2 2 W1:2 1
      . . E0:1 NEo1:2 N1:2 NEi1:2 2 2 2 2 2 2 2 2 2
      . . NEo0:1 N0:1 NEi0:1 E1:2 2 2 2 2 2 2 2 2 W1:2
      . . . . E0:1 NEo1:2 N1:2 NEi1:2 2 2 2 2 2 2 W1:2
      . . . . NEo0:1 N0:1 NEi0:1 E1:2 2 2 2 2 2 2 W1:2
      . . . . . . E0:1 E1:2 2 2 2 2 2 2 W1:2
      . . . . . . E0:1 E1:2 2 2 2 2 2 2 W1:2
      . . . . . . E0:1 NEo1:2 N1:2 NEi1:2 2 2 2 2 W1:2
      . . . . . . NEo0:1 N0:1 NEi0:1 NEo1:2 N1:2 NEi1:2 2 NWi1:2 NWo1:2
      . . . . . . . . NEo0:1 N0:1 NEi0:1 E1:2 2 W1:2 NWi0:1
      . . . . . . . . . . E0:1 E1:2 2 W1:2 W0:1
      . . . . . . . . . . E0:1 E1:2 2 W1:2 W0:1
      . . . . . . . . . . E0:1 NEo1:2 N1:2 NWo1:2 W0:1
      . . . . . . . . . . NEo0:1 N0:1 N0:1 N0:1 NWo0:1]]},
    {68, 73, [[
      . . . . . . 1 1 1 1 1 .
      . . . 1 1 1 1 1 1 1 1 1
      . . E0:1 1 1 1 1 1 1 1 1 1
      . . E0:1 1 1 1 1 1 1 1 1 1
      . . 1 1 2 2 2 2 2 2 2 2
      . E0:1 1 2 2 2 2 2 2 2 2 2
      . 1 1 E1:2 2 2 2 2 2 2 2 2]]},
  },
  EM_ROUTE125 = {
    {4, 36, [[
      . 1 1 1 1 1 1 1 . . .
      1 1 1 2 2 2 2 1 1 1 1
      E0:1 1 1 E1:2 2 2 W1:2 1 1 1 W0:1
      E0:1 1 1 NEo1:2 N1:2 N1:2 NWo1:2 1 1 1 W0:1]]},
    {0, 17, [[
      . . .
      . . .
      . 1 .
      1 1 W0:1
      1 1 W0:1
      N0:1 N0:1 NWo0:1]]},
    {4, 14, [[
      . 1 1 .
      NEo0:1 N0:1 N0:1 NWo0:1]]},
    {11, 11, [[
      1 1 1
      E0:1 1 W0:1
      NEo0:1 N0:1 NWo0:1]]},
    {17, 38, [[
      1 1 1
      E0:1 1 W0:1]]},
    {54, 1, [[
      1 1 1
      E0:1 1 W0:1
      NEo0:1 N0:1 NWo0:1]]},
    {62, 31, [[
      1 1 1
      E0:1 1 W0:1
      NEo0:1 N0:1 NWo0:1]]},
    {0, 25, [[
      1 .
      1 W0:1
      1 W0:1
      1 W0:1
      1 W0:1
      1 W0:1
      1 W0:1
      1 W0:1
      NWi0:1 NWo0:1
      NWo0:1 .]]},
    {16, 0, [[
      . . . . . . 1 1 1 1 1 1 1 1 1 1 1 1 1 1 . . .
      . . . . . . E0:1 1 2 2 2 2 2 2 2 2 2 2 1 W0:1 . . .
      . . . . . . E0:1 1 E1:2 2 2 2 2 2 2 2 2 2 2 W0:1 . . .
      . . . 1 1 1 1 1 E1:2 2 2 2 2 2 2 2 2 2 W1:2 1 1 1 1
      . . . E0:1 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 1 1 W0:1
      . . . E0:1 E1:2 3 3 3 3 3 3 3 3 3 3 3 3 3 3 2 2 2 W0:1
      . . . 1 E1:2 E2:3 3 4 4 4 4 4 4 4 3 3 3 3 W2:3 2 2 W1:2 W0:1
      . . E0:1 2 2 E2:3 3 E3:4 4 4 4 4 4 4 4 4 4 3 3 3 2 W1:2 W0:1
      . . E0:1 E1:2 2 E2:3 3 E3:4 4 4 4 4 4 4 4 4 W3:4 3 3 W2:3 2 W1:2 W0:1
      . . E0:1 E1:2 2 E2:3 3 E3:4 4 4 4 4 4 4 4 4 W3:4 3 3 W2:3 NWi1:2 NWo1:2 W0:1
      . . 1 E1:2 3 3 3 E3:4 4 4 4 4 4 4 4 4 W3:4 3 3 W2:3 W1:2 NWi0:1 NWo0:1
      . E0:1 2 2 E2:3 4 4 4 4 4 4 4 4 4 4 4 W3:4 3 3 W2:3 W1:2 W0:1 .
      . 1 E1:2 2 E2:3 E3:4 4 4 4 4 4 4 4 4 4 NWi3:4 NWo3:4 NWi2:3 N2:3 NWo2:3 W1:2 W0:1 .
      E0:1 2 2 2 E2:3 E3:4 4 4 4 4 4 4 4 4 4 W3:4 3 W2:3 NWi1:2 N1:2 NWo1:2 W0:1 .
      E0:1 E1:2 2 3 3 E3:4 4 4 4 4 4 4 4 4 4 W3:4 3 W2:3 W1:2 1 1 W0:1 .
      E0:1 E1:2 2 E2:3 3 NEo3:4 N3:4 N3:4 NEi3:4 4 4 4 4 4 4 W3:4 3 W2:3 W1:2 1 1 W0:1 .
      E0:1 NEo1:2 NEi1:2 NEo2:3 N2:3 N2:3 NEi2:3 3 NEo3:4 N3:4 N3:4 NEi3:4 4 4 4 W3:4 NWi2:3 NWo2:3 W1:2 1 NWi0:1 NWo0:1 .
      E0:1 1 NEo1:2 N1:2 NEi1:2 2 NEo2:3 N2:3 N2:3 N2:3 NEi2:3 E3:4 4 4 4 W3:4 W2:3 2 W1:2 1 W0:1 . .
      NEo0:1 N0:1 N0:1 NEi0:1 NEo1:2 N1:2 N1:2 N1:2 N1:2 NEi1:2 E2:3 NEo3:4 NEi3:4 4 NWi3:4 NWo3:4 W2:3 2 W1:2 NWi0:1 NWo0:1 . .
      . . . NEo0:1 N0:1 N0:1 N0:1 N0:1 NEi0:1 E1:2 NEo2:3 NEi2:3 NEo3:4 N3:4 NWo3:4 NWi2:3 NWo2:3 NWi1:2 NWo1:2 W0:1 . . .
      . . . . . . . . E0:1 E1:2 2 NEo2:3 N2:3 N2:3 N2:3 NWo2:3 NWi1:2 NWo1:2 1 W0:1 . . .
      . . . . . . . . E0:1 NEo1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 NWo1:2 1 1 W0:1 . . .
      . . . . . . . . NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 . . .]]},
    {42, 4, [[
      . 1 1 .
      E0:1 1 1 W0:1
      NEo0:1 N0:1 N0:1 NWo0:1]]},
    {57, 17, [[
      . 1 1 . . .
      E0:1 1 1 W0:1 . .
      E0:1 1 1 1 . .
      E0:1 2 2 2 W0:1 .
      E0:1 E1:2 2 W1:2 W0:1 .
      E0:1 E1:2 2 W1:2 1 .
      E0:1 NEo1:2 NEi1:2 W1:2 1 W0:1
      NEo0:1 NEi0:1 E1:2 W1:2 1 W0:1
      . E0:1 NEo1:2 NWo1:2 NWi0:1 NWo0:1
      . NEo0:1 N0:1 N0:1 NWo0:1 .]]},
    {60, 8, [[
      . 1 1 1 .
      E0:1 2 2 2 W0:1
      E0:1 NEo1:2 NEi1:2 W1:2 W0:1
      NEo0:1 NEi0:1 NEo1:2 NWo1:2 W0:1
      . NEo0:1 N0:1 N0:1 NWo0:1]]},
  },
  EM_ROUTE126 = {
    {25, 6, [[
      . 1 1 1 .
      E0:1 1 1 1 W0:1
      NEo0:1 NEi0:1 1 1 W0:1
      . NEo0:1 N0:1 N0:1 NWo0:1]]},
    {68, 0, [[
      E0:1 1 2 2 2 2 2 3 3 3 3 3
      E0:1 1 E1:2 2 2 2 3 3 3 3 3 3
      E0:1 1 E1:2 2 2 2 E2:3 3 3 3 3 3
      E0:1 1 E1:2 2 2 3 3 3 3 3 3 3
      E0:1 1 E1:2 2 2 E2:3 3 3 3 3 3 3
      E0:1 1 E1:2 2 2 E2:3 3 3 3 3 3 3
      E0:1 1 NEo1:2 NEi1:2 2 E2:3 3 3 3 3 3 3
      E0:1 1 1 E1:2 2 E2:3 3 3 3 3 3 3
      NEo0:1 NEi0:1 1 E1:2 2 E2:3 3 3 3 3 3 3
      . E0:1 1 E1:2 2 E2:3 3 3 3 3 3 NWi2:3
      . E0:1 1 NEo1:2 NEi1:2 E2:3 3 3 3 3 3 W2:3
      . E0:1 1 1 E1:2 NEo2:3 N2:3 NEi2:3 3 3 3 W2:3
      . E0:1 1 1 E1:2 2 2 E2:3 3 3 NWi2:3 NWo2:3
      . E0:1 1 1 E1:2 2 2 NEo2:3 N2:3 N2:3 NWo2:3 2
      . NEo0:1 N0:1 NEi0:1 E1:2 2 2 2 2 2 2 2
      . . . E0:1 NEo1:2 N1:2 NEi1:2 2 2 2 2 2
      . . . NEo0:1 N0:1 NEi0:1 E1:2 2 2 2 2 2
      . . . . . E0:1 NEo1:2 N1:2 NEi1:2 2 2 2
      . . . . . NEo0:1 N0:1 NEi0:1 E1:2 2 2 2
      . . . . . . . E0:1 NEo1:2 N1:2 NEi1:2 2
      . . . . . . . NEo0:1 N0:1 NEi0:1 NEo1:2 N1:2
      . . . . . . . . . NEo0:1 N0:1 NEi0:1
      . . . . . . . . . . . E0:1
      . . . . . . . . . . . E0:1
      . . . . . . . . . . . E0:1
      . . . . . . . . . . . E0:1
      . . . . . . . . . . . E0:1
      . . . . . . . . . . . E0:1
      . . . . . . . . . . . NEo0:1]]},
    {74, 22, [[
      1 1 1
      E0:1 1 W0:1
      NEo0:1 N0:1 NWo0:1]]},
    {44, 0, [[
      E0:1 1 W0:1 . 1 1 1 . . 1 .
      NEo0:1 N0:1 NWo0:1 E0:1 1 1 1 W0:1 NEo0:1 N0:1 NWo0:1
      . . . NEo0:1 NEi0:1 1 1 1 . . .
      . . . . NEo0:1 NEi0:1 1 1 W0:1 . .
      . . . . . NEo0:1 N0:1 N0:1 NWo0:1 . .]]},
  },
  EM_ROUTE128 = {
    {91, 29, [[
      1 1 1 1 1 1 1 1 . . . . . . . . . . . . .
      E0:1 2 2 2 2 2 1 1 1 1 1 . . . . . . . . . .
      E0:1 NEo1:2 NEi1:2 2 2 2 2 2 2 2 1 1 1 1 1 1 1 1 . . .
      NEo0:1 NEi0:1 NEo1:2 N1:2 NEi1:2 2 2 2 2 2 2 2 2 2 2 1 1 1 1 . .
      . NEo0:1 N0:1 NEi0:1 NEo1:2 NEi1:2 2 2 2 2 2 2 2 2 2 2 2 1 1 1 1
      . . . E0:1 1 NEo1:2 N1:2 N1:2 N1:2 N1:2 NEi1:2 2 2 2 2 NWi1:2 NWo1:2 1 NWi0:1 N0:1 NWo0:1
      . . . NEo0:1 N0:1 N0:1 N0:1 N0:1 NEi0:1 1 NEo1:2 N1:2 N1:2 N1:2 N1:2 NWo1:2 1 NWi0:1 NWo0:1 . .
      . . . . . . . . NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 . . .]]},
    {19, 19, [[
      . . 1 .
      . E0:1 1 W0:1
      . 1 1 W0:1
      E0:1 1 1 W0:1
      E0:1 2 2 W0:1
      E0:1 E1:2 W1:2 W0:1
      E0:1 1 1 W0:1
      NEo0:1 NEi0:1 1 W0:1
      . E0:1 1 W0:1
      . E0:1 NWi0:1 NWo0:1
      . NEo0:1 NWo0:1 .]]},
    {24, 31, [[
      . . . .
      E0:1 W0:1 . .
      E0:1 1 . .
      E0:1 1 W0:1 .
      E0:1 1 W0:1 .
      NEo0:1 NEi0:1 W0:1 .
      . E0:1 1 .
      . NEo0:1 NEi0:1 W0:1
      . . NEo0:1 NWo0:1]]},
    {51, 27, [[
      1 1 1
      NEo0:1 N0:1 NWo0:1]]},
    {57, 19, [[
      1 1 1 1
      NEo0:1 NEi0:1 1 W0:1
      . NEo0:1 N0:1 NWo0:1]]},
    {10, 0, [[
      E0:1 NEo1:2 N1:2 NEi1:2 2 W1:2 1 1 .
      NEo0:1 NEi0:1 1 E1:2 2 W1:2 1 1 W0:1
      . E0:1 1 E1:2 2 2 2 1 W0:1
      . E0:1 1 NEo1:2 NEi1:2 2 W1:2 1 W0:1
      . NEo0:1 NEi0:1 1 E1:2 2 W1:2 1 W0:1
      . . E0:1 1 NEo1:2 NEi1:2 W1:2 1 W0:1
      . . NEo0:1 NEi0:1 1 E1:2 W1:2 NWi0:1 NWo0:1
      . . . NEo0:1 NEi0:1 NEo1:2 NWo1:2 W0:1 .
      . . . . NEo0:1 NEi0:1 1 W0:1 .
      . . . . . E0:1 1 W0:1 .
      . . . . . E0:1 1 W0:1 .
      . . . . . E0:1 NWi0:1 NWo0:1 .
      . . . . . NEo0:1 NWo0:1 . .]]},
    {24, 5, [[
      . 1 1 .
      E0:1 1 1 W0:1
      NEo0:1 NEi0:1 1 W0:1
      . NEo0:1 N0:1 NWo0:1]]},
    {43, 0, [[
      . E0:1 NEo1:2 NEi1:2 2 2 2 2 2 2 1 1 1 1 1 1 1 1 1 1 1 1 1 2 2 2 2 W1:2 NWi0:1 NWo0:1
      . E0:1 1 NEo1:2 N1:2 N1:2 NEi1:2 2 2 2 2 2 1 1 1 1 1 1 1 1 1 1 2 2 2 2 NWi1:2 NWo1:2 W0:1 .
      . NEo0:1 NEi0:1 1 1 1 NEo1:2 N1:2 NEi1:2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 NWi1:2 N1:2 N1:2 NWo1:2 NWi0:1 NWo0:1 .
      . . NEo0:1 N0:1 N0:1 NEi0:1 1 1 NEo1:2 N1:2 N1:2 NEi1:2 2 2 2 2 2 2 2 2 2 2 NWi1:2 NWo1:2 NWi0:1 N0:1 N0:1 NWo0:1 . .
      . . . . . NEo0:1 N0:1 NEi0:1 1 1 1 NEo1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 NWo1:2 NWi0:1 NWo0:1 . . . . .
      . . . . . . . NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 . . . . . .]]},
    {62, 30, [[
      . . . . . . . 1 1 1 1 1 .
      . . . . . 1 1 2 2 2 2 2 W0:1
      . . . . 1 2 2 2 NWi1:2 N1:2 N1:2 NWo1:2 W0:1
      . 1 1 1 2 2 NWi1:2 N1:2 NWo1:2 NWi0:1 N0:1 N0:1 NWo0:1
      E0:1 2 2 2 2 NWi1:2 NWo1:2 NWi0:1 N0:1 NWo0:1 . . .
      E0:1 NEo1:2 N1:2 N1:2 N1:2 NWo1:2 NWi0:1 NWo0:1 . . . . .
      NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 . . . . . .]]},
    {74, 9, [[
      . . . 1 1 . . . . .
      . 1 1 1 1 1 . . . .
      NEo0:1 N0:1 NEi0:1 1 1 1 1 1 1 .
      . . NEo0:1 N0:1 NEi0:1 1 1 1 1 W0:1
      . . . . NEo0:1 N0:1 N0:1 NEi0:1 1 W0:1
      . . . . . . . NEo0:1 N0:1 NWo0:1]]},
    {100, 18, [[
      . 1 1 1 1 1 1 1 1 1 1 . . . . . . .
      NEo0:1 NEi0:1 2 2 2 2 2 2 2 2 2 1 1 1 . . . .
      . E0:1 NEo1:2 N1:2 NEi1:2 2 2 2 2 2 2 2 2 2 1 . . .
      . NEo0:1 N0:1 NEi0:1 NEo1:2 N1:2 N1:2 N1:2 N1:2 N1:2 NEi1:2 2 2 W1:2 1 1 1 .
      . . . NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NEi0:1 NEo1:2 N1:2 N1:2 NWo1:2 1 NWi0:1 N0:1 NWo0:1
      . . . . . . . . . NEo0:1 N0:1 NEi0:1 1 1 NWi0:1 NWo0:1 . .
      . . . . . . . . . . . NEo0:1 N0:1 N0:1 NWo0:1 . . .]]},
  },
  EM_ROUTE129 = {
    {30, 6, [[
      . . .
      E0:1 W0:1 .
      E0:1 1 .
      NEo0:1 NEi0:1 W0:1
      . NEo0:1 NWo0:1]]},
    {49, 11, [[
      . . . . .
      . . E0:1 1 .
      . . E0:1 1 W0:1
      . 1 1 1 W0:1
      E0:1 1 1 NWi0:1 NWo0:1
      E0:1 1 1 W0:1 .
      E0:1 1 NWi0:1 NWo0:1 .
      E0:1 1 W0:1 . .
      NEo0:1 NEi0:1 W0:1 . .
      . E0:1 1 . .
      . NEo0:1 NEi0:1 W0:1 .
      . . NEo0:1 NWo0:1 .]]},
    {8, 17, [[
      . 1 1 1 . . . . .
      NEo0:1 NEi0:1 1 1 1 . . . .
      . NEo0:1 NEi0:1 1 1 W0:1 . . .
      . . NEo0:1 N0:1 N0:1 NWo0:1 . 1 .
      . . . . . . E0:1 1 W0:1
      . . . . . . NEo0:1 N0:1 NWo0:1]]},
    {8, 24, [[
      . . . . . . . . . . . . . . . . . . . 1 1 . . . . . . . . . . .
      . . . . . . . . . . . . . . . . . 1 1 1 1 1 . . . . . . . . . .
      . . . . . . . . . . . . . . . 1 1 2 2 2 2 1 1 1 1 1 . . . . . .
      . . . . . . . . . . . . 1 . NEo0:1 NEi0:1 2 2 2 2 2 2 2 2 2 2 1 1 . . . .
      . . 1 1 1 1 1 1 . . . NEo0:1 NEi0:1 1 . E0:1 NEo1:2 N1:2 NEi1:2 2 2 2 2 2 2 2 2 2 1 . . .
      . 1 2 2 2 2 2 2 1 1 1 . NEo0:1 N0:1 NWo0:1 NEo0:1 N0:1 NEi0:1 NEo1:2 N1:2 N1:2 N1:2 N1:2 N1:2 NEi1:2 2 2 W1:2 1 1 1 .
      E0:1 1 NEo1:2 NEi1:2 2 2 2 2 2 2 2 1 . . . . . NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NEi0:1 NEo1:2 N1:2 N1:2 NWo1:2 1 NWi0:1 N0:1 NWo0:1
      NEo0:1 N0:1 NEi0:1 NEo1:2 N1:2 N1:2 NEi1:2 2 2 2 W1:2 1 W0:1 . . . . . . . . . . NEo0:1 N0:1 NEi0:1 1 1 NWi0:1 NWo0:1 . .
      . . NEo0:1 N0:1 N0:1 NEi0:1 NEo1:2 N1:2 N1:2 N1:2 NWo1:2 1 W0:1 . . . . . . . . . . . . NEo0:1 N0:1 N0:1 NWo0:1 . . .
      . . . . . NEo0:1 N0:1 NEi0:1 1 1 1 NWi0:1 NWo0:1 . . . . . . . . . . . . . . . . . . .
      . . . . . . . NEo0:1 N0:1 N0:1 N0:1 NWo0:1 . . . . . . . . . . . . . . . . . . . .]]},
    {9, 8, [[
      . . . . 1 1 1 1 1 1 1 1 . . . .
      . 1 1 1 1 2 2 2 2 2 1 1 1 . . .
      E0:1 1 1 1 2 2 2 2 2 2 2 2 1 1 1 .
      NEo0:1 NEi0:1 1 1 NEo1:2 NEi1:2 2 2 2 2 NWi1:2 NWo1:2 1 NWi0:1 N0:1 NWo0:1
      . NEo0:1 N0:1 NEi0:1 1 NEo1:2 N1:2 N1:2 N1:2 N1:2 NWo1:2 1 NWi0:1 NWo0:1 . .
      . . . NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 . . .]]},
    {46, 1, [[
      . 1 1 1 1 1 1 1 . . . . . . . . . . .
      NEo0:1 NEi0:1 2 2 2 2 2 1 1 1 1 1 1 1 1 . . . .
      . E0:1 NEo1:2 NEi1:2 2 2 2 2 2 2 2 2 2 1 1 1 . . .
      . NEo0:1 NEi0:1 NEo1:2 N1:2 NEi1:2 2 2 2 2 2 2 2 2 2 1 1 1 .
      . . NEo0:1 N0:1 NEi0:1 NEo1:2 NEi1:2 2 2 2 2 2 2 NWi1:2 NWo1:2 1 NWi0:1 N0:1 NWo0:1
      . . . . E0:1 1 NEo1:2 N1:2 N1:2 N1:2 NEi1:2 2 NWi1:2 NWo1:2 1 NWi0:1 NWo0:1 . .
      . . . . NEo0:1 N0:1 N0:1 N0:1 N0:1 NEi0:1 E1:2 NWi1:2 NWo1:2 NWi0:1 N0:1 NWo0:1 . . .
      . . . . . . . . . E0:1 E1:2 W1:2 NWi0:1 NWo0:1 . . . . .
      . . . . . . . . . E0:1 NEo1:2 NWo1:2 W0:1 . . . . . .
      . . . . . . . . . NEo0:1 NEi0:1 1 W0:1 . . . . . .
      . . . . . . . . . . E0:1 1 W0:1 . . . . . .
      . . . . . . . . . . E0:1 NWi0:1 NWo0:1 . . . . . .
      . . . . . . . . . . NEo0:1 NWo0:1 . . . . . . .]]},
  },
  EM_ROUTE130 = {
    {4, 19, [[
      1 1 1
      E0:1 NWi0:1 NWo0:1
      NEo0:1 NWo0:1 .]]},
    {0, 28, [[
      . 1 1 .
      1 1 1 W0:1
      1 1 NWi0:1 NWo0:1
      N0:1 N0:1 NWo0:1 .]]},
    {3, 7, [[
      . . . 1 1 1 1 1 1 . .
      . . 1 1 2 2 2 2 1 1 .
      . 1 1 2 2 2 2 W1:2 1 1 W0:1
      NEo0:1 NEi0:1 1 NEo1:2 N1:2 N1:2 N1:2 NWo1:2 1 NWi0:1 NWo0:1
      . NEo0:1 N0:1 NEi0:1 1 1 1 NWi0:1 N0:1 NWo0:1 .
      . . . NEo0:1 N0:1 N0:1 N0:1 NWo0:1 . . .]]},
    {15, 11, [[
      . 1 1 .
      E0:1 1 1 W0:1
      NEo0:1 N0:1 N0:1 NWo0:1]]},
    {24, 32, [[
      . 1 1 1 . . . .
      E0:1 1 1 1 1 1 . .
      NEo0:1 N0:1 N0:1 NEi0:1 1 1 1 .
      . . . NEo0:1 N0:1 N0:1 N0:1 NWo0:1]]},
    {31, 14, [[
      . . . 1 . . . .
      . 1 1 1 1 1 . .
      NEo0:1 NEi0:1 1 1 1 1 1 .
      . NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1]]},
    {42, 35, [[
      . 1 1 . .
      NEo0:1 NEi0:1 1 1 .
      . NEo0:1 N0:1 N0:1 NWo0:1]]},
    {44, 17, [[
      . . . . 1 1 . .
      . 1 1 1 1 1 1 .
      E0:1 1 1 1 1 1 1 W0:1
      NEo0:1 N0:1 N0:1 NEi0:1 1 1 NWi0:1 NWo0:1
      . . . NEo0:1 N0:1 N0:1 NWo0:1 .]]},
    {50, 34, [[
      . . . . . . 1 1 1 . .
      . . . . 1 1 1 1 1 1 .
      . 1 1 1 2 2 2 1 1 1 W0:1
      NEo0:1 NEi0:1 1 1 NEo1:2 N1:2 NWo1:2 1 1 NWi0:1 NWo0:1
      . NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 .]]},
    {55, 14, [[
      . . . 1 1 .
      . 1 1 1 1 W0:1
      E0:1 1 1 1 NWi0:1 NWo0:1
      NEo0:1 N0:1 N0:1 N0:1 NWo0:1 .]]},
    {62, 32, [[
      . 1 1 1 . .
      NEo0:1 NEi0:1 1 1 1 .
      . NEo0:1 NEi0:1 NWi0:1 N0:1 NWo0:1
      . . NEo0:1 NWo0:1 . .]]},
    {64, 8, [[
      . . . . 1 1 1 1 1 1 1 . . .
      . 1 1 1 1 2 2 2 2 2 1 1 . .
      E0:1 1 1 1 2 2 3 3 3 2 2 1 1 .
      E0:1 1 1 1 E1:2 2 NEo2:3 N2:3 NWo2:3 2 W1:2 1 1 W0:1
      NEo0:1 NEi0:1 1 1 NEo1:2 NEi1:2 2 2 2 NWi1:2 NWo1:2 1 NWi0:1 NWo0:1
      . NEo0:1 N0:1 NEi0:1 1 NEo1:2 N1:2 N1:2 N1:2 NWo1:2 1 NWi0:1 NWo0:1 .
      . . . NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 . .]]},
    {66, 27, [[
      . . . . . . 1 1 1 . . . .
      . . . . 1 1 1 1 1 1 . . .
      . 1 1 1 1 1 1 1 1 1 1 . .
      NEo0:1 NEi0:1 1 1 1 1 1 1 1 1 1 1 .
      . NEo0:1 N0:1 NEi0:1 1 1 1 1 1 1 NWi0:1 N0:1 NWo0:1
      . . . NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 . .]]},
    -- Mirage Island. Only this version of the map has stairs here.
    {25, 2, [[
      0 0 0 0 0 0 0 0 0 E3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 W3:4 0 0 0 0 0 0 0 0 0
      0 0 0 0 0 0 0 0 E3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 W3:4 0 0 0 0 0 0 0 0
      0 0 0 0 0 0 0 E3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 W3:4 0 0 0 0 0 0 0
      0 0 0 0 0 0 E2:3 E3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 W3:4 W2:3 0 0 0 0 0 0
      0 0 0 0 E3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 W3:4 0 0 0 0
      0 0 0 E3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 W3:4 0 0 0
      . 0 E2:3 E3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 W3:4 W2:3 0 .
      . E1:2 E2:3 E3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 W3:4 W2:3 W1:2 .
      E0:1 E1:2 E2:3 E3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 W3:4 W2:3 W1:2 W0:1
      E0:1 E1:2 E2:3 E3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 W3:4 W2:3 W1:2 W0:1
      E0:1 E1:2 E2:3 E3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 W3:4 W2:3 W1:2 W0:1
      E0:1 E1:2 E2:3 NEo3:4 N3:4 N3:4 N3:4 NEi3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 NWi3:4 N3:4 N3:4 N3:4 NWo3:4 W2:3 W1:2 W0:1
      E0:1 E1:2 NEo2:3 N2:3 N2:3 N2:3 NEi2:3 E3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 W3:4 NWi2:3 N2:3 N2:3 N2:3 NWo2:3 W1:2 W0:1
      E0:1 NEo1:2 N1:2 N1:2 N1:2 NEi1:2 E2:3 E3:4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4 W3:4 W2:3 NWi1:2 N1:2 N1:2 N1:2 NWo1:2 W0:1
      NEo0:1 N0:1 N0:1 N0:1 NEi0:1 E1:2 E2:3 NEo3:4 N3:4 N3:4 N3:4 NEi3:4 4 4 4 4 4 4 4 4 4 4 NWi3:4 N3:4 N3:4 N3:4 NWo3:4 W2:3 W1:2 NWi0:1 N0:1 N0:1 N0:1 NWo0:1
      0 0 0 0 E0:1 E1:2 NEo2:3 N2:3 N2:3 N2:3 NEi2:3 NEo3:4 N3:4 N3:4 NEi3:4 4 4 4 4 NWi3:4 N3:4 N3:4 NWo3:4 NWi2:3 N2:3 N2:3 N2:3 NWo2:3 W1:2 W0:1 0 0 0 0
      0 0 0 0 E0:1 NEo1:2 N1:2 N1:2 N1:2 NEi1:2 NEo2:3 N2:3 N2:3 NEi2:3 NEo3:4 N3:4 sN3:4 sN3:4 N3:4 NWo3:4 NWi2:3 N2:3 N2:3 NWo2:3 NWi1:2 N1:2 N1:2 N1:2 NWo1:2 W0:1 0 0 0 0
      0 0 0 0 NEo0:1 N0:1 N0:1 N0:1 NEi0:1 NEo1:2 N1:2 N1:2 NEi1:2 NEo2:3 N2:3 N2:3 sN2:3 sN2:3 N2:3 N2:3 NWo2:3 NWi1:2 N1:2 N1:2 NWo1:2 NWi0:1 N0:1 N0:1 N0:1 NWo0:1 0 0 0 0
      0 0 0 0 0 0 0 0 NEo0:1 N0:1 N0:1 NEi0:1 NEo1:2 N1:2 N1:2 N1:2 sN1:2 sN1:2 N1:2 N1:2 N1:2 NWo1:2 NWi0:1 N0:1 N0:1 NWo0:1 0 0 0 0 0 0 0 0
      0 0 0 0 0 0 0 0 0 0 0 NEo0:1 N0:1 N0:1 N0:1 N0:1 sN0:1 sN0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 0 0 0 0 0 0 0 0 0 0 0]], {41, 18, 0x204}},
  },
  EM_ROUTE131 = {
    {0, 31, [[
      . . . . . . . . E0:1 1 W0:1 . . . . . NEo0:1 NEi0:1 1
      1 1 1 1 1 . . . NEo0:1 N0:1 NWo0:1 . . . . . . NEo0:1 N0:1
      1 1 1 1 1 1 1 . . . . . . . . . . . .
      2 2 2 2 2 1 1 1 1 1 1 . . . . . . . .
      2 2 2 2 2 2 2 2 1 1 1 1 1 . . . . . .
      2 2 2 2 2 2 2 2 2 1 1 1 W0:1 1 . . . . .
      2 2 2 2 2 2 2 2 2 2 2 2 W0:1 W0:1 1 1 . . .
      2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 . .
      2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 W1:2 1 .]]},
    -- The rock with the way to Sky Pillar, in the version of the map that has it
    {27, 0, [[
      NEo0:1 NEi0:1 1 E1:2 NEo2:3 NEi2:3 3 o3 3 3 3 3 o3 3 3 W2:3 W1:2 1 W0:1
      . NEo0:1 NEi0:1 NEo1:2 NEi1:2 E2:3 3 3 3 3 3 3 3 3 NWi2:3 NWo2:3 W1:2 NWi0:1 NWo0:1
      . 0 E0:1 1 E1:2 NEo2:3 NEi2:3 3 3 3 o3 3 NWi2:3 N2:3 NWo2:3 2 W1:2 W0:1 0
      0 0 E0:1 1 NEo1:2 NEi1:2 NEo2:3 NEi2:3 o3 3 3 NWi2:3 NWo2:3 2 NWi1:2 N1:2 NWo1:2 W0:1 0
      0 0 NEo0:1 NEi0:1 1 NEo1:2 NEi1:2 NEo2:3 N2:3 N2:3 N2:3 NWo2:3 2 NWi1:2 NWo1:2 NWi0:1 N0:1 NWo0:1 0
      0 0 0 NEo0:1 NEi0:1 1 NEo1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 NWo1:2 1 W0:1 0 0 0
      0 0 0 0 NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 0 0 0]], {36, 6, 0x0A7}},
    {8, 30, [[
      1 1 1
      E0:1 1 W0:1
      NEo0:1 N0:1 NWo0:1]]},
    {16, 29, [[
      . . . .
      E0:1 1 . .
      NEo0:1 NEi0:1 1 .
      . NEo0:1 N0:1 NWo0:1]]},
    {20, 15, [[
      . 1 . . .
      E0:1 1 1 1 .
      NEo0:1 N0:1 N0:1 N0:1 NWo0:1]]},
    {20, 34, [[
      . . . 1 1 .
      . 1 1 1 1 W0:1
      E0:1 1 1 1 NWi0:1 NWo0:1
      NEo0:1 N0:1 N0:1 N0:1 NWo0:1 .]]},
    {27, 32, [[
      . 1 1 . . . .
      E0:1 1 1 1 1 . .
      NEo0:1 NEi0:1 1 1 1 1 .
      . NEo0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1]]},
    {42, 16, [[
      . . . 1 .
      . 1 1 1 W0:1
      E0:1 1 1 1 W0:1
      NEo0:1 N0:1 N0:1 N0:1 NWo0:1]]},
    {42, 33, [[
      . . 1 1 . . . . . . . . .
      . 1 1 1 1 1 1 . . 1 1 1 .
      NEo0:1 N0:1 N0:1 N0:1 NEi0:1 1 1 1 1 1 1 NWi0:1 NWo0:1
      . . . . NEo0:1 N0:1 NEi0:1 1 1 1 NWi0:1 NWo0:1 .
      . . . . . . NEo0:1 N0:1 N0:1 N0:1 NWo0:1 . .]]},
    {50, 11, [[
      . . 1 1 . .
      . 1 1 1 1 .
      NEo0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1]]},
  },
  EM_ROUTE132 = {
    {68, 32, [[
      . . . . . . . . . . E0:1 1
      . . . . . . . E0:1 1 1 1 1
      . . . . . . E0:1.5 1.5 1.5 1.5 1.5 1.5
      . . . . . E0:0.75 E0.75:1.5 E1.5:2 2 2 2 2
      . . . . E0:0.75 E0.75:1.5 E1.5:2 2 2 2 2 2
      . . E0:1.5 1.5 1.5 1.5 E1.5:2 2 2 2 2 2
      . . E0:1.5 1.5 E1.5:2 2 2 2 2 2 2 2
      0.5 E0.5:1 E1:1.5 1.5 E1.5:2 2 2 2 2 2 2 2]]},
    {75, 12, [[
      1 1 1 1
      NEo0:1 NEi0:1 1 W0:1
      . NEo0:1 N0:1 NWo0:1]]},
    {62, 0, [[
      . 1 1 .
      E0:1 1 1 W0:1
      NEo0:1 N0:1 N0:1 NWo0:1]]},
    {72, 28, [[
      . 1 1 .
      E0:1 1 1 W0:1
      NEo0:1 N0:1 N0:1 NWo0:1]]},
  },
  EM_ROUTE134 = {
    {3, 4, [[
      . . 1 .
      . 1 1 W0:1
      E0:1 1 NWi0:1 NWo0:1
      NEo0:1 N0:1 NWo0:1 .]]},
  },
  EM_ROUTE127 = {
    {0, 0, [[
      2 2 2 2 2 2 1 1 1 1 1 E1:2 2 NEo2:3 N2:3 N2:3 NEi2:3 3 W2:3 2 W1:2 1 W0:1 . .
      3 3 2 2 2 2 2 1 1 1 1 NEo1:2 N1:2 N1:2 N1:2 NEi1:2 NEo2:3 N2:3 NWo2:3 NWi1:2 NWo1:2 NWi0:1 NWo0:1 . .
      3 W2:3 2 2 2 2 W1:2 1 1 1 1 1 1 1 1 NEo1:2 N1:2 NEi1:2 2 W1:2 NWi0:1 NWo0:1 . . .
      3 W2:3 2 2 2 2 W1:2 1 1 1 NWi0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NEi0:1 E1:2 2 W1:2 W0:1 . . . .
      3 W2:3 2 2 2 2 W1:2 1 1 1 W0:1 . . . . . E0:1 NEo1:2 N1:2 NWo1:2 W0:1 . . . .
      3 W2:3 2 2 2 NWi1:2 NWo1:2 1 NWi0:1 N0:1 NWo0:1 . . . . . NEo0:1 N0:1 NEi0:1 1 W0:1 . . . .
      3 W2:3 2 2 2 W1:2 1 1 W0:1 . . . . . . . . . E0:1 1 W0:1 . . . .
      3 W2:3 2 2 2 W1:2 1 1 W0:1 . . . . . . . . . E0:1 1 W0:1 . . . .
      NWi2:3 NWo2:3 2 2 NWi1:2 NWo1:2 NWi0:1 N0:1 NWo0:1 . . . . . . . . . NEo0:1 N0:1 NWo0:1 . . . .
      NWo2:3 2 2 NWi1:2 NWo1:2 1 W0:1 . . . . . . . . . . . . . . . . . .
      2 2 2 W1:2 1 1 W0:1 . . . . . . . . . . . . . . . . . .
      2 2 2 W1:2 1 1 W0:1 . . . . . . . . . . . . . . . . . .
      2 2 NWi1:2 NWo1:2 1 1 W0:1 . . . . . . . . . . . . . . . . . .
      2 2 W1:2 1 1 NWi0:1 NWo0:1 . . . . . . . . . . . . . . . . . .
      2 2 W1:2 1 1 W0:1 . . . . . . . . . . . . . . . . . . .
      2 2 2 2 1 W0:1 . . . . . . . . . . . . . . . . . . .
      2 2 2 W1:2 1 W0:1 . . . . . . . . . . . . . . . . . . .
      2 2 2 W1:2 1 W0:1 . . . . . . . . . . . . . . . . . . .
      2 2 2 W1:2 1 W0:1 . . . . . . . . . . . . . . . . . . .
      2 2 2 W1:2 1 W0:1 . . . . . . . . . . . . . . . . . . .
      NEi1:2 2 2 W1:2 1 W0:1 . . . . . . . . . . . . . . . . . . .
      E1:2 2 2 W1:2 1 W0:1 . . . . . . . . . . . . . . . . . . .
      E1:2 2 NWi1:2 NWo1:2 NWi0:1 NWo0:1 . . . . . . . . . . . . . . . . . . .
      E1:2 2 W1:2 NWi0:1 NWo0:1 . . . . . . . . . . . . . . . . . . . .
      E1:2 2 W1:2 W0:1 . . . . . . . . . . . . . . . . . . . . .
      NEo1:2 NEi1:2 W1:2 W0:1 . . . . . . . . . . . . . . . . . . . . .
      1 E1:2 W1:2 W0:1 . . . . . . . . . . . . . . . . . . . . .
      1 NEo1:2 NWo1:2 W0:1 . . . . . . . . . . . . . . . . . . . . .
      NEi0:1 1 NWi0:1 NWo0:1 . . . . . . . . . . . . . . . . . . . . .
      E0:1 1 W0:1 . . . . . . . . . . . . . . . . . . . . . .
      E0:1 NWi0:1 NWo0:1 . . . . . . . . . . . . . . . . . . . . . .
      NEo0:1 NWo0:1 . . . . . . . . . . . . . . . . . . . . . . .]]},
    {2, 49, [[
      . . . . . . . . . . . . . . . .
      . . . 1 W0:1 . . . . . . . . . . .
      . . E0:1 1 W0:1 . . . . . . . . . . .
      . . 1 1 W0:1 . . . . . . . . . . .
      . E0:1 2 2 W0:1 . . . . . . . . . . .
      . E0:1 E1:2 W1:2 W0:1 . . . . . . . . . . .
      . 1 E1:2 W1:2 W0:1 . . . . . . . . . . .
      E0:1 1 E1:2 W1:2 1 . . . . . . . . . . .
      E0:1 1 E1:2 2 2 W0:1 . . . . . . . . . .
      E0:1 1 E1:2 2 W1:2 W0:1 . . . . . . . . . .
      E0:1 1 E1:2 2 W1:2 W0:1 . . . . . . . . . .
      NEo0:1 NEi0:1 E1:2 2 W1:2 W0:1 . . . . . . . . . .
      . E0:1 E1:2 2 W1:2 1 . . . . . . . . . .
      . E0:1 NEo1:2 NEi1:2 W1:2 1 W0:1 . . . . . . . . .
      . E0:1 1 E1:2 2 2 W0:1 . . . . . . . . .
      . E0:1 1 E1:2 2 W1:2 1 . . . . . . . . .
      . NEo0:1 NEi0:1 NEo1:2 NEi1:2 2 2 W0:1 . . . . . . . .
      . . NEo0:1 NEi0:1 E1:2 2 W1:2 1 . . . . . . . .
      . . . E0:1 E1:2 2 W1:2 1 W0:1 . . . 1 . . .
      . . . E0:1 E1:2 2 2 2 W0:1 . . E0:1 1 W0:1 . .
      . . . E0:1 NEo1:2 NEi1:2 2 W1:2 1 . . 1 1 W0:1 . .
      . . . NEo0:1 NEi0:1 E1:2 2 W1:2 1 W0:1 E0:1 2 2 W0:1 . .
      . . . . E0:1 E1:2 2 W1:2 1 W0:1 E0:1 E1:2 W1:2 W0:1 . .
      . . . . E0:1 NEo1:2 NEi1:2 W1:2 1 W0:1 E0:1 E1:2 W1:2 W0:1 . .
      . . . . E0:1 1 E1:2 2 2 1 1 E1:2 W1:2 W0:1 . .
      . . . . NEo0:1 NEi0:1 NEo1:2 NEi1:2 2 2 1 E1:2 W1:2 1 . .
      . . . . . E0:1 1 E1:2 2 2 2 E1:2 2 2 W0:1 .
      . . . . . NEo0:1 NEi0:1 E1:2 2 2 2 2 2 W1:2 W0:1 .
      . . . . . . E0:1 E1:2 2 2 2 2 2 W1:2 W0:1 .
      . . . . . . E0:1 NEo1:2 N1:2 NEi1:2 2 2 2 W1:2 1 .
      . . . . . . NEo0:1 N0:1 NEi0:1 E1:2 2 2 2 W1:2 1 W0:1]]},
    {9, 57, [[
      . 1 .
      E0:1 1 W0:1
      NEo0:1 N0:1 NWo0:1]]},
    {16, 26, [[
      . . . 1 . . . .
      . . E0:1 1 W0:1 . . .
      . . 1 1 W0:1 . . .
      . E0:1 2 2 W0:1 . 1 .
      . E0:1 E1:2 W1:2 W0:1 E0:1 1 W0:1
      . 1 E1:2 W1:2 W0:1 NEo0:1 N0:1 NWo0:1
      E0:1 1 E1:2 W1:2 1 . . .
      E0:1 1 E1:2 2 2 W0:1 . .
      E0:1 1 E1:2 2 W1:2 W0:1 . .
      NEo0:1 NEi0:1 NEo1:2 NEi1:2 W1:2 W0:1 . .
      . E0:1 1 NEo1:2 NWo1:2 W0:1 . .
      . E0:1 1 1 NWi0:1 NWo0:1 . .
      . NEo0:1 NEi0:1 1 W0:1 . . .
      . . E0:1 1 W0:1 . . .
      . . E0:1 1 W0:1 . . .
      . . E0:1 NWi0:1 NWo0:1 . . .
      . . NEo0:1 NWo0:1 . . . .]]},
    {20, 68, [[
      . . 1 .
      . E0:1 1 W0:1
      . 1 1 W0:1
      E0:1 1 1 W0:1
      E0:1 1 1 W0:1
      NEo0:1 NEi0:1 1 W0:1
      . E0:1 1 W0:1
      . E0:1 1 W0:1
      . E0:1 NWi0:1 NWo0:1
      . NEo0:1 NWo0:1 .]]},
    {33, 2, [[
      . . . . . . . . . . . 1 .
      . . . . . . . . . . E0:1 1 W0:1
      . . . . . . . . . . E0:1 1 W0:1
      . . . . . . . . . . 1 1 W0:1
      . . . . . . . . . 1 1 1 W0:1
      . . . . . . . . E0:1 2 2 2 W0:1
      . . . . . . . . 1 E1:2 2 W1:2 W0:1
      . . . . . . . 1 2 2 2 W1:2 W0:1
      . . . . . . E0:1 1 E1:2 2 NWi1:2 NWo1:2 W0:1
      . . . . . . 1 1 NEo1:2 N1:2 NWo1:2 NWi0:1 NWo0:1
      . . . . 1 1 1 1 1 NWi0:1 N0:1 NWo0:1 .
      . . . E0:1 1 1 1 NWi0:1 N0:1 NWo0:1 . . .
      . 1 1 1 1 1 1 W0:1 . . . . .
      E0:1 1 2 2 2 1 1 W0:1 . . . . .
      E0:1 2 2 2 W1:2 NWi0:1 N0:1 NWo0:1 . . . . .
      E0:1 E1:2 2 2 W1:2 W0:1 . . . . . . .
      E0:1 E1:2 2 NWi1:2 NWo1:2 W0:1 . . . . . . .
      E0:1 E1:2 2 W1:2 NWi0:1 NWo0:1 . . . . . . .
      E0:1 NEo1:2 NEi1:2 W1:2 W0:1 . . . . . . . .
      E0:1 1 NEo1:2 NWo1:2 W0:1 . . . . . . . .
      E0:1 1 1 NWi0:1 NWo0:1 . . . . . . . .
      NEo0:1 NEi0:1 1 W0:1 . . . . . . . . .
      . E0:1 1 W0:1 . . . . . . . . .
      . E0:1 NWi0:1 NWo0:1 . . . . . . . . .
      . E0:1 W0:1 . . . . . . . . . .
      . E0:1 W0:1 . . . . . . . . . .
      . NEo0:1 NWo0:1 . . . . . . . . . .]]},
    {41, 29, [[
      . . . 1 .
      . . E0:1 1 W0:1
      . . 1 1 W0:1
      . E0:1 2 2 W0:1
      . 1 E1:2 W1:2 W0:1
      E0:1 1 NEo1:2 NWo1:2 W0:1
      E0:1 1 1 NWi0:1 NWo0:1
      NEo0:1 NEi0:1 1 W0:1 .
      . E0:1 NWi0:1 NWo0:1 .
      . NEo0:1 NWo0:1 . .]]},
    {42, 64, [[
      . . . 1 . . . . . . . . .
      . . E0:1 1 W0:1 . . . . . . . .
      . . 1 1 W0:1 . . . . . . . .
      . E0:1 2 2 W0:1 . . . . . . . .
      . E0:1 E1:2 W1:2 W0:1 . . . . . . . .
      . 1 E1:2 W1:2 W0:1 . . . . . . . .
      E0:1 1 E1:2 W1:2 1 . . . . . . . .
      E0:1 1 E1:2 2 2 W0:1 . . . . . . .
      E0:1 1 E1:2 2 W1:2 W0:1 . . . . . . .
      E0:1 1 E1:2 2 W1:2 W0:1 . . . . . . .
      E0:1 1 E1:2 2 W1:2 W0:1 . . . . . . .
      E0:1 1 E1:2 2 W1:2 W0:1 . . . . . . .
      NEo0:1 NEi0:1 E1:2 2 W1:2 W0:1 . . . . . . .
      . E0:1 NEo1:2 NEi1:2 W1:2 1 . . . . . . .
      . E0:1 1 E1:2 2 2 1 1 . . . . .
      . NEo0:1 NEi0:1 E1:2 2 W1:2 1 1 1 1 1 1 .]]},
    {70, 34, [[
      1 1 1
      NEo0:1 NEi0:1 W0:1
      . NEo0:1 NWo0:1]]},
  },
  EM_ROUTE133 = {
    {22, 17, [[
      E0:1 NWi0:1
      NEo0:1 NWo0:1]]},
  },
  EM_ROUTE106 = {
    {37, 3, [[
      1 1 1 1
      E0:1 1 NWi0:1 NWo0:1
      NEo0:1 N0:1 NWo0:1 .]]},
  },
}
-- The voxel mod has no heights for these islands, and guesses. They're worked out here from the islands' blocks, which show where a wall goes
-- up. The outermost wall in the east of Faraway Island is two blocks high: the game draws four steps there and five on the other sides.
-- Birth Island's sides rise two or three blocks in one, since the game draws fewer walls there than in front. Each step of Navel Rock's
-- cave is two blocks high, so that it stands out from the rock around it.
local HEIGHTS = {
  EM_FARAWAY_ISLAND_ENTRANCE = {34, 46, [[
    0 E0:1 E1:2 E2:3 E3:4 E4:5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 E3:4 E4:5 o5 o5 o5 5 5 5 o5 o5 5 5 5 5 5 5 o5 o5 o5 o5 o5 o5 o5 o5 o5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 E3:4 E4:5 o5 o5 o5 5 5 5 5 o5 5 5 5 5 5 5 5 o5 o5 o5 o5 o5 o5 o5 o5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 E3:4 E4:5 o5 o5 5 5 5 o5 o5 o5 o5 o5 5 5 5 o5 5 o5 o5 o5 o5 o5 o5 o5 o5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 E3:4 E4:5 o5 o5 5 5 o5 o5 o5 o5 o5 o5 o5 5 5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 E3:4 E4:5 o5 o5 o5 o5 o5 o5 o5 5 5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 o5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 E3:4 E4:5 o5 o5 o5 o5 o5 5 o5 5 5 o5 o5 o5 o5 o5 o5 o5 5 5 o5 o5 o5 o5 5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 E3:4 E4:5 o5 o5 o5 5 5 5 o5 o5 o5 5 o5 o5 o5 o5 o5 o5 5 5 o5 o5 o5 o5 5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 E3:4 E4:5 o5 o5 5 5 5 o5 o5 o5 o5 o5 5 o5 5 5 o5 o5 5 5 o5 o5 o5 o5 5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 E3:4 NEo4:5 NEi4:5 o5 5 5 o5 o5 o5 5 o5 o5 o5 5 5 5 o5 5 5 o5 o5 o5 o5 5 5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 NEo3:4 NEi3:4 E4:5 o5 o5 5 o5 o5 5 5 o5 5 o5 5 5 5 o5 5 o5 o5 o5 5 o5 o5 5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 3 E3:4 E4:5 o5 o5 o5 o5 5 5 5 5 5 o5 o5 5 5 5 o5 o5 o5 o5 o5 o5 o5 5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 3 E3:4 E4:5 o5 o5 o5 o5 o5 o5 5 o5 5 o5 o5 o5 5 o5 o5 o5 o5 o5 o5 o5 o5 o5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 3 E3:4 E4:5 o5 o5 5 o5 o5 o5 o5 o5 5 5 5 o5 o5 o5 o5 5 o5 o5 5 o5 o5 o5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 3 E3:4 E4:5 o5 o5 5 5 5 5 o5 5 o5 o5 o5 5 o5 o5 5 5 o5 o5 5 o5 o5 o5 W4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 3 E3:4 NEo4:5 NEi4:5 o5 5 o5 o5 o5 5 5 o5 o5 o5 o5 5 5 5 o5 NWi4:5 N4:5 N4:5 N4:5 N4:5 N4:5 NWo4:5 W3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 3 E3:4 4 NEo4:5 NEi4:5 5 o5 o5 o5 o5 NWi4:5 N4:5 N4:5 NEi4:5 o5 W4:5 N4:5 N4:5 o5 W4:5 NWi3:4 N3:4 N3:4 N3:4 N3:4 N3:4 NWo3:4 W2:3 W0:2 0
    0 E0:1 E1:2 E2:3 3 NEo3:4 N3:4 NEi3:4 NEo4:5 sN4:5 N4:5 NEi4:5 o5 o5 W4:5 4 4 NEo4:5 N4:5 NWo4:5 4 E4:5 o5 W4:5 W3:4 3 NWi2:3 N2:3 N2:3 N2:3 N2:3 NWo2:3 W0:2 0
    0 E0:1 E1:2 E2:3 3 3 3 E3:4 4 4 4 E4:5 o5 NWi4:5 NWo4:5 NWi3:4 N3:4 N3:4 N3:4 N3:4 NEi3:4 NEo4:5 N4:5 NWo4:5 W3:4 NWi2:3 NWo2:3 NWi1:2 N1:2 N1:2 N1:2 N1:2 NWo1:2 0
    0 E0:1 E1:2 NEo2:3 NEi2:3 3 3 NEo3:4 N3:4 NEi3:4 4 E4:5 o5 W4:5 NWi3:4 NWo3:4 3 3 3 3 NEo3:4 N3:4 NEi3:4 4 W3:4 W2:3 2 W1:2 NWi0:1 N0:1 N0:1 N0:1 N0:1 0
    0 E0:1 E1:2 2 E2:3 3 3 3 3 E3:4 4 E4:5 NWi4:5 NWo4:5 W3:4 3 3 3 3 NWi2:3 N2:3 NEi2:3 NEo3:4 NEi3:4 W3:4 W2:3 NWi1:2 NWo1:2 W0:1 0 0 0 0 0
    0 E0:1 E1:2 2 NEo2:3 N2:3 NEi2:3 3 3 E3:4 4 E4:5 W4:5 o4 W3:4 3 NWi2:3 sN2:3 NEi2:3 W2:3 2 NEo2:3 NEi2:3 NEo3:4 NWo3:4 W2:3 W1:2 1 W0:1 0 0 0 0 0
    0 E0:1 E1:2 2 2 2 E2:3 3 3 E3:4 4 E4:5 W4:5 NWi3:4 NWo3:4 3 W2:3 2 E2:3 W2:3 2 2 E2:3 3 o3 W2:3 W1:2 NWi0:1 NWo0:1 0 0 0 0 0
    0 E0:1 NEo1:2 sN1:2 NEi1:2 2 E2:3 3 3 E3:4 4 E4:5 W4:5 W3:4 3 3 W2:3 2 E2:3 W2:3 2 2 NEo2:3 NEi2:3 3 W2:3 W1:2 W0:1 0 0 0 o0 o0 0
    0 E0:1 1 1 E1:2 2 E2:3 3 3 E3:4 4 NEo4:5 NWo4:5 W3:4 3 3 W2:3 2 E2:3 W2:3 2 2 2 NEo2:3 NEi2:3 W2:3 W1:2 W0:1 0 0 0 o0 o0 0
    0 E0:1 1 1 E1:2 2 E2:3 3 3 E3:4 4 4 NWi3:4 NWo3:4 3 NWi2:3 NWo2:3 2 E2:3 W2:3 2 2 2 2 NEo2:3 NWo2:3 W1:2 W0:1 0 0 0 0 0 0
    0 E0:1 1 1 E1:2 2 E2:3 3 3 E3:4 4 4 W3:4 3 3 W2:3 2 2 E2:3 W2:3 2 NWi1:2 NEi1:2 2 NWi1:2 N1:2 NWo1:2 W0:1 0 0 0 0 0 0
    0 E0:1 1 1 E1:2 2 E2:3 3 3 E3:4 4 4 W3:4 3 3 W2:3 2 2 NEo2:3 NWo2:3 2 W1:2 NEo1:2 N1:2 NWo1:2 1 NWi0:1 NWo0:1 0 0 0 0 0 0
    0 E0:1 1 1 E1:2 2 NEo2:3 NEi2:3 3 E3:4 NWi3:4 sN3:4 NWo3:4 3 NWi2:3 NWo2:3 2 2 2 NWi1:2 N1:2 NWo1:2 1 NWi0:1 N0:1 N0:1 NWo0:1 0 0 0 0 0 0 0
    0 E0:1 1 1 E1:2 2 2 E2:3 3 E3:4 W3:4 3 3 3 W2:3 2 2 2 2 W1:2 NWi0:1 N0:1 N0:1 NWo0:1 0 0 0 0 0 0 0 0 0 0
    0 E0:1 1 1 E1:2 2 2 NEo2:3 NEi2:3 NEo3:4 NWo3:4 3 NWi2:3 N2:3 NWo2:3 2 2 2 NWi1:2 NWo1:2 W0:1 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 E0:1 1 1 E1:2 2 2 2 NEo2:3 NEi2:3 NWi2:3 N2:3 NWo2:3 2 2 2 2 2 W1:2 NWi0:1 NWo0:1 0 0 0 0 0 0 0 0 0 0 1 1 1
    0 E0:1 1 o1 NEo1:2 N1:2 NEi1:2 2 2 NEo2:3 NWo2:3 2 2 2 2 2 2 2 W1:2 W0:1 0 0 0 0 0 0 0 0 0 0 0 E0:1 o1 o1
    0 E0:1 1 1 1 1 NEo1:2 NEi1:2 2 2 2 2 2 2 2 2 2 2 W1:2 W0:1 0 0 0 0 o0 o0 0 0 0 0 0 E0:1 o1 o1
    0 E0:1 1 1 1 1 1 NEo1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 sN1:2 sN1:2 N1:2 NWo1:2 W0:1 0 0 0 0 o0 o0 0 0 0 0 0 E0:1 o1 o1
    0 E0:1 1 1 NWi0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 o1 o1 o1 o1 N0:1 NWo0:1 0 0 0 0 0 0 0 0 o0 o0 0 E0:1 o1 o1
    0 E0:1 1 NWi0:1 NWo0:1 0 o0 o0 0 0 0 0 0 0 o1 o1 o1 o1 0 0 0 0 0 0 0 0 0 0 o0 o0 0 E0:1 o1 o1
    0 E0:1 1 W0:1 0 0 o0 o0 0 0 o1 o1 o1 o1 o1 o1 o1 o1 0 0 0 0 0 0 0 0 0 0 0 0 0 E0:1 o1 o1
    0 NEo0:1 N0:1 NWo0:1 0 o0 o0 0 0 0 o1 o1 o1 o1 o1 o1 o1 o1 0 0 0 0 0 0 0 0 0 0 0 0 0 E0:1 o1 o1
    0 o0 o0 0 0 o0 o0 0 0 0 o0 o0 o0 o0 o0 o0 o0 o0 0 0 0 0 0 0 0 0 0 0 0 0 0 E0:1 o1 o1
    0 o0 o0 0 0 0 0 0 0 0 o0 o0 o0 o0 o0 o0 o0 o0 0 0 0 0 0 0 0 0 0 0 0 0 0 NEo0:1 N0:1 N0:1
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 o0 o0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 o0 o0 0
    0 0 0 0 0 o0 o0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 o0 o0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]]},
  EM_BIRTH_ISLAND_EXTERIOR = {30, 30, [[
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 SEo0:3 o3 o3 o3 SWo0:3 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 SEo0:1 E1:3 o3 o3 o3 W1:3 SWo0:1 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 SEo0:3 3 3 3 3 3 3 3 SWo0:3 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 SEo0:3 3 3 3 3 3 3 3 3 3 SWo0:3 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 SEo0:1 E1:3 3 3 3 3 3 3 3 3 3 W1:3 SWo0:1 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 SEo0:3 3 3 3 3 3 3 3 3 3 3 3 3 3 SWo0:3 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 SEo0:1 E1:3 3 3 3 3 3 3 3 3 3 3 3 3 3 W1:3 SWo0:1 0 0 0 0 0 0
    0 0 0 0 0 0 SEo0:1 SEo1:3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 SWo1:3 SWo0:1 0 0 0 0 0
    0 0 0 0 0 SEo0:1 SEo1:2 E2:3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 SWo1:3 SWo0:1 0 0 0 0
    0 0 0 0 SEo0:1 SEo1:3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3 W2:3 W1:2 SWo0:1 0 0 0
    0 0 0 SEo0:1 SEo1:2 E2:3 3 o3 o3 o3 o3 3 3 3 3 3 3 3 3 3 o3 o3 o3 o3 3 SWo2:3 SWo1:2 SWo0:1 0 0
    0 0 SEo0:1 SEo1:2 2 E2:3 3 o3 o3 o3 o3 3 3 3 3 3 3 3 3 3 o3 o3 o3 o3 3 W2:3 2 SWo1:2 SWo0:1 0
    0 0 E0:1 E1:2 SEo2:3 3 3 o3 o3 o3 o3 3 3 3 3 3 3 3 3 3 o3 o3 o3 o3 3 3 SWo2:3 W1:2 W0:1 0
    0 0 E0:1 E1:2 NEo2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 sN2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 N2:3 NWo2:3 W1:2 W0:1 0
    0 0 E0:1 NEo1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 sN1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 NWo1:2 W0:1 0
    0 0 NEo0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 sN0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 o0 o0 o0 o0 o0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 o0 o0 o0 o0 o0 o0 o0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 o0 o0 o0 o0 o0 o0 o0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 o0 o0 o0 o0 o0 o0 o0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 o0 o0 o0 o0 o0 o0 o0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]]},
  EM_NAVEL_ROCK_EXTERIOR = {21, 24, [[
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 o0 o0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 o0 o0 0 SEo0:2 2 2 2 2 2 2 2 2 2 SWo0:2 0 0 0 0 0
    0 0 0 0 SEo0:1 2 NWi1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 N1:2 NEi1:2 2 SWo0:1 0 0 0 0
    0 0 0 SEo0:1 E1:2 NWi1:2 NWo1:2 1 1 1 1 1 1 1 NEo1:2 NEi1:2 W1:2 SWo0:1 0 0 0
    0 0 0 E0:1 E1:2 W1:2 1 1 SEo1:5 5 5 5 SWo1:5 1 o1 E1:2 W1:2 W0:1 0 0 0
    0 0 0 E0:1 E1:2 W1:2 o1 SEo1:3 E3:5 5 5 5 W3:5 SWo1:3 1 E1:2 W1:2 W0:1 0 0 0
    0 0 0 E0:1 E1:2 W1:2 1 E1:3 E3:5 5 5 5 W3:5 W1:3 1 E1:2 W1:2 W0:1 0 0 0
    0 0 0 E0:1 E1:2 W1:2 1 E1:3 NEo3:5 NEi3:5 5 NWi3:5 NWo3:5 W1:3 1 E1:2 W1:2 W0:1 0 0 0
    0 0 0 E0:1 E1:2 W1:2 o1 NEo1:3 NEi1:3 NEo3:5 N3:5 NWo3:5 NWi1:3 NWo1:3 1 E1:2 W1:2 W0:1 0 0 0
    0 0 0 E0:1 E1:2 2 SWo1:2 1 NEo1:3 N1:3 N1:3 N1:3 NWo1:3 o1 SEo1:2 2 W1:2 W0:1 0 0 0
    0 0 0 E0:1 NEo1:2 NEi1:2 2 SWo1:2 1 1 1 1 1 SEo1:2 2 NWi1:2 NWo1:2 W0:1 0 0 0
    0 0 0 NEo0:1 NEi0:1 NEo1:2 N1:2 NWo1:2 1 1 1 1 1 NEo1:2 N1:2 NWo1:2 NWi0:1 NWo0:1 0 0 0
    0 0 0 0 NEo0:1 N0:1 N0:1 N0:1 N0:1 sN0:1 sN0:1 sN0:1 N0:1 N0:1 N0:1 N0:1 NWo0:1 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 o0 o0 0 0 0
    0 0 0 0 o0 o0 0 0 0 0 0 0 0 o0 o0 0 o0 o0 0 0 0
    0 0 0 0 o0 o0 0 0 0 0 0 0 0 o0 o0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 o0 o0 o0 o0 o0 0 0 0 0 0 0 0 0
    0 0 0 0 o0 o0 0 o0 o0 o0 o0 o0 o0 o0 0 0 0 0 0 0 0
    0 0 0 0 o0 o0 0 o0 o0 o0 o0 o0 o0 o0 0 o0 o0 0 0 0 0
    0 0 0 0 0 0 0 o0 o0 o0 o0 o0 o0 o0 0 o0 o0 0 0 0 0
    0 0 0 0 0 0 0 o0 o0 o0 o0 o0 o0 o0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0]]},
}
-- Places where the voxel mod's height map isn't what the game draws: a cell and how high it is, in the map's own words (a level, or the way a
-- slope rises, from and to)
local LEVELS = {
  -- The wall round a doorway goes on over it. The rock on both sides of a way out is as low as the way out, so that its light shows in full, here
  -- and in the hideout's other rooms.
  EM_MAGMA_HIDEOUT_2F_3R = {{48, 13, '1'}, {50, 13, '1'}, {15, 14, '1'}, {17, 14, '1'}, {16, 0, '11'}, {16, 1, 'N10:11'}, {37, 18, 'E1:2'}},
  -- Two pointed rocks have both halves at one height, above the ground behind them, and a block of rock is higher than the ground on every side of it
  EM_METEOR_FALLS_1F_2R = {{9, 14, 'E2:3'}, {10, 14, 'W2:3'}, {11, 18, 'W0:1'}, {15, 15, 'E1:2'}, {15, 16, 'E1:2'}, {15, 17, 'E1:2'}, {16, 15, '2'}, {17, 15, '2'}, {16, 16, '2'}, {17, 16, '2'}, {16, 17, '2'}, {17, 17, '2'}, {15, 18, 'NEo1:2'}, {16, 18, 'N1:2'}, {17, 18, 'N1:2'}, {18, 18, 'NWo1:2'}},
  -- The island's rock is two blocks high with the sea round it at its foot, and the south shore is one
  EM_SEAFLOOR_CAVERN_ROOM6 = {{12, 9, '0'}, {13, 9, '0'}, {14, 9, '0'}, {15, 9, '0'}, {16, 9, '0'}, {17, 9, '0'}, {13, 10, '0'}, {14, 10, '0'}, {12, 7, 'NEo1:2'},
    {13, 7, 'N1:2'}, {15, 7, 'N1:2'}, {16, 7, 'NWo1:2'}, {11, 8, 'NEo0:1'}, {12, 8, 'N0:1'}, {13, 8, 'N0:1'}, {15, 8, 'N0:1'}, {16, 8, 'N0:1'},
    {17, 8, 'NWo0:1'}, {20, 19, '1'}, {21, 19, '1'}, {22, 19, '1'}, {23, 19, '1'}, {13, 20, 'E0:1'}, {14, 20, '1'}, {18, 20, '1'},
    {19, 20, '1'}, {20, 20, '1'}, {21, 20, '1'}, {22, 20, '1'}, {23, 20, '1'}, {0, 21, '1'}, {1, 21, '1'}, {2, 21, '1'}, {3, 21, '1'},
    {4, 21, '1'}, {5, 21, '1'}, {6, 21, '1'}, {7, 21, '1'}, {8, 21, '1'}, {14, 21, '1'}, {15, 21, '1'}, {16, 21, '1'}, {17, 21, '1'},
    {18, 21, '1'}, {19, 21, '1'}, {20, 21, '1'}, {21, 21, '1'}, {22, 21, '1'}, {23, 21, '1'}, {0, 22, '1'}, {1, 22, '1'}, {2, 22, '1'},
    {3, 22, '1'}, {4, 22, '1'}, {5, 22, '1'}, {6, 22, '1'}, {7, 22, '1'}, {8, 22, '1'}, {9, 22, '1'}, {10, 22, '1'}, {11, 22, '1'},
    {12, 22, '1'}, {13, 22, '1'}, {14, 22, '1'}, {15, 22, '1'}, {16, 22, '1'}, {17, 22, '1'}, {18, 22, '1'}, {19, 22, '1'}, {20, 22, '1'},
    {21, 22, '1'}, {22, 22, '1'}, {23, 22, '1'}},
  -- The ledge beside the way out is one block high, and two ends of the cliffs are corners
  EM_SEAFLOOR_CAVERN_ROOM7 = {{0, 19, 'W1:2'}, {1, 19, '1'}, {0, 20, 'W1:2'}, {1, 20, '1'}, {0, 21, 'W1:2'}, {1, 21, '1'}, {2, 22, 'NWo0:1'}, {12, 3, 'NEo0:1'}},
  -- The rock in front of the way out is one block high, as in many other caves. As high as the walls beside it, it hid half the room
  EM_SKY_PILLAR_ENTRANCE = {{1, 17, '1'}, {2, 17, '1'}, {3, 17, '1'}, {4, 17, '1'}, {5, 17, '1'}, {6, 17, 'o1'}, {7, 17, '1'}, {8, 17, '1'}, {9, 17, '1'}, {10, 17, '1'}, {11, 17, '1'}, {12, 17, '1'}},
  -- The rock beside the ways out, as in 2F_3R above
  EM_MAGMA_HIDEOUT_2F_1R = {{16, 34, '1'}, {18, 34, '1'}},
  EM_MAGMA_HIDEOUT_2F_2R = {{9, 23, '1'}, {11, 23, '1'}},
  EM_MAGMA_HIDEOUT_3F_3R = {{15, 22, '1'}, {17, 22, '1'}},
  EM_MAGMA_HIDEOUT_3F_1R = {{6, 22, '1'}, {8, 22, '1'}, {21, 8, 'N4:5'}, {21, 9, 'N3:4'}},
  EM_MAGMA_HIDEOUT_4F = {{21, 22, '1'}, {46, 6, 'N6:7'}, {46, 7, 'N5:6'}},
  -- Boulders stand on level ground, and the slopes beside four of them are whole
  EM_MAGMA_HIDEOUT_1F = {{32, 6, '2'}, {33, 6, '2'}, {32, 7, '2'}, {33, 7, '2'}, {29, 14, '2'}, {30, 14, '2'}, {29, 15, '2'}, {30, 15, '2'},
    {7, 25, '2'}, {8, 25, '2'}, {7, 26, '2'}, {8, 26, '2'}, {13, 25, '2'}, {14, 25, '2'}, {13, 26, '2'}, {14, 26, '2'},
    {19, 27, '3'}, {20, 27, '3'}, {19, 28, '3'}, {20, 28, '3'}, {15, 34, '3'}, {16, 34, '3'}, {15, 35, '3'}, {16, 35, '3'},
    {31, 7, 'E1:2'}, {28, 14, 'E1:2'}, {28, 15, 'E1:2'}, {12, 25, 'E1:2'}, {12, 26, 'E1:2'}, {9, 25, 'W1:2'}, {9, 26, 'W1:2'}},
  -- The trees to the right of two of Fortree's houses stand on the ground, not on the deck
  EM_FORTREE_CITY = {{34, 2, 'o0'}, {34, 3, 'o0'}, {34, 4, 'o0'}, {39, 12, 'o0'}, {39, 13, 'o0'}, {39, 14, 'o0'}},
  -- The cliff's far corner rises as evenly as the rest of it
  EM_MT_PYRE_SUMMIT = {{47, 7, 'E20:21'}, {47, 8, 'E20:21'}, {48, 8, 'E21:22'}, {49, 9, 'E22:23'}},
  -- The rock beside the hot spring's steps is as high as the pool's edge
  EM_LAVARIDGE_TOWN = {{7, 2, '0'}},
  -- The railings of the Cycling Road's stairs start from the ground, and so do two corners and the trees beside the road
  EM_ROUTE110 = {{20, 11, '0'}, {23, 11, '0'}, {20, 12, '0'}, {23, 12, '0'}, {20, 13, '0'}, {23, 13, '0'}, {27, 89, '0'}, {30, 89, '0'}, {27, 90, '0'}, {30, 90, '0'}, {27, 91, '0'}, {30, 91, '0'},
    {25, 12, '0'}, {29, 12, '0'}, {30, 12, 'o0'}, {24, 13, 'o0'}, {25, 13, 'o0'}, {25, 14, 'o0'}, {25, 15, 'o0'}, {25, 16, 'o0'}, {25, 17, 'o0'}, {25, 18, 'o0'}, {25, 19, 'o0'}, {29, 13, 'o0'}, {29, 14, 'o0'},
    {29, 15, 'o0'}, {29, 16, 'o0'}, {29, 17, 'o0'}, {29, 18, 'o0'}, {29, 19, 'o0'}, {30, 14, 'o0'}, {30, 15, 'o0'}, {30, 16, 'o0'}, {30, 19, 'o0'}, {31, 13, 'o0'}},
  -- The thin end of the rock is as high as the rest
  EM_ROUTE105 = {{32, 46, 'W0:1'}, {33, 46, 'N0:1'}, {32, 47, 'W0:1'}, {32, 48, 'W0:1'}, {31, 49, 'NEo0:1'}, {32, 49, 'NWo0:1'}},
  -- The boulder below the plateau stands on the lawn, which is level behind it
  EM_ROUTE111 = {{16, 98, '2'}, {17, 99, '2'}, {16, 100, '2'}, {17, 100, '2'}, {16, 101, '2'}, {17, 101, '2'}},
  -- Two short walls are as high as the rock beside them, and the ground under a boulder is level
  EM_ROUTE114 = {{16, 53, '1'}, {16, 54, '1'}, {18, 55, '1'}, {18, 56, '1'}, {18, 57, '1'},
    {7, 52, '1'}, {8, 52, '1'}, {7, 53, '1'}, {8, 53, '1'},
    {26, 63, '2'}, {27, 63, '2'}, {26, 64, '2'}, {27, 64, '2'},
    {6, 67, '3'}, {7, 67, '3'}, {6, 68, '3'}, {7, 68, '3'},
    {22, 38, '0'}, {23, 38, '0'}, {22, 39, '0'}, {23, 39, '0'},
    {23, 40, '0'}, {24, 40, '0'}, {23, 41, '0'}, {24, 41, '0'},
    {20, 49, '0'}, {21, 49, '0'}, {20, 50, '0'}, {21, 50, '0'}},
  EM_ROUTE112 = {{25, 8, '1'}, {26, 8, '1'}, {25, 9, '1'}, {26, 9, '1'},
    {26, 13, '1'}, {27, 13, '1'}, {26, 14, '1'}, {27, 14, '1'}},
  EM_ROUTE113 = {{47, 12, '0'}, {48, 12, '0'}, {47, 13, '0'}, {48, 13, '0'},
    {57, 13, '0'}, {58, 13, '0'}, {57, 14, '0'}, {58, 14, '0'}},
  EM_MT_PYRE_EXTERIOR = {{15, 3, '20'}, {16, 3, '20'}, {15, 4, '20'}, {16, 4, '20'},
    {23, 3, '20'}, {24, 3, '20'}, {23, 4, '20'}, {24, 4, '20'},
    {15, 6, '20'}, {16, 6, '20'}, {15, 7, '20'}, {16, 7, '20'},
    {23, 6, '20'}, {24, 6, '20'}, {23, 7, '20'}, {24, 7, '20'}},
  EM_ROUTE125 = {{18, 5, '0'}, {17, 9, '0'}, {16, 11, '0'}, {45, 15, '0'}, {46, 15, '0'}, {45, 16, '0'}, {46, 16, '0'},
    {43, 17, '0'}, {44, 17, '0'}, {43, 18, '0'}, {44, 18, '0'},
    {47, 17, '0'}, {48, 17, '0'}, {47, 18, '0'}, {48, 18, '0'},
    {46, 27, '0'}, {47, 27, '0'}, {46, 28, '0'}, {47, 28, '0'}},
  EM_ROUTE108 = {{25, 1, '0'}, {26, 1, '0'}, {25, 2, '0'}, {26, 2, '0'},
    {29, 1, '0'}, {30, 1, '0'}, {29, 2, '0'}, {30, 2, '0'},
    {20, 2, '0'}, {21, 2, '0'}, {20, 3, '0'}, {21, 3, '0'},
    {3, 3, '0'}, {4, 3, '0'}, {3, 4, '0'}, {4, 4, '0'},
    {25, 3, '0'}, {26, 3, '0'}, {25, 4, '0'}, {26, 4, '0'},
    {39, 3, '0'}, {40, 3, '0'}, {39, 4, '0'}, {40, 4, '0'},
    {10, 4, '0'}, {11, 4, '0'}, {10, 5, '0'}, {11, 5, '0'},
    {52, 15, '0'}, {53, 15, '0'}, {52, 16, '0'}, {53, 16, '0'},
    {15, 16, '0'}, {16, 16, '0'}, {15, 17, '0'}, {16, 17, '0'}},
  EM_ROUTE124 = {{65, 2, '1'}, {66, 2, '1'}, {65, 3, '1'}, {66, 3, '1'},
    {38, 11, '1'}, {39, 11, '1'}, {38, 12, '1'}, {39, 12, '1'},
    {46, 18, '1'}, {47, 18, '1'}, {46, 19, '1'}, {47, 19, '1'},
    {50, 18, '2'}, {51, 18, '2'}, {50, 19, '2'}, {51, 19, '2'},
    {54, 18, '1'}, {55, 18, '1'}, {54, 19, '1'}, {55, 19, '1'},
    {6, 34, '1'}, {7, 34, '1'}, {6, 35, '1'}, {7, 35, '1'},
    {10, 37, '1'}, {11, 37, '1'}, {10, 38, '1'}, {11, 38, '1'},
    {71, 75, '1'}, {72, 75, '1'}, {71, 76, '1'}, {72, 76, '1'},
    {75, 75, '1'}, {76, 75, '1'}, {75, 76, '1'}, {76, 76, '1'},
    {76, 78, '2'}, {77, 78, '2'}, {76, 79, '2'}, {77, 79, '2'}},
  EM_MOSSDEEP_CITY = {{6, 38, '1'}, {7, 38, '1'}, {6, 39, '1'}, {7, 39, '1'}, {78, 26, 'NWo0:0.5'}, {60, 5, '0'}, {61, 5, 'o0'}},
  EM_ROUTE128 = {{79, 14, '0'}, {80, 14, '0'}, {79, 15, '0'}, {80, 15, '0'},
    {68, 28, '0'}, {69, 28, '0'}, {68, 29, '0'}, {69, 29, '0'},
    {73, 28, '0'}, {74, 28, '0'}, {73, 29, '0'}, {74, 29, '0'},
    {30, 31, '0'}, {31, 31, '0'}, {30, 32, '0'}, {31, 32, '0'},
    {60, 33, '0'}, {61, 33, '0'}, {60, 34, '0'}, {61, 34, '0'}},
  EM_ROUTE134 = {{41, 16, '0'}, {42, 16, '0'}, {41, 17, '0'}, {42, 17, '0'}},
  -- The rock between two higher ones is one height, and the rock under a boulder is level
  EM_ROUTE127 = {{21, 71, '1'}, {22, 71, '1'}, {21, 72, '1'}, {22, 72, '1'},
    {0, 17, '2'}, {1, 17, '2'}, {0, 18, '2'}, {1, 18, '2'},
    {9, 1, '1'}, {10, 1, '1'}, {9, 2, '1'}, {10, 2, '1'}, {38, 13, '1'}, {39, 13, '1'}, {38, 14, '1'}, {39, 14, '1'},
    {11, 70, 'W0:1'}, {12, 70, 'E0:1'}, {11, 71, 'W0:1'}, {12, 71, 'E0:1'}, {11, 72, 'W0:1'}, {12, 72, 'E0:1'}},
  -- The cliff's foot goes on behind the Weather Institute
  EM_ROUTE119 = {{4, 26, 'N6:7'}, {5, 26, 'N6:7'}, {6, 26, 'N6:7'}, {7, 26, 'N6:7'}, {8, 26, 'N6:7'}},
  -- The left corner of the room is as high as the rest of its rim
  EM_UNDERWATER_SEAFLOOR_CAVERN = {{0, 7, '0'}, {1, 7, '0'}, {2, 7, '0'}, {0, 8, '0'}, {1, 8, '0'}, {2, 8, '0'}, {3, 8, '0'}},
  -- The south half of the bridge is as high as the north half
  EM_METEOR_FALLS_1F_1R = {{19, 19, '7'}, {20, 19, '7'}, {21, 19, '7'}},
  EM_JAGGED_PASS = {
    -- The ground under the rock over the cave, which has a shape of its own (made.lua)
    {15, 16, 'N4:5'}, {16, 16, 'N4:5'}, {17, 16, 'N4:5'}, {15, 17, '4'}, {16, 17, '4'}, {17, 17, '4'},
    -- The way beside the fence is as high as the ground to its left
    {13, 13, 'sN5.5:6'}, {13, 14, 'N5:5.5'}, {13, 15, '5'}, {13, 16, 'N4:5'},
    -- The ground south of the ledge with the bike stones is lower than what's north of it, and the cliff beside them goes up to the ground east of it
    {18, 28, 'N1.5:2'}, {19, 28, 'W1.5:2'}, {20, 27, '2'}, {21, 27, '2'}, {22, 27, '2'}, {23, 27, '2'},
    {20, 28, '1.5'}, {21, 28, '1.5'}, {18, 29, '1.5'}, {19, 29, '1.5'}, {20, 29, '1.5'}, {21, 29, '1.5'}, {19, 30, '1.5'}, {20, 30, '1.5'}, {21, 30, '1.5'},
    {22, 28, 'E1.5:2'}, {22, 29, 'E1.5:2'}, {22, 30, 'E1.5:2'},
  },
}
-- The hills and the sky below Navel Rock's top
local BELOW = {[0x33C] = true, [0x343] = true, [0x344] = true, [0x345] = true, [0x346] = true, [0x347] = true, [0x34C] = true, [0x35B] = true, [0x35C] = true, [0x35D] = true, [0x363] = true, [0x365] = true}
-- The upper half of the doorways in Seafloor Cavern and two caves like it
local ARCH = {general__cave = 0x2FE, general__pacifidlog = 0x289}
-- A rock at sea or on a shoal, three to seven blocks wide and two to four deep, that stands alone: how wide and deep it is if it starts at this cell.
-- `at` gives a cell's block.
local ROCK = {nw = {}, ne = {}, back = {}, west = {}, east = {}, sw = {}, se = {}}
for part, mids in pairs({nw = {0x33B, 0x172, 0x175, 0x15E}, ne = {0x33D, 0x174, 0x176, 0x15F}, back = {0x33C, 0x17B, 0x157}, west = {0x17A, 0x166},
  east = {0x17C, 0x167}, sw = {0x182, 0x17D, 0x16E}, se = {0x184, 0x17E, 0x16F}}) do
  for _, mid in ipairs(mids) do ROCK[part][mid] = true end
end
-- Two that overlap share two blocks: the front left of the one behind, and the back right of the one in front. In a rock's back row such a
-- block is read as the one in front has it, in any other row as the one behind has it. The last of a chain can be two blocks wide.
local BACK, FRONT = {[0x0BE] = 0x157, [0x0BF] = 0x157, [0x074] = 0x15F, [0x166] = 0x15E}, {[0x0BE] = 0x16E, [0x0BF] = 0x16E, [0x074] = 0x079, [0x166] = 0x16E}
local function outline(at, x, z)
  if not ROCK.nw[at(x, z)] then return end
  local w = 1
  while w < 6 and ROCK.back[at(x + w, z)] do w = w + 1 end
  if w < (at(x, z, true) == 0x166 and 1 or 2) or not ROCK.ne[at(x + w, z)] then return end
  for d = 1, 3 do
    local first, last, inner = at(x, z + d), at(x + w, z + d), nil
    for i = 1, w - 1 do
      local mid = at(x + i, z + d)
      if mid ~= 0x071 and mid ~= 0x079 or inner and inner ~= mid then return end
      inner = mid
    end
    if inner == 0x079 or w == 1 then return ROCK.sw[first] and ROCK.se[last] and w + 1, d + 1 end
    if not (ROCK.west[first] and ROCK.east[last]) then return end
  end
end
-- Where a point of such a rock is in its picture, across and down from the picture's top left corner. Behind the top there's no picture, so
-- that side has the top's again, turned round. The corners of the picture have water in them, and at the right there's the rock's shadow on it.
function P.pixel(across, down, left, right)
  if down < 5 then down = min(15, 10 - down) end
  local corner = max(0, 16 - down)
  if left then across = max(across, left + 3 + corner) end
  if right then across = min(across, right - 5 - corner) end
  return across, down
end
-- Its width and depth, and its blocks row by row
function P.wideRock(at, x, z)
  -- The two big ones in the bay at Lilycove are a boulder's shape at twice its size
  if at(x + 1, z + 1) == 0x0EE and at(x + 2, z + 1) == 0x0EF and at(x + 1, z + 2) == 0x07B and at(x + 2, z + 2) == 0x07D and at(x, z + 3) == 0x16E and at(x + 3, z + 3) == 0x16F then
    local mids = {w = 4, d = 4, cone = true}
    for j = 0, 3 do for i = 0, 3 do mids[#mids + 1] = at(x + i, z + j) end end
    return 4, 4, mids
  end
  for try = 1, 2 do
    local function own(i, j, plain) local mid = at(i, j) return not plain and try == 2 and (j == z and BACK or FRONT)[mid] or mid end
    local w, d = outline(own, x, z)
    if w then
      local mids = {w = w, d = d}
      for j = 0, d - 1 do for i = 0, w - 1 do mids[#mids + 1] = own(x + i, z + j) end end
      -- One of two blocks by two is an ordinary boulder
      if w == 2 then mids.w = nil end
      return w, d, mids
    end
  end
end
-- Where a changed map's squares went: `to` has the first place of each one it had, and `wide` how wide it was
local MOVES = {}
local function movesOf(id)
  local raw = H.raw()[id]
  if MOVES[id] == nil then
    MOVES[id] = false
    if raw and raw.from then
      local to = {}
      for i, from in ipairs(raw.from) do if from > 0 and not to[from] then to[from] = i end end
      MOVES[id] = {to = to, wide = raw.was}
    end
  end
  return MOVES[id]
end
-- The place in a map's list of what a table has at x, z, or nil when a mod took that square out
local function placeOf(id, wide, x, z)
  local moves = movesOf(id)
  if moves then return moves.to[z * moves.wide + x + 1] end
  return z * wide + x + 1
end
-- A changed map's heights go where its squares went. This runs more than once, so they're always moved from where they were at first.
local FIRST
local function move(maps)
  local stairs = voxel.V.data('gen3_stair_terraces')
  local first = not FIRST
  FIRST = FIRST or {}
  for id, raw in pairs(H.raw()) do
    local moves = movesOf(id)
    if moves then
      if first and maps[id] then FIRST[id] = {maps[id][1], maps[id][2], maps[id][3]} end
      if FIRST[id] then
        local tokens, moved = {}, {}
        for token in FIRST[id][3]:gmatch('%S+') do tokens[#tokens + 1] = token end
        for i, from in ipairs(raw.from) do moved[i] = tokens[from] or '.' end
        maps[id] = {raw.width, raw.height, table.concat(moved, ' ')}
      end
      local own = first and stairs[id]
      if own then
        -- Where the squares of a rectangle went. The numbers of its corners are part of it.
        local function squares(x0, y0, x1, y1)
          local list = {}
          for y = max(y0, 0), y1 do
            for x = max(x0, 0), min(x1, moves.wide - 1) do
              local i = moves.to[y * moves.wide + x + 1]
              if i then list[#list + 1] = {(i - 1) % raw.width, floor((i - 1) / raw.width)} end
            end
          end
          return list
        end
        local cells = {}
        for _, c in ipairs(own.cells or {}) do
          local wide = c[5] ~= nil
          for _, s in ipairs(squares(c[1], c[2], wide and c[3] or c[1], wide and c[4] or c[2])) do cells[#cells + 1] = {s[1], s[2], wide and c[5] or c[3]} end
        end
        own.cells = own.cells and cells
        for _, pin in ipairs(own.pins or {}) do
          if pin[5] then
            local box = {1e9, 1e9, -1, -1}
            for _, s in ipairs(squares(unpack(pin[5]))) do
              box = {min(box[1], s[1]), min(box[2], s[2]), max(box[3], s[1]), max(box[4], s[2])}
            end
            pin[5] = box
          end
        end
      end
      -- Shapes that the voxel mod gives by place
      local shapes = voxel.V.require('Gen3ShapesByMap').shapes
      if first and shapes[id] and shapes[id].at then
        local own, at = {}, shapes[id].at
        for k, v in pairs(shapes[id]) do own[k] = v end
        own.at = function(x, y, ...)
          local from = (raw.from[y * raw.width + x + 1] or 0) - 1
          if from >= 0 then return at(from % moves.wide, floor(from / moves.wide), ...) end
        end
        shapes[id] = own
      end
      for _, list in ipairs(own and {own.pins or {}, own.stairs or {}} or {}) do
        for n = #list, 1, -1 do
          local i = moves.to[list[n][2] * moves.wide + list[n][1] + 1]
          if i then list[n][1], list[n][2] = (i - 1) % raw.width, floor((i - 1) / raw.width) else table.remove(list, n) end
        end
      end
    end
  end
end
-- A rock at sea or on a shoal of any other outline, with one level: its cells, if it stands alone and has its top left corner at this cell.
-- `seen` keeps the cells already looked at. A boulder may touch it.
local LUMP, AROUND = {[0x071] = true, [0x079] = true, [0x33E] = true, [0x0DF] = true, [0x0B4] = true, [0x074] = true, [0x089] = true, [0x08A] = true, [0x0BE] = true, [0x0BF] = true}, {}
-- The blocks that end a rock at the right, at the left, at the front and at the back. Two rocks that touch are two.
local RIGHT, LEFT, FOOT, REAR = {}, {}, {[0x079] = true}, {}
for part, sides in pairs({nw = {LEFT, REAR}, ne = {RIGHT, REAR}, back = {REAR}, west = {LEFT}, east = {RIGHT}, sw = {LEFT, FOOT}, se = {RIGHT, FOOT}}) do
  for mid in pairs(ROCK[part]) do
    LUMP[mid] = true
    for _, side in ipairs(sides) do side[mid] = true end
  end
end
for _, mid in ipairs({0x170, 0x14E, 0x14F, 0x150, 0x151, 0x158, 0x159, 0x162, 0x163, 0x168, 0x169, 0x16A, 0x16B, 0x194, 0x19B, 0x19C, 0x19E, 0x1A3,
  0x1A4, 0x1AD, 0x1AE, 0x1AF, 0x1B5, 0x1B7, 0x1BD, 0x1BE, 0x1BF, 0x23E, 0x23F, 0x246, 0x247, 0x24E, 0x24F, 0x256,
  0x257, 0x25E, 0x25C, 0x25F, 0x263, 0x266, 0x267, 0x26B, 0x26C}) do AROUND[mid] = true end
-- Mossdeep's white rock is the brown one in other colours
local WHITE = {[0x338] = 0x33B, [0x339] = 0x33C, [0x33A] = 0x33D, [0x340] = 0x17A, [0x341] = 0x071, [0x342] = 0x17C, [0x348] = 0x17D, [0x349] = 0x079, [0x34A] = 0x17E,
  [0x2A4] = 0x0B4, [0x2A5] = 0x0B4, [0x2AC] = 0x0B4, [0x2AD] = 0x0B4, [0x2B4] = 0x0B4, [0x2B5] = 0x0B4}
-- A block by its number and tileset, for the rules above and below. In Mossdeep's, most of the sea has blocks of its own.
function P.rockBlock(mid, pair)
  if pair:sub(1, 9) ~= 'general__' then return end
  if pair ~= 'general__mossdeep' then return mid end
  local sea = mid == 0x201 or mid >= 0x204 and mid < 0x240 or mid == 0x260 or mid == 0x261 or mid >= 0x265 and mid < 0x26A or mid >= 0x26D and mid < 0x290
  return WHITE[mid] or sea and 0x170 or mid
end
local function boulder(at, x, z)
  for j = z - 1, z do for i = x - 1, x do
    local a, b, c, d = at(i, j), at(i + 1, j), at(i, j + 1), at(i + 1, j + 1)
    if c == 0x17D and d == 0x17E and (a == 0x175 and b == 0x176 or a == 0x33B and b == 0x33D) or a == 0x15E and b == 0x15F and c == 0x16E and d == 0x16F then return true end
    -- One can be three blocks long
    for k = j - 1, j do
      if at(i, k) == 0x15E and at(i + 1, k) == 0x15F and at(i, k + 1) == 0x166 and at(i + 1, k + 1) == 0x167 and at(i, k + 2) == 0x16E and at(i + 1, k + 2) == 0x16F then return true end
    end
  end end
end
function P.lump(at, x, z, seen)
  local function key(i, j) return j * 4096 + i end
  if seen[key(x, z)] or not ROCK.nw[at(x, z)] or boulder(at, x, z) then return end
  local cells, alone, n = {{x, z}}, true, 1
  local x0, x1, z0, z1 = x, x, z, z
  seen[key(x, z)] = true
  while cells[n] do
    local i, j = cells[n][1], cells[n][2]
    x0, x1, z0, z1 = min(x0, i), max(x1, i), min(z0, j), max(z1, j)
    for _, by in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
      local a, b = i + by[1], j + by[2]
      local mid, own = at(a, b), at(i, j)
      local first, second = own, mid
      if by[1] + by[2] < 0 then first, second = mid, own end
      local apart = by[2] == 0 and (RIGHT[first] or LEFT[second]) or by[1] == 0 and (FOOT[first] or REAR[second])
      if LUMP[mid] and not boulder(at, a, b) then
        if not apart and not seen[key(a, b)] then seen[key(a, b)] = true; cells[#cells + 1] = {a, b} end
      elseif not AROUND[mid] and not (mid and boulder(at, a, b)) then alone = false end
    end
    n = n + 1
  end
  if not alone or #cells < 5 or x1 - x0 > 15 or z1 - z0 > 15 then return end
  return {cells = cells, x = x0, z = z0, w = x1 - x0 + 1, d = z1 - z0 + 1}
end
-- The squares of each map with such a rock, which are level with the sea. They're looked for once, since this runs for every map that's built,
-- and again when a map's other version has other blocks in it. `first` has the blocks of the map as it starts.
local LEVELLED = {}
-- Mirage Island's sand
local BEACH = {[0x124] = true, [0x18D] = true, [0x19F] = true, [0x1A5] = true, [0x1A6] = true}
function P.levels()
  local maps = voxel.V.data('gen3_heightmaps')
  for id, map in pairs(HEIGHTS) do maps[id] = {map[1], map[2], map[3]} end
  move(maps)
  for id, cells in pairs(LEVELS) do
    local map, tokens = maps[id], {}
    if map then
      for token in map[3]:gmatch('%S+') do tokens[#tokens + 1] = token end
      for _, c in ipairs(cells) do
        local at = placeOf(id, map[1], c[1], c[2])
        if at then tokens[at] = c[3] end
      end
      map[3] = table.concat(tokens, ' ')
    end
  end
  local top = maps.EM_NAVEL_ROCK_TOP
  if top then
    local tokens = {}
    for token in top[3]:gmatch('%S+') do tokens[#tokens + 1] = token end
    for i, block in ipairs(H.raw().EM_NAVEL_ROCK_TOP.blocks) do
      if BELOW[bit.band(block, 0x3FF)] then tokens[i] = '0' end
    end
    top[3] = table.concat(tokens, ' ')
  end
  -- A doorway's upper half is a dark arch in the wall. The height map has it level with the floor, which left a gap in the rock. As part of the
  -- wall, the voxel mod stands an arch there.
  for id, map in pairs(maps) do
    local raw = H.raw()[id]
    local arch = raw and ARCH[raw.pair]
    if arch then
      local tokens = {}
      for token in map[3]:gmatch('%S+') do tokens[#tokens + 1] = token end
      for i, block in ipairs(raw.blocks) do
        if bit.band(block, 0x3FF) == arch then
          local left, right = (tokens[i - 1] or ''):match('^N[%d.]+:([%d.]+)$'), (tokens[i + 1] or ''):match('^N[%d.]+:([%d.]+)$')
          if left and right then tokens[i] = tostring(min(tonumber(left), tonumber(right))) end
        end
      end
      map[3] = table.concat(tokens, ' ')
    end
  end
  -- The Battle Frontier's flags hang over the sea
  local frontier = maps.EM_BATTLE_FRONTIER_OUTSIDE_WEST
  if frontier then
    local w, tokens = frontier[1], {}
    for token in frontier[3]:gmatch('%S+') do tokens[#tokens + 1] = token end
    local blocks = H.raw().EM_BATTLE_FRONTIER_OUTSIDE_WEST.blocks
    for i = 1, #tokens do
      if bit.band(blocks[i], 0x3FF) == Made.FLAG then
        for _, at in ipairs({i, i + 1, i + w, i + w + 1}) do tokens[at] = '0' end
      end
    end
    frontier[3] = table.concat(tokens, ' ')
  end
  for id, stretches in pairs(TERRACES) do
    local map, tokens = maps[id], {}
    if map then
      for token in map[3]:gmatch('%S+') do tokens[#tokens + 1] = token end
      for _, stretch in ipairs(stretches) do
        local z, only = stretch[2], stretch[4]
        local raw = only and H.raw()[id]
        local there = not only or raw and bit.band(raw.blocks[placeOf(id, map[1], only[1], only[2]) or 0] or 0, 0x3FF) == only[3]
        for row in (there and stretch[3] or ''):gmatch('[^\n]+') do
          local x = stretch[1]
          for token in row:gmatch('%S+') do
            local at = token ~= '.' and placeOf(id, map[1], x, z)
            if at then tokens[at] = token end
            x = x + 1
          end
          z = z + 1
        end
      end
      map[3] = table.concat(tokens, ' ')
    end
  end
  -- The far edge of a rock's top is as high as the top in front of it. In some places the height map has a slope up from there, to a step the
  -- game doesn't have.
  for id, map in pairs(maps) do
    local raw = H.raw()[id]
    if raw and raw.pair:sub(1, 9) == 'general__' then
      local w, tokens, changed = map[1], {}, false
      for token in map[3]:gmatch('%S+') do tokens[#tokens + 1] = token end
      local function midAt(x, z) return x >= 0 and x < raw.width and z >= 0 and bit.band(raw.blocks[z * raw.width + x + 1] or 0, 0x3FF) or 0 end
      for i, token in ipairs(tokens) do
        local x, z = (i - 1) % w, floor((i - 1) / w)
        local mid = midAt(x, z)
        -- What stands in the sea is at sea level. In some places the height map has it higher, and the water on it with it.
        if (AT_SEA[mid] or raw.pair == 'general__mossdeep' and (mid == 0x33B or mid == 0x33D)) and (tonumber((token:gsub('^o', ''))) or 0) > 0 then
          for _, at in ipairs({{0, -1}, {-1, 0}, {1, 0}, {0, 1}, {-1, -1}, {1, -1}, {-1, 1}, {1, 1}}) do
            local beside, level = midAt(x + at[1], z + at[2]), tokens[i + at[1] + at[2] * w]
            -- Mossdeep's tileset has more blocks of plain sea, and one of dark water
            local sea = beside == 0x170 or raw.pair == 'general__mossdeep' and beside >= 0x207 and beside <= 0x223
            if sea and level == '0' or AT_SEA[beside] and level == 'o0' then tokens[i], changed = 'o0', true break end
          end
        end
        -- A bigger rock's corner that has the picture of a boulder is as high as the wall beside it, or as the one behind it
        local above = z > 0 and midAt(x, z - 1)
        local left = mid == 0x17D and x + 1 < raw.width and (midAt(x + 1, z) ~= 0x17E or above and above ~= 0x175 and above ~= 0x33B)
        local right = mid == 0x17E and x > 0 and (midAt(x - 1, z) ~= 0x17D or above and above ~= 0x176 and above ~= 0x33D)
        if (left or right) and x < w and not token:match('^N[EW]o') then
          local rise = (tokens[i + (left and 1 or -1)] or ''):match('^N[EWio]*([%d.]+:[%d.]+)$') or (tokens[i - w] or ''):match('^[NEW][EWio]*([%d.]+:[%d.]+)$')
          if rise then tokens[i], changed = (left and 'NEo' or 'NWo') .. rise, true end
        end
        local low = mid >= 0x068 and mid <= 0x06D and token:match('^[NEW]([%d.]+):')
        if low and tokens[i + w] == low then
          local behind = tokens[i - w]
          behind = behind and tonumber((behind:gsub('^o', '')))
          if not tokens[i - w] or behind and behind <= tonumber(low) then tokens[i], changed = low, true end
        end
      end
      if changed then map[3] = table.concat(tokens, ' ') end
    end
  end
  -- Where a ridge on the sea floor ends or steps sideways, the height map can have a slope with level ground of one height on all sides. The
  -- game draws only the ridge's dark edge there, so it's level. The height map has nothing south of its last row.
  for id, map in pairs(maps) do
    if id:find('^EM_UNDERWATER_') then
      local w, tokens, level = map[1], {}, {}
      for token in map[3]:gmatch('%S+') do tokens[#tokens + 1] = token end
      -- The floor of the rooms at the end of a dive is level, and so is the rim in front of it
      local blocks = (H.raw()[id] or EMPTY).blocks or EMPTY
      local room = false
      for i = 1, #tokens do room = room or bit.band(blocks[i] or 0, 0x3FF) == 0x228 end
      for i, token in ipairs(room and tokens or EMPTY) do
        local mid = bit.band(blocks[i] or 0, 0x3FF)
        if (mid == 0x228 or mid == 0x20B) and token:find(':', 1, true) then tokens[i] = '0' end
      end
      for i, token in ipairs(tokens) do
        local side = tonumber(tokens[i - 1])
        if token:find(':', 1, true) and i % w > 1 and side and side == tonumber(tokens[i + 1]) and side == tonumber(tokens[i - w]) and side == tonumber(tokens[i + w] or side) then
          level[i] = tokens[i - 1]
        end
      end
      for i, token in pairs(level) do tokens[i] = token end
      map[3] = table.concat(tokens, ' ')
    end
  end
  voxel.V.wideRock, voxel.V.lump = P.wideRock, P.lump
  voxel.V.islands, voxel.V.rockBlock = ISLANDS, P.rockBlock
  -- Last, so that nothing lifts one of them again
  for id, map in pairs(maps) do
    local raw = H.raw()[id]
    local known = LEVELLED[id]
    if raw and raw.pair:sub(1, 9) == 'general__' and not (known and known.blocks == raw.blocks) then
      local w, h, low, done = map[1], #raw.blocks / map[1], {blocks = raw.blocks}, {}
      -- A rock can lie across the border of two maps
      local world
      local function at(x, z)
        if x >= 0 and x < w and z >= 0 and z < h then return P.rockBlock(bit.band(raw.blocks[z * w + x + 1], 0x3FF), raw.pair) end
        world = world or H.Map.computeWorld(H.maps(), id, 1)
        for _, e in ipairs(world) do
          local o = e.def.midLayout
          local u, v = x - e.ox, z - e.oy
          if u >= 0 and v >= 0 and u < o.width and v < o.height then return P.rockBlock(o:midAt(u, v), o.pair) end
        end
        -- The sea goes on where no map is joined
        return 0x170
      end
      local function level(x, z)
        if x >= 0 and x < w and z >= 0 and z < h then low[#low + 1] = z * w + x + 1 end
      end
      for z = -4, h - 1 do for x = -7, w - 1 do
        local wide, deep = P.wideRock(at, x, z)
        if wide then
          for j = 0, deep - 1 do for k = 0, wide - 1 do
            level(x + k, z + j)
            done[(z + j) * 4096 + x + k] = true
          end end
        end
      end end
      local seen = {}
      local function left(x, z) return done[z * 4096 + x] and 0x170 or at(x, z) end
      for z = -15, h - 1 do for x = -15, w - 1 do
        local lump = P.lump(left, x, z, seen)
        if lump then for _, c in ipairs(lump.cells) do level(c[1], c[2]) end end
      end end
      low.first = known and known.first or raw.blocks
      -- With Mirage Island, Route 130 has sea, shoals and a beach where it had rocks. In Shoal Cave the tide stands higher than that.
      for i, block in ipairs(not id:find('SHOAL_CAVE') and low.first ~= raw.blocks and raw.blocks or {}) do
        local mid = P.rockBlock(bit.band(block, 0x3FF), raw.pair)
        -- From 0x200 on, a number is another block in each tileset
        if block ~= low.first[i] and mid < 0x200 and (AROUND[mid] or id == 'EM_ROUTE130' and BEACH[mid]) then low[#low + 1] = i end
      end
      LEVELLED[id], known = low, low
    end
    if known and known[1] then
      local tokens = {}
      for token in map[3]:gmatch('%S+') do tokens[#tokens + 1] = token end
      for _, i in ipairs(known) do tokens[i] = '0' end
      map[3] = table.concat(tokens, ' ')
    end
  end
  return maps
end
-- The shape of such a rock. Its foot is the outline of its cells, a little inside them and rounded, and from there it rises as a wider rock
-- does. `piece` takes a block, four corners, a kind and the block's tileset.
function P.mound(lump, y0, piece)
  local W, D, own = lump.w * 16, lump.d * 16, {}
  for _, c in ipairs(lump.cells) do own[(c[2] - lump.z) * lump.w + c[1] - lump.x] = c end
  local function cell(u, v) return u >= 0 and v >= 0 and u < W and v < D and own[floor(v / 16) * lump.w + floor(u / 16)] or nil end
  -- One pixel a step, with a margin of eight round it
  local M = 8
  local across, down, field = W + 2 * M, D + 2 * M, {}
  for v = 0, down - 1 do for u = 0, across - 1 do
    local a, b = u - M, v - M
    field[v * across + u] = cell(a - 2, b) and cell(a + 2, b) and cell(a, b + 2) and cell(a, b - 12) and cell(a - 2, b - 12) and cell(a + 2, b - 12) and 1 or 0
  end end
  for _ = 1, 3 do for _, step in ipairs({{1, across, down}, {across, down, across}}) do
    local blurred = {}
    for line = 0, step[3] - 1 do
      local first, sum = line * (step[1] == 1 and across or 1), 0
      for i = -4, step[2] - 1 do
        sum = sum + (i + 4 < step[2] and field[first + (i + 4) * step[1]] or 0) - (i - 5 >= 0 and field[first + (i - 5) * step[1]] or 0)
        if i >= 0 then blurred[first + i * step[1]] = sum / 9 end
      end
    end
    field = blurred
  end end
  local rim = {}
  for v = 0, down - 2 do for u = 0, across - 2 do
    local a, right, below = field[v * across + u] - .5, field[v * across + u + 1] - .5, field[(v + 1) * across + u] - .5
    if a * right < 0 then rim[#rim + 1] = {u + a / (a - right), v} end
    if a * below < 0 then rim[#rim + 1] = {u, v + a / (a - below)} end
  end end
  local high, points = lump.d == 2 and 19 or 22, {}
  local function point(u, v)
    local n = v * across + u
    local p = points[n]
    if not p then
      local best, at = 1e9, nil
      for _, q in ipairs(rim) do
        local far = (q[1] - u) ^ 2 + (q[2] - v) ^ 2
        if far < best then best, at = far, q end
      end
      local inside = field[n] >= .5
      if inside then p = {u - M, high * (1 - (1 - min(1, best ^ .5 / 14)) ^ 4.8), v - M, true} else p = {at[1] - M, 0, at[2] - M, false} end
      points[n] = p
    end
    return p
  end
  local patch
  function patch(u, v, size)
    local four = {point(u, v), point(u + size, v), point(u + size, v + size), point(u, v + size)}
    local lowest, highest = min(four[1][2], four[2][2], four[3][2], four[4][2]), max(four[1][2], four[2][2], four[3][2], four[4][2])
    if size == 2 and highest - lowest > 3 then
      -- Steep, so in finer steps
      for j = 0, 1 do for i = 0, 1 do patch(u + i, v + j, 1) end end
    elseif four[1][4] or four[2][4] or four[3][4] or four[4][4] then
      local corners, a, b = {}, 0, 0
      for n, p in ipairs(four) do
        -- The picture shows it from the front, as far up as it's high
        local row = floor(p[3] / 16)
        while row > 0 and cell(p[1], row * 16 - 8) do row = row - 1 end
        local left, right = floor(p[1] / 16) * 16, floor(p[1] / 16) * 16 + 16
        local mid = max(row * 16 + 1, min(D - 1, p[3] - p[2]))
        local i, k = P.pixel(p[1], p[3] - p[2] - row * 16, not cell(left - 1, mid) and left, not cell(right, mid) and right)
        corners[n] = {lump.x * 16 + p[1], y0 + p[2], lump.z * 16 + p[3], i, row * 16 + k}
        a, b = a + corners[n][4] / 4, b + corners[n][5] / 4
      end
      local x, z = floor(a / 16), floor(b / 16)
      local mid = cell(a, b)
      if not mid then
        local best = 1e9
        for _, c in ipairs(lump.cells) do
          local i, j = c[1] - lump.x, c[2] - lump.z
          local far = (i * 16 + 8 - a) ^ 2 + (j * 16 + 8 - b) ^ 2
          if far < best then best, x, z, mid = far, i, j, c end
        end
      end
      for _, q in ipairs(corners) do q[4], q[5] = max(.05, min(15.95, q[4] - x * 16)), max(.05, min(15.95, q[5] - z * 16)) end
      piece(mid[3], corners[1], corners[2], corners[3], corners[4], nil, mid[4])
    end
  end
  for v = 0, down - 3, 2 do for u = 0, across - 3, 2 do patch(u, v, 2) end end
end
-- The blocks of TVs and PCs that are switched on, and what they are when they're off
local SCREENS = {[0x003] = 0x002, [0x005] = 0x004}
local BEDROOM = {[0x27F] = 0x25A, [0x27E] = 0x259}

local function build(id, module, padX, padZ, folder, lit)
  do
    voxel = voxels(folder)
    P.levels()
    if not cover then own, cover, seats = models(module) end
    local back, rooms = voxel.V.require('InteriorDiorama').BACK_BY_MAP, voxel.V.require('Gen3EmeraldInteriors')
    -- The top row of these rooms' pictures is empty: the back wall stands in front of it
    back.EM_RUSTBORO_CITY_POKEMON_SCHOOL = 1
    back.EM_TRAINER_HILL_ENTRANCE = 2
    for n = 1, 5 do back['EM_FORTREE_CITY_HOUSE' .. n] = 2 end
    back.EM_FORTREE_CITY_DECORATION_SHOP = 2
    -- Stairs go up or down behind a doorway in the wall, whose picture has their steps, not in front of it
    local flights = voxel.V.require('Gen3Stairs').WALL
    for pair in pairs(flights) do flights[pair] = nil end
    -- Doorways that can be walked into are part of the wall's picture too. The voxel mod paints only the blocks nobody can enter.
    local Shell = voxel.V.require('InteriorDiorama')
    Shell.VOID_BY_MAP.EM_RUSTBORO_CITY_DEVON_CORP_1F = nil
    for map, walls in pairs(WALLS) do
      local line, tall = 1e9, 0
      for _, s in ipairs(walls) do line, tall = min(line, s[3]), max(tall, s[4]) end
      if not walls.y or walls.deck then back[map] = line end
      if not walls.y then
        Shell.HEIGHT_BY_MAP[map] = tall * 16 + 8 - (walls.clip or 0)
      end
    end
    Shell.HEIGHT_BY_MAP.EM_BATTLE_FRONTIER_BATTLE_PYRAMID_LOBBY = 120
    -- The champion's room narrows to the front: what's drawn there is the rest of its floor and the sides of its platform
    for mid = 0x2E8, 0x33F do rooms.elite_four.walls[mid] = nil end
    local paint = Shell.paintWall
    function Shell.paintWall(def, cells)
      local p, opened = Shell.forMap(def), {}
      if p and p.top and p.bounds then
        local face = floor((p.bounds[2] + .12) / 16 + .5) * 16
        for _, c in pairs(cells) do
          if c.cy >= p.top and c.cy < p.top + 2 and c.cy * 16 < face and (c.collision or 0) == 0 and not c.prop and not c.stairs then
            opened[#opened + 1] = c
            c.collision = 7
          end
        end
      end
      paint(def, cells)
      for _, c in ipairs(opened) do c.collision = 0 end
    end
    -- The school's pillars, windows and cupboards stand out from its wall by different amounts (`SHAPED`)
    for _, mid in ipairs({0x218, 0x219, 0x21A, 0x230, 0x231, 0x232, 0x233}) do rooms.pokemon_school.walls[mid] = nil end
    -- The walls of this gym are terraces seen from above, which the voxel mod would leave out but for their fronts
    rooms.sootopolis_gym.walls = {}
    rooms.mossdeep_gym.walls[0x214] = nil
    -- A corner of the railing on the department store's roof, no wall
    for _, mid in ipairs({0x27A, 0x254}) do
      voxel.V.require('Gen3ShapesByMap').shapes.EM_LILYCOVE_CITY_DEPARTMENT_STORE_ROOFTOP[mid] = {kind = 'flat', noFurniture = true}
    end
    -- Each of Trainer Hill's challenges has mazes in its own colours, and the voxel mod has shapes for some of them. The others are the
    -- same boxes on another floor. The blue bars and round posts stand on floors with colours the green ones' bars have.
    local hill = voxel.V.require('Gen3ShapesByMap').shapes.EM_TRAINER_HILL_1F
    local ob = hill[0x22B].ob
    hill[0x001] = {kind = 'flat', noFurniture = true}
    for _, low in ipairs(HILL.low) do
      local colours = {}
      for _, c in ipairs(low.floor) do colours[c] = true end
      for _, mid in ipairs(low) do
        hill[mid] = {kind = 'obwall', ground = low.ground, ob = ob, floor = colours}
        ob.hBy[mid] = low.high
      end
    end
    -- Dewford's gym is a maze of walls seen from above, and these are pieces of their tops
    for n = #rooms.dewford_gym.props, 1, -1 do
      local mid = rooms.dewford_gym.props[n][1]
      if mid == 0x220 or mid == 0x228 or mid == 0x230 or mid == 0x231 then
        table.remove(rooms.dewford_gym.props, n)
      end
    end
    -- The walls round the lava in Team Magma's hideout and in Fiery Path. The table has most of these as loose rock.
    for _, id in ipairs({'FIERY_PATH', 'MAGMA_HIDEOUT_1F', 'MAGMA_HIDEOUT_2F_1R', 'MAGMA_HIDEOUT_2F_2R', 'MAGMA_HIDEOUT_2F_3R', 'MAGMA_HIDEOUT_3F_1R',
      'MAGMA_HIDEOUT_3F_2R', 'MAGMA_HIDEOUT_3F_3R', 'MAGMA_HIDEOUT_4F'}) do
      local shapes = voxel.V.require('Gen3ShapesByMap').shapes
      shapes['EM_' .. id] = shapes['EM_' .. id] or {}
      for _, mid in ipairs({0x27B, 0x27C, 0x323, 0x32D, 0x30A, 0x30B, 0x34D, 0x2EC, 0x346, 0x347}) do
        shapes['EM_' .. id][mid] = {kind = 'caveWall', height = 28, ground = 0x271, cap = mid, side = mid}
      end
    end
    -- Trainer Hill's elevator is the Battle Tower's, but only that one is known to have a back wall
    local lifts = voxel.V.require('Gen3ShapesByMap')
    for _, part in ipairs({'shapes', 'rooms'}) do lifts[part].EM_TRAINER_HILL_ELEVATOR = lifts[part].EM_BATTLE_FRONTIER_BATTLE_TOWER_ELEVATOR end
    -- The doorway in Sky Pillar's top is painted on its wall
    voxel.V.require('Gen3ShapesByMap').shapes.EM_SKY_PILLAR_TOP = {
      [0x23C] = {kind = 'flat', reviewedSurface = true}, [0x24C] = {kind = 'cliff', height = 32, ground = 0x234, cap = 0x24C, side = 0x24C}}
    -- The corners of the border at the way into Mauville's Gym lie flat, like the rest of it
    local shocks = voxel.V.require('Gen3ShapesByMap').shapes
    shocks.EM_MAUVILLE_CITY_GYM = shocks.EM_MAUVILLE_CITY_GYM or {}
    for _, mid in ipairs({0x234, 0x235}) do shocks.EM_MAUVILLE_CITY_GYM[mid] = {kind = 'flat', reviewedSurface = true} end
    -- Two narrow pockets in the Fossil Maniac's tunnel have its floor, which the voxel mod takes for the top of the rock
    voxel.V.require('Gen3ShapesByMap').shapes.EM_ROUTE114_FOSSIL_MANIACS_TUNNEL = {[0x279] = {kind = 'flat', reviewedSurface = true}, [0x315] = {kind = 'flat', reviewedSurface = true}}
    local maze = voxel.V.require('Gen3ShapesByMap').shapes.EM_DEWFORD_TOWN_GYM
    for _, mid in ipairs({0x220, 0x228, 0x230, 0x231, 0x238, 0x239, 0x23A, 0x23B, 0x23C, 0x243, 0x244}) do maze[mid] = maze[0x204] end
    maze[0x206] = maze[0x205]
    for _, mid in ipairs({0x23B, 0x23C, 0x243, 0x244}) do maze[0x204].ob.solid[mid] = true end
    -- The halls between the Elite Four's rooms: the picture has the platform 24 pixels above the floor, and one long flight of stairs from
    -- the way in up to it (`flight` draws them)
    local halls = voxel.V.require('Gen3Elevation').DAIS
    for n = 1, 5 do
      local hall = halls['EM_EVER_GRANDE_CITY_HALL' .. n]
      hall.h, hall.steps, hall.anySteps = 24, {}, nil
      hall.fall = function(y, height) return SLOPE(y * 16 + 8, height * 16) end
      Shell.HEIGHT_BY_MAP['EM_EVER_GRANDE_CITY_HALL' .. n] = 72
    end
    -- The rocks, graves and ice beside the Elite Four's arenas lie in pits, whose edges are drawn level with the floor
    for _, mid in ipairs({0x216, 0x21E, 0x226, 0x23A, 0x22E, 0x217, 0x21F, 0x227, 0x22F, 0x23E, 0x21D, 0x225, 0x23F, 0x22D, 0x215, 0x245, 0x246, 0x247, 0x241,
      0x24D, 0x24E, 0x24F, 0x340, 0x255, 0x256, 0x257, 0x341, 0x25D, 0x25E, 0x342, 0x265, 0x266, 0x267, 0x343, 0x29E, 0x276, 0x277, 0x275, 0x27D, 0x27E,
      0x27F, 0x285, 0x286, 0x287, 0x28D, 0x271, 0x28E, 0x28F, 0x2CE, 0x2A6, 0x2A7, 0x2A5, 0x2AD, 0x2AE, 0x2AF, 0x2B5, 0x2B6, 0x2B7, 0x2BD, 0x2A1, 0x2BE,
      0x2BF}) do rooms.elite_four.walls[mid] = nil end
    -- The floor round the Hall of Fame's screen is only drawn with an edge
    for _, mid in ipairs({0x2E8, 0x2E9, 0x2EA, 0x2EB, 0x2F0}) do rooms.cable_club.walls[mid] = nil end
    -- The Battle Pike's doorways are part of its curtain, not tables
    for n = #rooms.battle_pike.props, 1, -1 do
      local mid = rooms.battle_pike.props[n][1]
      if mid >= 0x2B2 and mid <= 0x2B4 or mid >= 0x2BA and mid <= 0x2BC then table.remove(rooms.battle_pike.props, n) end
    end
    for _, mid in ipairs({0x2B2, 0x2B3, 0x2B4, 0x2BA, 0x2BB, 0x2BC}) do rooms.battle_pike.walls[mid] = true end
    -- The Trick House's scroll lies open on the floor
    for n = #rooms.trick_house_puzzle.props, 1, -1 do
      if rooms.trick_house_puzzle.props[n][1] == 0x213 then table.remove(rooms.trick_house_puzzle.props, n) end
    end
    rooms.trick_house_puzzle.walls[0x213] = nil
    -- The harbors' fences turn the corner with one rail, from the back fence to the front one
    local deep = voxel.V.require('Gen3Fence').SPECS.general__island_harbor.deep
    deep[0x3C1], deep[0x3C5] = nil, nil
    -- The life rings hang on the cabins' walls
    rooms.inside_ship.walls[0x27E] = true
  end
  local maps, def = H.maps(), H.maps()[id]
  H.Map.enter(id)
  local Grid, Mesh, Water, I, Art = module('grid'), module('mesh'), module('water'), module('instances'), module('art')
  local l = def.midLayout
  local outdoor = def.mapType <= 3 or def.mapType == 5 or def.mapType == 6 or ISLANDS[id]
  if not outdoor then padX, padZ = 1, 1 end
  local x0, z0, x1, z1 = -padX, -padZ, l.width - 1 + padX, l.height - 1 + padZ

  -- The map and what's joined to it, for the voxel mod: names without the region, places in cells
  local placed = {['MAP_' .. id:sub(4)] = {x = 0, y = 0}}
  local world = outdoor and H.Map.computeWorld(maps, id, 2, padX, padZ) or EMPTY
  for _, e in ipairs(world) do placed['MAP_' .. e.id:sub(4)] = {x = e.ox, y = e.oy} end
  voxel.Map.place('MAP_' .. id:sub(4), placed)
  local vdef = voxel.Map.currentDef()
  local regions = voxel.V.require('Gen3Boundary').regions(vdef, voxel.Map.world)
  for k = #voxel.meshes, 1, -1 do voxel.meshes[k] = nil end
  local cache = voxel.V.require('Gen3Scene')._build({cam = {level = 3}, def = vdef, regions = regions, x0 = x0, z0 = z0, x1 = x1, z1 = z1,
    px = l.width * 8, pz = l.height * 8, radius = max(l.width, l.height) + padX}, {}, nil)

  -- Papermon's grid: the bookkeeping its shadows, water and characters use
  local g = setmetatable({x0 = x0, x1 = x1, z0 = z0, z1 = z1, cx = 0, cz = 0, mapId = id, cells = {}, def = def, layout = l,
    batches = {}, primary = l.pair, outdoor = outdoor, cave = def.mapType == 4 and not ISLANDS[id] and id ~= 'EM_ABANDONED_SHIP_DECK', building = {}, contacts = {}, sources = {},
    samples = {}, sampleCount = 0, originX = 0, originZ = 0, whole = not outdoor}, Grid)
  local o = B.origin(id)
  g.originX, g.originZ = o[1], o[2]
  local W, D = x1 - x0 + 1, z1 - z0 + 1

  -- The sheet: a row of blocks for each picture asked for, then the voxel mod's own pictures
  local WIDE = 64
  local blocks, count, order = {}, 0, {}
  local function slot(pair, mid, mode)
    mid = lit and pair == l.pair and lit[mid] or mid
    local key = pair .. '/' .. mid .. '/' .. mode
    local s = blocks[key]
    if not s then
      s = {pair = pair, mid = mid, mode = mode, u = count % WIDE, v = floor(count / WIDE)}
      count = count + 1
      blocks[key], order[#order + 1] = s, s
    end
    return s
  end
  local pictures, list = {}, {}
  local faces = {}
  -- Where a rock made here stands
  local domes = {}

  local function key(x, z) return x .. ':' .. z end
  local function cellAt(x, z) return cache.cells[key(x, z)] end
  local heights = {}
  -- On a ship's decks, a roof and the Battle Pyramid the voxel mod builds what the picture shows: a floor stands as much further south as it
  -- is high, and so does everyone on it
  g.setBack = voxel.V.require('Gen3Decks').MAPS[id] and true
  local function ground(px, pz)
    for _, r in ipairs(cache.floorRegions or EMPTY) do
      local u, v = px - r.x * 16, pz - r.y * 16
      if u >= 0 and v >= 0 and u < r.w * 16 and v < r.h * 16 then
        return (voxel.V.require('TerrainLevels').at(r.floorField, u, v) + (r.floorOffset or 0)) / 16
      end
    end
    return 0
  end

  local sunken = id:find('UNDERWATER', 1, true)
  for z = z0, z1 do for x = x0, x1 do
    local c = cellAt(x, z)
    if c then
      local inside = x >= 0 and z >= 0 and x < l.width and z < l.height
      local coll = c.collision
      if coll == nil then coll = 1 end
      local kind = c.shape and c.shape.kind
      -- A puddle ripples and reflects like any water, though one walks through it
      local wet = (kind == 'water' or outdoor and shallow(c) or l.pair == 'general__cave' and shoal(c)) and not sunken
      local solid = not OPEN[coll]
      g.sources[c.pair] = H.Tiles.get(c.pair)
      g.cells[g.key(x, z)] = {mid = c.mid, pair = c.pair, void = not inside and not outdoor, coll = solid and 7 or 0, beh = c.behavior or 0, elev = 0,
        kind = kind, base = (c.base or 0) / 16, water = wet, plate = 0}
      if wet then
        local w = g.water
        if not w then w = {x = x, z = z, X = x, Z = z} g.water = w end
        w.x, w.z, w.X, w.Z = min(w.x, x), min(w.z, z), max(w.X, x), max(w.Z, z)
      end
    end
    if not c then
      g.cells[g.key(x, z)] = {mid = 0, pair = l.pair, void = true, coll = 255, beh = 0, elev = 0, base = 0, plate = 0}
    end
  end end
  local ledges = outdoor and Made.planLedges(g, Art, function(px, pz) return ground(px, pz) end, slot)
  local boxes, coils
  if id:find('TRAINER_HILL_%dF$') or l.pair == 'building__mauville_gym' then
    local cells = {}
    for z = 0, l.height - 1 do for x = 0, l.width - 1 do
      local mid = l:midAt(x, z)
      if l.pair == 'building__mauville_gym' then if Made.COIL_FEET[mid] then cells[#cells + 1] = {x = x, z = z, mid = mid} end
      elseif BOXES[mid] then cells[#cells + 1] = {x, z} end
    end end
    if l.pair == 'building__mauville_gym' then coils = Made.planCoils(cells, l.pair, slot, H.Tiles.get(l.pair), Art, list) else boxes = Made.planBoxes(cells, l.pair, slot) end
  end
  local stones, loose, stood, mounds, signs, secrets, vines, subs, flags = {}, {}, {}, {}, {}, {}, {}, {}, {}
  for name, at in pairs(outdoor and placed or EMPTY) do
    for _, s in ipairs(voxel.mapOf(name).stones) do
      local x, z = s.x + at.x, s.z + at.y
      if x >= x0 and x <= x1 and z >= z0 and z < z1 then stones[#stones + 1], stood[key(x, z)] = {x = x, z = z, pair = s.pair, mid = s.mid}, true end
    end
    for _, s in ipairs(voxel.mapOf(name).secrets) do secrets[key(s[1] + at.x, s[2] + at.y)] = true end
    for _, s in ipairs(voxel.mapOf(name).subs) do
      local x, z = s.x + at.x, s.z + at.y
      if x >= x0 and x <= x1 and z >= z0 and z < z1 then subs[#subs + 1] = {x = x, z = z} end
    end
    for _, s in ipairs(voxel.mapOf(name).flags) do
      local x, z = s.x + at.x, s.z + at.y
      if x >= x0 and x <= x1 and z >= z0 and z < z1 then flags[#flags + 1] = {x = x, z = z, pair = s.pair} end
    end
    for _, s in ipairs(voxel.mapOf(name).vines) do
      local x, z = s.x + at.x, s.z + at.y
      if x >= x0 and x <= x1 and z >= z0 and z < z1 then vines[#vines + 1] = {x = x, z = z, pair = s.pair, mid = s.mid} end
    end
    for _, s in ipairs(voxel.mapOf(name).signs) do
      local x, z = s.x + at.x, s.z + at.y
      if x >= x0 and x <= x1 and z >= z0 and z < z1 then signs[#signs + 1] = {x = x, z = z, pair = s.pair, mid = s.mid, below = s.below} end
    end
    for _, s in ipairs(voxel.mapOf(name).mounds) do
      local x, z = s.x + at.x, s.z + at.y
      if x >= x0 and x <= x1 and z >= z0 and z < z1 then mounds[#mounds + 1] = {x = x, z = z, pair = s.pair, middle = s.middle} end
    end
    for _, s in ipairs(LOOSE[name] or EMPTY) do loose[#loose + 1] = {mid = s[1], x = s[2] + at.x, z = s[3] + at.y} end
  end
  for _, things in ipairs({stones, mounds, signs, vines, flags}) do table.sort(things, function(a, b) if a.z ~= b.z then return a.z < b.z end return a.x < b.x end) end
  stones = Made.planStones(g, Art, ground, stones, H.Tiles.get, list)
  mounds = Made.planMounds(Art, ground, mounds, H.Tiles.get, list)
  signs = Made.planSigns(Art, ground, signs, H.Tiles.get, list)
  vines = Made.planVines(Art, ground, vines, H.Tiles.get, list)
  flags = Made.planFlags(Art, ground, flags, H.Tiles.get, list)
  subs = Made.planSub(Art, ground, subs, H.Tiles.get, list)
  -- The stairs down from the Cycling Road, which the voxel mod makes of one slab a block
  local flights, flown = Made.planFlights(cellAt, ground, slot, x0, x1, z0, z1)
  local banked = {}
  for _, ledge in ipairs(ledges and ledges.list or EMPTY) do banked[key(ledge.x, ledge.z)] = ledge end
  local entered = {}
  function g:surface(x, z)
    -- Whoever is in a hot spring stands on its floor, 8 pixels of them under the water, as the game draws them
    local c, bank = g.cells[g.key(floor(x + .5), floor(z + .5))], banked[key(floor(x + .5), floor(z + .5))]
    -- On a stone, whoever is there stands on its top
    if stood[key(floor(x + .5), floor(z + .5))] then return (bank and bank.y or ground(x * 16 + 8, z * 16 + 12)) + Made.STONE_HIGH end
    if bank then return bank.y end
    -- The way into a cave is level, though the wall over it isn't
    local mouth = entered[key(floor(x + .5), floor(z + .5))]
    if mouth then return mouth end
    local at, here = ground(x * 16 + 8, z * 16 + 12), cellAt(floor(x + .5), floor(z + .5))
    if here and here.pair == 'general__mauville' and ROADSIDE[here.mid] and at > ROAD_HIGH - .1 then return at - ROAD_HIGH end
    return at - (c and c.beh == 0x28 and .665 or 0)
  end
  -- Under a bridge is the ground beside it along the way below, as far as it's found within eight cells and
  -- before rock that's higher than the bridge
  local spans = {}
  for name, at in pairs(placed) do
    for _, b in ipairs(voxel.mapOf(name).bridges) do
      local x, z = b[1] + at.x, b[2] + at.y
      if x >= x0 and x <= x1 and z >= z0 and z <= z1 then spans[#spans + 1] = {x, z} end
    end
  end
  table.sort(spans, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[1] < b[1] end)
  g.unders = {}
  for _, s in ipairs(spans) do
    local deck, low, level = g:surface(s[1], s[2]), nil, nil
    for _, way in ipairs({{0, 1}, {1, 0}}) do
      local ends = {}
      for side = -1, 1, 2 do
        for n = 1, 8 do
          local y = g:surface(s[1] + way[1] * n * side, s[2] + way[2] * n * side)
          if y < deck - .5 then
            ends[#ends + 1], low = y, min(low or y, y)
            break
          elseif y > deck + .4 then break end
        end
      end
      if not level and ends[2] and abs(ends[1] - ends[2]) < .1 then level = ends[1] end
    end
    low = level or low
    if low then for _, v in ipairs({s[1], s[2], low}) do g.unders[#g.unders + 1] = v end end
  end
  -- On raised ground the camera rises with the player, as on Papermon's own climbs
  for z = 0, l.height - 1 do for x = 0, l.width - 1 do
    if not g.climb and g:surface(x, z) > .05 then g.climb = true end
  end end

  -- Which block of a tileset picture a corner's place is in, and where in it
  local function blockOf(ts, a, b, c)
    local u, v = (a[4] + b[4] + c[4]) / 3 * ts.cols, (a[5] + b[5] + c[5]) / 3 * ts.rows
    return floor(v) * ts.cols + floor(u), floor(u), floor(v)
  end

  local function face(kind, a, b, c, d, where)
    if flown[key(floor((a[1] + c[1]) / 32), floor((a[3] + c[3]) / 32))] then return end
    faces[#faces + 1] = {kind, a, b, c, d, where}
  end
  local liquids = {}
  local function liquid(pair, mid)
    if pair == 'general__lavaridge' and LAVA[mid] then return true end
    local at = pair .. mid
    if liquids[at] == nil then
      -- Water is blue all over
      local ts = H.Tiles.get(pair)
      local t = Art.tile(ts, mid)
      liquids[at] = t and true or false
      for n = 0, t and 255 or -1 do
        local v = Art.pixel(ts, t, n % 16, floor(n / 16))
        local red, green, blue = floor(v / 65536) % 256, floor(v / 256) % 256, v % 256
        if blue < red + 40 or blue < green + 20 then liquids[at] = false break end
      end
    end
    return liquids[at]
  end
  -- Whether a block's picture shows the sea, in the open or in a shadow. The game's own mark for it isn't enough: edges of the Cycling Road
  -- have it over a lawn as well.
  local seas = {}
  local function shows(pair, mid, least)
    local at, ts = pair .. mid, H.Tiles.get(pair)
    if seas[at] == nil then
      local colours, count = {}, 0
      for _, sea in ipairs({0x170, 0x171}) do
        local t = Art.tile(ts, sea)
        for n = 0, t and 255 or -1 do colours[Art.pixel(ts, t, n % 16, floor(n / 16))] = true end
      end
      local t = Art.tile(ts, mid)
      for n = 0, t and 255 or -1 do if colours[Art.pixel(ts, t, n % 16, floor(n / 16))] then count = count + 1 end end
      seas[at] = count
    end
    return seas[at] >= (least or 32)
  end
  -- The voxel mod draws a rock in the water, and the water round it, at the sea's height, also where the water beside it is higher up
  local function raised(a, b, c, d)
    local x, z = floor((a[1] + c[1]) / 32), floor((a[3] + c[3]) / 32)
    local on, up = cellAt(x, z), nil
    if on and WET[on.mid] and on.pair:sub(1, 9) == 'general__' then
      for j = -2, 2 do for i = -2, 2 do
        local n = cellAt(x + i, z + j)
        if n and not WET[n.mid] and liquid(n.pair, n.mid) then up = min(up or 1e9, n.base or 0) end
      end end
    end
    up = up or 0
    if up < 4 or max(a[2], b[2], c[2], (d or c)[2]) > up - 1 then return a, b, c, d end
    local function lift(q) return q and {q[1], q[2] + up, q[3], q[4], q[5], q[6]} end
    return lift(a), lift(b), lift(c), lift(d)
  end
  local function each(mesh, call)
    local v, i = mesh.v, mesh.i
    local n = i and #i or #v
    local k = 1
    while k <= n do
      local a, b, c = i and i[k] or k, i and i[k + 1] or k + 1, i and i[k + 2] or k + 2
      -- Two triangles written as one quad stay one, so that a face's picture isn't cut along its diagonal
      if i and k + 5 <= n and i[k + 3] == a and i[k + 4] == c then
        call(v[a], v[b], v[c], v[i[k + 5]])
        k = k + 6
      else
        call(v[a], v[b], v[c])
        k = k + 3
      end
    end
  end

  -- Ground, cliffs and whatever stands from the tiles' own art
  local STAND = {tree = true, grass = true, flowers = true}
  -- A wood of small trees is drawn as one mass of treetops, and the voxel mod leaves it flat on the ground. Its cells get grass, and
  -- Papermon's trees every second cell. Fortree's own are left: its houses and bridges stand among them.
  local TOPS, woods = {[0x0C6] = true, [0x0C7] = true}, {}
  if outdoor then
    for z = z0, z1 do for x = x0, x1 do
      local c = cellAt(x, z)
      if c and TOPS[c.mid] and (c.homeMap or id) ~= 'EM_FORTREE_CITY' and c.pair:sub(1, 9) == 'general__' and c.shape and c.shape.kind == 'flat' then woods[key(x, z)] = c end
    end end
  end
  -- Round bushes and the front edge of long grass, which are Papermon's bush and grass here, on plain ground
  local bare = {}
  if outdoor then
    for z = z0, z1 do for x = x0, x1 do
      local c = cellAt(x, z)
      if c then
        for _, mid in ipairs(ROUND[c.pair] or EMPTY) do if c.mid == mid then bare[key(x, z)] = 'bush' end end
        if c.behavior == 0x09 then
          for up = 1, 3 do
            local n = cellAt(x, z - up)
            if n and n.behavior == 0x03 then bare[key(x, z)] = n break end
          end
        end
      end
    end end
  end
  -- The voxel mod covers the top of a rock that has water or lava in its picture with that. The block that belongs there instead, or nothing
  -- where the water or lava itself is as high.
  local function dry(pair, mid, a, b, c, d, wet)
    d = d or c
    if pair:sub(1, 9) ~= 'general__' or not outdoor and pair ~= 'general__lavaridge' or not wet and not liquid(pair, mid) then return end
    local low, high = min(a[2], b[2], c[2], d[2]), max(a[2], b[2], c[2], d[2])
    if low < 3 or high - low > 2 then return end
    -- The rocket in Mossdeep and its towers stand on the grass at the cliff's edge. The voxel mod puts a piece of the sea there.
    local x, z = floor((a[1] + c[1]) / 32), floor((a[3] + c[3]) / 32)
    if pair == 'general__mossdeep' and mid == 0x170 and low > 100 then return ((cellAt(x, z - 1) or EMPTY).base or 0) < low - 16 and 0x002 or 0x001 end
    local on = cellAt(x, z)
    if not on or on.bldModel or on.civic or WET[on.mid] or liquid(on.pair, on.mid) or not (COAST[on.mid] or on.shape and ROCKY[on.shape.kind])
      -- What one can walk or surf on is no rock
      or on.collision ~= 7 then return end
    local near
    for j = -1, 1 do for i = -1, 1 do
      local n = cellAt(x + i, z + j)
      if n and n.shape then
        if liquid(n.pair, n.mid) and abs((n.base or 0) - low) < 3 then return end
        if n.shape.kind == 'flat' and n.collision == 0 and n.pair == pair and abs((n.base or 0) - low) < 3 and not near then near = n.mid end
      end
    end end
    return near or pair == 'general__lavaridge' and not outdoor and 0x274 or 0x071
  end
  -- The blocks at a rock's edge have a strip or a corner of what's round the rock in their picture: grass, sand, sea or a grey shadow. That belongs on
  -- the ground, not on the rock's top or down its walls, so those get the block with rock all over.
  local RIM_TOP = {[0x068] = true, [0x069] = true, [0x06A] = true, [0x080] = true, [0x081] = true, [0x082] = true}
  local RIM_WALL = {[0x070] = 0x073, [0x088] = 0x073, [0x0A0] = 0x073, [0x072] = 0x075, [0x08A] = 0x075, [0x0A2] = 0x075, [0x078] = 0x07B, [0x090] = 0x07B,
    [0x0A8] = 0x07B, [0x079] = 0x07C, [0x091] = 0x07C, [0x0A9] = 0x07C, [0x07A] = 0x07D, [0x092] = 0x07D, [0x0AA] = 0x07D,
    [0x17A] = 0x073, [0x17C] = 0x075, [0x182] = 0x07B, [0x184] = 0x07D, [0x166] = 0x073, [0x167] = 0x075, [0x16E] = 0x07B, [0x16F] = 0x07D}
  -- The far corners of Mirage Island. From 0x200 on they're other blocks in other tilesets.
  local MIRAGE_WALL = {[0x172] = 0x073, [0x174] = 0x075, [0x285] = 0x073, [0x27D] = 0x073, [0x286] = 0x075, [0x27E] = 0x075}
  -- The same on Routes 113 and 114: the green rock, and red rock on ash
  local GREEN_TOP = {[0x201] = 0x071, [0x202] = 0x071, [0x203] = 0x071, [0x220] = 0x241, [0x221] = 0x241, [0x222] = 0x241, [0x238] = 0x241, [0x239] = 0x241, [0x23A] = 0x241}
  local GREEN_WALL = {[0x209] = 0x073, [0x20B] = 0x075, [0x211] = 0x07B, [0x213] = 0x07D, [0x228] = 0x243, [0x240] = 0x243, [0x258] = 0x243, [0x22A] = 0x245,
    [0x242] = 0x245, [0x25A] = 0x245, [0x230] = 0x24B, [0x248] = 0x24B, [0x260] = 0x24B, [0x232] = 0x24D, [0x24A] = 0x24D, [0x262] = 0x24D}
  local function rim(pair, mid, a, b, c, d)
    local green = pair == 'general__fallarbor' and mid >= 0x200
    local top, wall = RIM_TOP[mid] and 0x071, RIM_WALL[mid]
    if green then top, wall = GREEN_TOP[mid], GREEN_WALL[mid] elseif id == 'EM_ROUTE130' and pair == 'general__cave' then wall = wall or MIRAGE_WALL[mid] end
    if not outdoor or pair:sub(1, 9) ~= 'general__' or not (top or wall) then return end
    d = d or c
    local low, high = min(a[2], b[2], c[2], d[2]), max(a[2], b[2], c[2], d[2])
    -- The walls at the sea and on a shoal, and the banks of a river, have water in their picture, and a ridge above one can borrow it. Above the water they
    -- all get the block with rock all over
    if not green and mid >= 0x166 and low > 1 then return wall end
    -- Beside lower ground, a patch of a top that isn't quite level is still the top
    if high - low > 2 and (wall or high - low > 10) then return wall end
    local x, z = floor((a[1] + c[1]) / 32), floor((a[3] + c[3]) / 32)
    for _, at in ipairs({{0, -1}, {-1, 0}, {1, 0}, {0, 1}}) do
      local n = cellAt(x + at[1], z + at[2])
      if n and n.shape and n.shape.kind ~= 'cliff' and n.shape.kind ~= 'rock' and (n.base or 0) < low - 6 then return wall or top end
    end
  end
  -- Which of a cell's places are in Fortree, also when it's seen from the routes beside it
  local town = outdoor and placed.MAP_FORTREE_CITY
  local function inTown(a, c)
    local x, z = floor((a[1] + c[1]) / 32) - (town and town.x or 0), floor((a[3] + c[3]) / 32) - (town and town.y or 0)
    return town and x >= 0 and z >= 0 and x < 40 and z < 20
  end
  -- How high the town's ground is here. The routes beside it have it at heights of their own.
  local street = math.huge
  if town then
    for z = 0, 19 do for x = 0, 39 do
      local c = cellAt(x + town.x, z + town.y)
      if c and TOPS[c.mid] then street = min(street, c.base or 0) end
    end end
  end
  -- The blocks of Fortree's houses that the voxel mod gives to the ground beside them, and the cells a house stands on
  local PLANKS = {[0x233] = true, [0x23C] = true, [0x23E] = true, [0x256] = true}
  local DECK = {}
  for _, row in ipairs({0x22C, 0x234}) do for i = 0, 3 do DECK[row + i] = true end end
  local function tiles(part, mesh, mode)
    -- Under water there's no surface to see: the dark sea floor, the seaweed and a sunken ship's floors are ground
    if mode == 'water' and sunken then mode = 0 end
    local ts = H.Tiles.get(part.pair)
    each(mesh, function(a, b, c, d)
      local mid, cu, cv = blockOf(ts, a, b, c)
      local layer, wet = mode, false
      a, b, c, d = raised(a, b, c, d)
      local ground = dry(part.pair, mid, a, b, c, d, mode == 'water')
      if not ground then
        ground = rim(part.pair, mid, a, b, c, d)
        if ground and mode == 2 then return end
      end
      if ground then
        local gu, gv = ground % ts.cols, floor(ground / ts.cols)
        local function on(q) return q and {q[1], q[2], q[3], q[4] + (gu - cu) / ts.cols, q[5] + (gv - cv) / ts.rows, q[6]} end
        a, b, c, d = on(a), on(b), on(c), on(d)
        face(nil, a, b, c, d, {tile = {part.pair, ground, 0}, cu = gu, cv = gv, cols = ts.cols, rows = ts.rows})
        return
      end
      -- The woods round Fortree are level, not as high as the town's edge beside them
      if id == 'EM_FORTREE_CITY' and max(a[2], b[2], c[2], (d or c)[2]) < 32.1 and max(a[2], b[2], c[2], (d or c)[2]) - min(a[2], b[2], c[2], (d or c)[2]) < .1 then
        local x, z = floor((a[1] + c[1]) / 32), floor((a[3] + c[3]) / 32)
        if (x < 0 or z < 0 or x >= 40 or z >= 20) and TOPS[(cellAt(x, z) or EMPTY).mid] then
          for _, q in ipairs({a, b, c, d}) do q[2] = 0 end
        end
      end
      if (outdoor or l.pair == 'general__cave') and max(a[2], b[2], c[2], (d or c)[2]) - min(a[2], b[2], c[2], (d or c)[2]) < .1 then
        local on = cellAt(floor((a[1] + c[1]) / 32), floor((a[3] + c[3]) / 32))
        if on and on.mid == mid and shoal(on) then
          -- Both layers of a shoal's edge are drawn as one, as the voxel mod does with water
          if mode == 2 then return end
          wet, layer = true, 'water'
        else
          wet = outdoor and mode ~= 2 and on and on.mid == mid and shallow(on)
        end
      end
      -- The sea floor's level blocks look as in the game. The voxel mod gives a ledge's thin lip a ridge's dark picture
      if sunken and mode == 0 and max(a[2], b[2], c[2], (d or c)[2]) - min(a[2], b[2], c[2], (d or c)[2]) < .1 then
        local on = cellAt(floor((a[1] + c[1]) / 32), floor((a[3] + c[3]) / 32))
        if on and on.pair == part.pair and on.shape and on.shape.kind == 'caveWall' and not (on.prop or on.object or on.objectTop) then mid = on.mid end
      end
      -- Ground that a building by the sea brings along, behind it or beside it, is the sea
      if outdoor and (mid == 0x001 or mid == 0x05E) and max(abs(a[2]), abs(b[2]), abs(c[2]), abs((d or c)[2])) < 1 then
        local x, z = floor((a[1] + b[1] + c[1]) / 48), floor((a[3] + b[3] + c[3]) / 48)
        local on, south, north = cellAt(x, z), cellAt(x, z + 1), cellAt(x, z - 1)
        -- A block with nothing but the road's side on it goes by the one south of it, and one with a strip of sea over a roof by the one north
        if on and SEA[on.behavior or 0] and (shows(on.pair, on.mid) or south and SEA[south.behavior or 0] and shows(south.pair, south.mid)
          or north and SEA[north.behavior or 0] and shows(on.pair, on.mid, 8) and shows(north.pair, north.mid, 8)) then
          if mode == 2 then return end
          for _, q in ipairs({a, b, c, d}) do q[2] = .05 end
          mid, wet = 0x170, true
        end
      end
      -- The wall between the terraces of Sky Pillar's top shows each of its blocks once
      if id == 'EM_SKY_PILLAR_TOP' then
        local x, z = floor((a[1] + b[1] + c[1]) / 48), floor(((a[3] + b[3] + c[3]) / 3 - .5) / 16)
        if z == 13 or z == 14 or z > 17 then
          local on = cellAt(x, z)
          if on and on.mid ~= mid and not TOPS[mid] and mid ~= 0x234 then mid = on.mid end
        end
      end
      -- Under the rock in the Fossil Maniac's tunnel there's the tunnel's floor, not grass
      if mid == 0x001 and id == 'EM_ROUTE114_FOSSIL_MANIACS_TUNNEL' then
        if mode == 2 then return end
        mid, layer = 0x2FD, 0
      end
      -- The voxel mod gives the ledge between two walls one column of the wall's picture. In Team Magma's hideout that's plain dark red and
      -- looks like lava, so the ledge gets the whole picture.
      if mid == 0x274 and part.pair == 'general__lavaridge' and not outdoor and max(a[2], b[2], c[2], (d or c)[2]) - min(a[2], b[2], c[2], (d or c)[2]) < .1
        and (max(a[4], b[4], c[4]) - min(a[4], b[4], c[4])) * ts.cols < .3 then
        local x, z = floor((a[1] + b[1] + c[1]) / 48), floor((a[3] + b[3] + c[3]) / 48)
        local function whole(q)
          return q and {q[1], q[2], q[3], (cu + max(.02, min(.98, q[1] / 16 - x))) / ts.cols, (cv + max(.02, min(.98, q[3] / 16 - z))) / ts.rows, q[6]}
        end
        a, b, c, d = whole(a), whole(b), whole(c), whole(d)
      end
      -- Among the Battle Frontier's trees the ground is grass, not the paving of its squares
      if mid == 0x05E and part.pair:find('battle_frontier', 1, true) then
        local on = cellAt(floor((a[1] + b[1] + c[1]) / 48), floor((a[3] + b[3] + c[3]) / 48))
        if on and (TOPS[on.mid] or on.shape and on.shape.kind == 'tree') then
          if mode == 2 then return end
          mid, layer = 1, 0
        end
      end
      if TOPS[mid] and woods[key(floor((a[1] + b[1] + c[1]) / 48), floor((a[3] + b[3] + c[3]) / 48))] then
        if mode == 2 then return end
        mid, layer = 1, 0
      elseif PLANKS[mid] and part.pair == 'general__fortree' and inTown(a, c) and max(a[2], b[2], c[2], (d or c)[2]) - street < .5 then
        -- The ground beside a tree house is grass, not the planks of its deck or bridge
        if mode == 2 then return end
        mid, layer = 1, 0
      elseif mid ~= 0x23C and part.pair == 'general__fortree' and inTown(a, c) and max(a[2], b[2], c[2], (d or c)[2]) - min(a[2], b[2], c[2], (d or c)[2]) < .1 and a[2] - street > 30 and DECK[(cellAt(floor((a[1] + c[1]) / 32), floor((a[3] + c[3]) / 32)) or EMPTY).mid] then
        -- And the deck goes on beside the house
        mid = 0x23C
      elseif l.pair == 'building__generic_building' and a[2] < .5 and b[2] < .5 and c[2] < .5 and (d or c)[2] < .5 then
        local on = cellAt(floor((a[1] + c[1]) / 32), floor((a[3] + c[3]) / 32))
        mid = on and RUG[on.mid] or mid
      elseif l.pair == 'building__brendans_mays_house' and a[2] < .5 and b[2] < .5 and c[2] < .5 and (d or c)[2] < .5 then
        local on = cellAt(floor((a[1] + c[1]) / 32), floor((a[3] + c[3]) / 32))
        if on and INK[on.mid] then
          if mode == 2 then return end
          mid, layer = INK[on.mid], 0
          cu, cv = mid % ts.cols, floor(mid / ts.cols)
          local function dyed(q) return q and {q[1], q[2], q[3], (cu + .78) / ts.cols, (cv + .53) / ts.rows, q[6]} end
          a, b, c, d = dyed(a), dyed(b), dyed(c), dyed(d)
        end
      elseif mid == 0x28D and id == 'EM_BATTLE_FRONTIER_BATTLE_PYRAMID_LOBBY' and (floor((a[1] + c[1]) / 32) == 5 or floor((a[1] + c[1]) / 32) == 11) then
        -- The foot of a statue, as beside the other two
        mid = 0x21F
      elseif mid == 0x202 and id == 'EM_ABANDONED_SHIP_DECK' then
        -- The deck goes on under its rails and crates
        mid = 0x228
      elseif mid == 0x231 and l.pair == 'building__pokemon_fan_club' then
        -- But the rug's edge does run behind the big sofa
        local behind = cellAt(floor((a[1] + b[1] + c[1]) / 48), floor((a[3] + b[3] + c[3]) / 48))
        if behind and behind.mid >= 0x250 and behind.mid <= 0x253 then mid = 0x229 end
      elseif mid == 0x201 and part.pair == 'general__rusturf_tunnel' then
        -- The tops of the rocks are green like the rock round them, not brown like the tunnel's floor
        local under = cellAt(floor((a[1] + b[1] + c[1]) / 48), floor((a[3] + b[3] + c[3]) / 48))
        if under and (under.mid == 0x23C or under.mid == 0x240 or under.mid == 0x241) then mid = 0x211 end
      elseif (mid == 0x383 or mid == 0x364) and part.pair == 'general__navel_rock' then
        -- The top of a ladder and the ground beside it had each other's picture
        local under = cellAt(floor((a[1] + b[1] + c[1]) / 48), floor((a[3] + b[3] + c[3]) / 48))
        if under and (under.mid == 0x383 or under.mid == 0x364) then mid = under.mid end
      elseif bare[key(floor((a[1] + b[1] + c[1]) / 48), floor((a[3] + b[3] + c[3]) / 48))] then
        if mode == 2 then return end
        mid, layer = 1, 0
      end
      face((mode == 'water' or wet) and 2 or nil, a, b, c, d, {tile = {part.pair, mid, layer}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows})
    end)
  end
  local function image(mesh, data, front)
    local at = pictures[data]
    if not at then
      at = {data = data, w = data:getWidth(), h = data:getHeight()}
      pictures[data], list[#list + 1] = at, at
    end
    -- Which of the shades of its side walls is the east one: the one whose walls stand further east
    local where = {picture = at}
    local sum, count = {}, {}
    each(mesh, function(a, b, c, d)
      if a[1] == b[1] and b[1] == c[1] then
        local k = a[6] or 1
        sum[k], count[k] = (sum[k] or 0) + a[1], (count[k] or 0) + 1
      end
      face(front and 10 or 0, a, b, c, d, where)
    end)
    local far = -math.huge
    for k, total in pairs(sum) do
      if total / count[k] > far then far, where.east = total / count[k], k end
    end
  end
  local function data(img) return type(img) == 'table' and img.data or img end
  for _, p in ipairs(cache.parts) do
    local ts = voxel.Tiles._pairs[p.pair]
    if ts then
      if p.under then tiles(p, p.under, p.over and p.over ~= p.under and 1 or 0) end
      if p.over and p.over ~= p.under then tiles(p, p.over, 2) end
      -- Hedges
      if p.canopy then tiles(p, p.canopy, 0) end
      if p.roof then
        local material = voxel.V.require('Gen3RoofDetails').image(ts, p.secondary, voxel.V.require('Gen3TileShape').of, p.roofMids)
        if material and data(material) ~= ts.imageData then image(p.roof, data(material)) else tiles(p, p.roof, 0) end
      end
      for _, w in ipairs(p.waters or EMPTY) do tiles(p, w.mesh, 'water') end
    end
  end
  -- The voxel mod has no ground under the first three rows of trees north of Fortree
  if id == 'EM_FORTREE_CITY' then
    local ts = H.Tiles.get(l.pair)
    for z = -3, -1 do for x = 0, 36 do
      local function at(i, j) return {(x + i) * 16, 0, (z + j) * 16, (1 + i) / ts.cols, j / ts.rows, 1} end
      face(nil, at(0, 0), at(1, 0), at(1, 1), at(0, 1), {tile = {l.pair, 1, 0}, cu = 1, cv = 0, cols = ts.cols, rows = ts.rows})
    end end
  end
  -- Papermon lights the glass in a building's front in the evening
  for _, b in ipairs(cache.buildingModels or EMPTY) do image(b.mesh, data(b.image), true) end
  -- Which of the room's corners are cut: back left, back right, front left, front right
  local corners
  if not outdoor then
    local raw = H.raw()[id]
    local function block(x, z) return bit.band(raw.blocks[z * raw.width + x + 1], 0x3FF) end
    local kinds = l.pair == 'building__generic_building' and HOUSE_CORNERS or {CORNERS[l.pair]}
    for _, k in ipairs(kinds) do
      local cut = {block(0, 0) == k[1], block(raw.width - 1, 0) == k[2], block(0, raw.height - 1) == k[3], block(raw.width - 1, raw.height - 1) == k[4]}
      if cut[1] or cut[2] or cut[3] or cut[4] then corners = cut end
    end
  end
  -- A wall round a cut corner is the back wall's own strips, laid across it
  local function bend(v, side, bounds, along)
    local bx, bz, ex, ez = bounds[1], bounds[2], bounds[3], bounds[4]
    local out = {}
    for n, q in ipairs(v) do
      local p = {unpack(q)}
      out[n] = p
      if along then
        local t, d = q[1] < (bx + ex) / 2 and 0 or 1, (q[3] - bz) * .7071
        if along == 1 then p[1], p[3] = bx + 16 * t + d, bz + 16 * (1 - t) + d
        else p[1], p[3] = ex - 16 + 16 * t - d, bz + 16 * t + d end
      elseif side == 1 then
        if corners[1] and q[1] < bx + 5 then p[1] = q[1] + 16 elseif corners[2] and q[1] > ex - 5 then p[1] = q[1] - 16 end
      else
        if corners[side == 4 and 1 or 2] and q[3] < bz + 5 then p[3] = q[3] + 16
        elseif corners[side == 4 and 3 or 4] and q[3] > ez - 5 then p[3] = q[3] - 16 end
      end
    end
    return out
  end
  -- A room's walls, without the one the camera looks over
  if not outdoor then
    local Room = voxel.V.require('InteriorDiorama')
    -- The game puts a floor of the Battle Pyramid together from sixteen of these squares, so they have no walls of their own. The Ranking
    -- Hall's walls are all in its picture, and stand in and out so much that the voxel mod's would hang in the dark between them.
    local room = not id:find('^EM_BATTLE_PYRAMID_SQUARE') and id ~= 'EM_BATTLE_FRONTIER_RANKING_HALL' and Room.forMap(vdef)
    if room then
      Room.setOpenings(room, cache.openings)
      room.openedSides = {false, false, true, false}
      -- The outer halves of these rooms' first and last blocks are empty
      local side = SLANTED[id] and SLANTED[id][1] or 0
      if side > 0 then
        local b = room.bounds
        room.bounds = {b[1] + side, b[2], b[3] - side, b[4]}
        -- The empty blocks beside the room would get a second wall there
        local void = {}
        for at in pairs(room.voidCells or EMPTY) do
          local x = tonumber(at:match('^%-?%d+')) * 16
          if x >= b[1] and x < b[3] then void[at] = true end
        end
        room.voidCells = next(void) and void
      elseif id == 'EM_EVER_GRANDE_CITY_CHAMPIONS_ROOM' then
        -- Its front corners are empty blocks, and each would get a piece of wall that stands alone
        local b = room.bounds
        room.bounds, room.voidCells = {b[1], b[2], b[3], b[4] - 16}, nil
      end
      for _, side in ipairs({1, 2, 4}) do
        local v, i = Room.geometry(room, side, false)
        if v and #v > 0 then
          local paper = data(room.surround or Room.wallpaper(room.theme))
          -- The voxel mod's skirting board and rails stand out from the back wall, in front of the wall's own picture: flush with it here
          if side == 1 and not room.cave then
            -- A wall further in, past an empty corner of the room, goes back to its own picture's foot, or away
            local inner = INNER[id]
            if inner == 0 then
              local kept = {}
              for n = 1, #i, 3 do
                if max(v[i[n]][3], v[i[n + 1]][3], v[i[n + 2]][3]) <= room.bounds[2] + 8 then
                  kept[#kept + 1], kept[#kept + 2], kept[#kept + 3] = i[n], i[n + 1], i[n + 2]
                end
              end
              i = kept
            end
            for _, q in ipairs(v) do
              if inner and inner > 0 and q[3] > room.bounds[2] + 8 then q[3] = min(q[3], floor(q[3] / 16 + .1) * 16) + inner * 16 - .12
              else q[3] = min(q[3], room.bounds[2]) end
            end
          end
          if id == 'EM_TRAINER_HILL_ENTRANCE' then
            for _, q in ipairs(v) do
              if abs(q[1] - 6 * 16) < 8 then q[1] = q[1] + 8 elseif abs(q[1] - 13 * 16) < 8 then q[1] = q[1] - 8 end
            end
          end
          if corners then
            corners.line = floor(room.bounds[2] / 16 + .5) * 16
            if side == 1 then
              for n = 1, 2 do if corners[n] then image({v = bend(v, side, room.bounds, n), i = i}, paper) end end
            end
            v = bend(v, side, room.bounds)
          end
          image({v = v, i = i}, paper)
        end
      end
    end
  end

  -- The voxel mod can leave no wall between two flat blocks of rock at different heights, and the hole shows what's behind the map.
  -- The upper block's own picture goes down to the lower one.
  local walls = {}
  for _, f in ipairs(faces) do
    local a, b, c = f[2], f[3], f[4]
    -- One that faces north is left out below, so it fills nothing
    local nz = (b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1])
    local north = (a[6] or 1) < .7 and (f[6].picture or nz < 0)
    if not north and abs(a[3] - b[3]) < .1 and abs(b[3] - c[3]) < .1 and max(a[2], b[2], c[2]) - min(a[2], b[2], c[2]) > 1 then
      local z = floor(a[3] / 16 + .5)
      if abs(a[3] - z * 16) < 1 then
        for x = floor(min(a[1], b[1], c[1]) / 16 + .1), math.ceil(max(a[1], b[1], c[1]) / 16 - .1) - 1 do walls[key(x, z)] = true end
      end
    end
  end
  for z = z0, z1 - 1 do for x = x0, x1 do
    local c, d = cellAt(x, z), cellAt(x, z + 1)
    if c and d and c.shape and d.shape and c.shape.kind == 'flat' and d.shape.kind == 'flat' and not g.setBack and not walls[key(x, z + 1)] then
      local high, low = c.base or 0, d.base or 0
      -- One can see and walk under the part of Fortree's south rope bridge that crosses the path
      if high - low > 4 and not (c.mid == 0x24E and c.pair == 'general__fortree') then
        local ts = H.Tiles.get(c.pair)
        local cu, cv = c.mid % ts.cols, floor(c.mid / ts.cols)
        local function at(i, y, v) return {(x + i) * 16, y, (z + 1) * 16, (cu + i) / ts.cols, (cv + v) / ts.rows, 1} end
        face(0, at(0, high, 0), at(1, high, 0), at(1, low, 1), at(0, low, 1), {tile = {c.pair, c.mid, 0}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows})
        P.filled = (P.filled or 0) + 1
      end
    end
  end end

  -- Each piece of that furniture stands in front of the wall: its own picture on the front and the top, and its edges down the sides
  if FEET[l.pair] then
    local ts, stands = H.Tiles.get(l.pair), {}
    for _, mid in ipairs(FEET[l.pair]) do stands[mid] = true end
    local function wall(x, z) local c = cellAt(x, z) return c and c.shape and c.shape.kind == 'roomWall' and not c.prop and c end
    -- The block most of the wall in a row is made of
    local function plain(z)
      local seen, best = {}, nil
      for x = 0, l.width - 1 do
        local c = wall(x, z)
        if c then
          seen[c.mid] = (seen[c.mid] or 0) + 1
          if not best or seen[c.mid] > seen[best] or seen[c.mid] == seen[best] and c.mid < best then best = c.mid end
        end
      end
      return best
    end
    for z = 2, l.height - 1 do for x = 0, l.width - 1 do
      local c, b, a = cellAt(x, z), wall(x, z - 1), wall(x, z - 2)
      local shaped = c and SHAPED[l.pair] and SHAPED[l.pair][c.mid]
      -- That bookshelf is made whole in every other house
      if shaped and shaped[4] and id ~= 'EM_ROUTE114_FOSSIL_MANIACS_HOUSE' then shaped = nil end
      if c and (stands[c.mid] or shaped) and not c.prop and (a and b or shaped) then
        local mids, bare = {(a or cellAt(x, z - 2)).mid, (b or cellAt(x, z - 1)).mid, c.mid}, {plain(z - 2), plain(z - 1)}
        if shaped and shaped[4] then mids[1], mids[2] = shaped[4][1], shaped[4][2] end
        local function ink(mid, i, row) return Art.pixel(ts, Art.tile(ts, mid), i, row % 16) end
        local function differs(i, row) return ink(mids[floor(row / 16) + 1], i, row) ~= ink(bare[floor(row / 16) + 1], i, row) end
        -- Up from the floor for as long as it isn't bare wall, and down for as long as the feet's outline goes on. The wall's own dark
        -- lines look like the furniture's, so a few rows alike don't end it.
        local top, left, right, gap = 32, 16, -1, 0
        for row = 31, shaped and 32 or 0, -1 do
          local n = 0
          for i = 0, 15 do if differs(i, row) then n = n + 1 end end
          gap = n < 5 and gap + 1 or 0
          if gap > 4 then break end
          if gap == 0 then
            top = row
            for i = 0, 15 do if differs(i, row) then left, right = min(left, i), max(right, i) end end
          end
        end
        local feet, bare = 0, 0
        for row = 32, 43 do
          local n = 0
          for i = 0, 15 do
            local v = ink(c.mid, i, row)
            if floor(v / 65536) % 256 + floor(v / 256) % 256 + v % 256 < 330 then n = n + 1 end
          end
          bare = n < 4 and bare + 1 or 0
          if bare > 6 then break end
          if bare == 0 then feet = row - 31 end
        end
        local deep = feet
        if shaped then top, feet, deep, left, right = shaped[1], shaped[2], shaped[3], 0, 15 end
        if feet > 0 and (top < 28 or shaped) and right > left then
          local X, Z = x * 16, z * 16
          local Y = (c.base or 0) + 32 + feet - top - deep
          local function put(row, last, corners)
            -- One face for each block its rows are in
            while row <= last do
              local k = floor(row / 16)
              local stop = min(last, k * 16 + 15)
              local mid = mids[k + 1]
              local cu, cv = mid % ts.cols, floor(mid / ts.cols)
              local pts = corners(row, stop + 1)
              for _, q in ipairs(pts) do q[4], q[5], q[6] = (cu + q[4] / 16) / ts.cols, (cv + (q[5] - k * 16) / 16) / ts.rows, P.ROUND end
              face(0, pts[1], pts[2], pts[3], pts[4], {tile = {l.pair, mid, 0}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows})
              row = stop + 1
            end
          end
          local L, R, front = X + left, X + right + 1, Z + feet
          local base = c.base or 0
          -- The front's rows run from under the top's down to the feet
          local first, rear = top + deep, Z + feet - deep
          local function high(row) return base + (32 + feet - row) end
          put(top, first - 1, function(from, to) return {{L, Y, rear + from - top, left, from}, {R, Y, rear + from - top, right + 1, from}, {R, Y, rear + to - top, right + 1, to}, {L, Y, rear + to - top, left, to}} end)
          put(first, 31 + feet, function(from, to) return {{L, high(from), front, left, from}, {R, high(from), front, right + 1, from}, {R, high(to), front, right + 1, to}, {L, high(to), front, left, to}} end)
          put(first, 31 + feet, function(from, to) return {{L, high(from), Z, left, from}, {L, high(from), front, left + 1, from}, {L, high(to), front, left + 1, to}, {L, high(to), Z, left, to}} end)
          put(first, 31 + feet, function(from, to) return {{R, high(from), front, right, from}, {R, high(from), Z, right + 1, from}, {R, high(to), Z, right + 1, to}, {R, high(to), front, right, to}} end)
        end
      end
    end end
  end

  -- The wall behind the Oceanic Museum's tall glass cases, which the voxel mod leaves open
  if l.pair == 'building__oceanic_museum' then
    local ts = H.Tiles.get(l.pair)
    for x = 0, l.width - 1 do
      local c = cellAt(x, 0)
      if c and c.prop and c.shape and c.shape.kind == 'roomWall' then
        local L, R = x * 16, x * 16 + 16
        local function put(mid, q, v0, v1)
          local cu, cv = mid % ts.cols, floor(mid / ts.cols)
          for n, uv in ipairs({{0, v0}, {1, v0}, {1, v1}, {0, v1}}) do q[n][4], q[n][5], q[n][6] = (cu + uv[1]) / ts.cols, (cv + uv[2]) / ts.rows, 1 end
          face(0, q[1], q[2], q[3], q[4], {tile = {l.pair, mid, 0}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows})
        end
        put(0x204, {{L, 32, 32}, {R, 32, 32}, {R, 16, 32}, {L, 16, 32}}, 0, 1)
        put(0x20C, {{L, 16, 32}, {R, 16, 32}, {R, 0, 32}, {L, 0, 32}}, 0, 1)
        put(0x204, {{L, 32, 28}, {R, 32, 28}, {R, 32, 32}, {L, 32, 32}}, .1, .2)
      end
    end
  end

  -- The museum's partitions: as high as their front's two blocks, so their tops, two rows up in the picture, go over the floor
  for _, wall in ipairs(not outdoor and voxel.mapOf(id:gsub('^EM_', 'MAP_')).partitions or EMPTY) do
    local ts = H.Tiles.get(l.pair)
    local raw = H.raw()[id]
    local L, R, front = wall.x * 16, wall.x * 16 + 16, (wall.to + 3) * 16
    local function put(mid, q, shade)
      local cu, cv = mid % ts.cols, floor(mid / ts.cols)
      for n, uv in ipairs({{0, 0}, {1, 0}, {1, 1}, {0, 1}}) do q[n][4], q[n][5], q[n][6] = (cu + uv[1]) / ts.cols, (cv + uv[2]) / ts.rows, shade end
      face(0, q[1], q[2], q[3], q[4], {tile = {l.pair, mid, 0}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows})
    end
    for y = wall.from, wall.to do
      local z = (y + 2) * 16
      put(bit.band(raw.blocks[y * raw.width + wall.x + 1], 0x3FF), {{L, 32, z}, {R, 32, z}, {R, 32, z + 16}, {L, 32, z + 16}}, P.ROUND)
      for n, mid in ipairs({0x20B, 0x213}) do
        local high = 48 - n * 16
        put(mid, {{L, high, z}, {L, high, z + 16}, {L, high - 16, z + 16}, {L, high - 16, z}}, P.ROUND)
        put(mid, {{R, high, z + 16}, {R, high, z}, {R, high - 16, z}, {R, high - 16, z + 16}}, P.ROUND)
      end
    end
    put(0x20C, {{L, 32, front}, {R, 32, front}, {R, 16, front}, {L, 16, front}}, P.ROUND)
    put(0x214, {{L, 16, front}, {R, 16, front}, {R, 0, front}, {L, 0, front}}, P.ROUND)
  end

  -- Rocks in the sea: round ones that wear their picture on the side the camera sees
  if outdoor then
    local names = {}
    for name in pairs(placed) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
      local def, off = voxel.mapOf(name), placed[name]
      for _, rock in ipairs(def and def.rocks or EMPTY) do
        local x, z, k = rock[1] + off.x, rock[2] + off.y, rock[3]
        if x >= x0 and z >= z0 and x < x1 and z < z1 then
          for j = 0, 1 do for i = 0, 1 do domes[key(x + i, z + j)] = true end end
          local ts = H.Tiles.get(def.pair)
          local blue = {}
          for j = 0, 15 do for i = 0, 15 do blue[Art.pixel(ts, Art.tile(ts, 0x170), i, j)] = true end end
          local tilt = math.rad(90 - 48.68)
          local fall, rise, R = math.cos(tilt), math.sin(tilt), 17
          local function point(i, j)
            local u, v = i - 16, j - 17
            local d = math.sqrt(u * u + v * v)
            if d > R then u, v = u * R / d, v * R / d end
            local w = math.sqrt(max(0, R * R - u * u - v * v))
            return x * 16 + 16 + u, max(-1, 2 - v * rise + w * fall), z * 16 + 14 + v * fall + w * rise
          end
          for j = 0, 31 do for i = 0, 31 do
            local mid = k[1 + floor(i / 16) + 2 * floor(j / 16)]
            if not blue[Art.pixel(ts, Art.tile(ts, mid), i % 16, j % 16)] then
              local cu, cv = mid % ts.cols, floor(mid / ts.cols)
              local u, v = (cu + (i % 16 + .5) / 16) / ts.cols, (cv + (j % 16 + .5) / 16) / ts.rows
              local function corner(a, b) local X, Y, Z = point(a, b) return {X, Y, Z, u, v, P.ROUND} end
              face(0, corner(i, j), corner(i + 1, j), corner(i + 1, j + 1), corner(i, j + 1), {tile = {def.pair, mid, 0}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows})
            end
          end end
        end
      end
    end
  end

  -- A whole block lying on the floor or standing in a wall, and the first row of the map's picture it covers
  local function whole(f)
    local w = f[6]
    if not w.tile or w.tile[3] == 'water' or w.set or not f[5] then return end
    local lx, hx, ly, hy, lz, hz, lu, hu, lv, hv = 1e9, -1e9, 1e9, -1e9, 1e9, -1e9, 1e9, -1e9, 1e9, -1e9
    for n = 2, 5 do
      local q = f[n]
      lx, hx, ly, hy, lz, hz = min(lx, q[1]), max(hx, q[1]), min(ly, q[2]), max(hy, q[2]), min(lz, q[3]), max(hz, q[3])
      local u, v = q[4] * w.cols - w.cu, q[5] * w.rows - w.cv
      lu, hu, lv, hv = min(lu, u), max(hu, u), min(lv, v), max(hv, v)
    end
    if abs(hx - lx - 16) > .1 or lx % 16 > .1 and lx % 16 < 15.9 or lu > .01 or hu < .99 or lv > .01 or hv < .99 then return end
    local wall
    if hy - ly < .1 and abs(hz - lz - 16) < .1 then wall = false elseif hz - lz < .1 and abs(hy - ly - 16) < .1 then wall = true else return end
    local from = floor(lz - hy + .5)
    if from % 16 ~= 0 or from < 0 or from >= l.height * 16 or not wall and hy > .5 then return end
    return floor(lx / 16 + .5), from / 16, wall, hz
  end
  -- What a room's floor and walls show is held against the game's own picture. Seen along the game's slant, a point's place in the
  -- picture is how far south it is less how high, so each pixel of the map belongs to the face nearest the camera there. The voxel mod's
  -- fills under and behind furniture are guesses: a wrong rug, a second picture on the wall, a shade that stops short.
  local function restore()
    local wide, deep = l.width * 16, l.height * 16
    local cells = H.raw()[id].blocks
    local function light(c) return floor(c / 65536) * .3 + floor(c / 256) % 256 * .59 + c % 256 * .11 end
    local function game(x, y)
      local cx, cy = floor(x / 16), floor(y / 16)
      local ts = H.Tiles.get(l.pair)
      return Art.pixel(ts, Art.tile(ts, bit.band(cells[cy * l.width + cx + 1], 0x3FF)), x % 16, y % 16)
    end
    local spots, order = {}, {}
    local depth, owner = {}, {}
    for n, f in ipairs(faces) do
      local a, b, c, d, w = f[2], f[3], f[4], f[5], f[6]
      local cx, cy, wall, front = whole(f)
      local spot
      if cx and cx >= 0 and cx < l.width then
        local k = cx .. ':' .. cy .. (wall and 'w' or 'f')
        spot = spots[k]
        if not spot then
          spot = {cx = cx, cy = cy, wall = wall, front = front, parts = {}}
          spots[k], order[#order + 1] = spot, spot
        end
        spot.parts[#spot.parts + 1] = n
      end
      local nx, nz = (b[2] - a[2]) * (c[3] - a[3]) - (b[3] - a[3]) * (c[2] - a[2]), (b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1])
      local flat = abs(a[2] - b[2]) + abs(b[2] - c[2]) < .01
      if flat or not ((a[6] or 1) < .7 and (w.picture or nz < 0)) and abs(nx) <= abs(nz) then
        local function tri(p, q, r)
          local x1, y1, x2, y2, x3, y3 = p[1], p[3] - p[2], q[1], q[3] - q[2], r[1], r[3] - r[2]
          local det = (x2 - x1) * (y3 - y1) - (x3 - x1) * (y2 - y1)
          if abs(det) < 1e-6 then return end
          for y = max(0, floor(min(y1, y2, y3))), min(deep - 1, floor(max(y1, y2, y3))) do
            for x = max(0, floor(min(x1, x2, x3))), min(wide - 1, floor(max(x1, x2, x3))) do
              local X, Y = x + .5 - x1, y + .5 - y1
              local s, t = (X * (y3 - y1) - (x3 - x1) * Y) / det, ((x2 - x1) * Y - X * (y2 - y1)) / det
              if s >= -1e-4 and t >= -1e-4 and s + t <= 1.0001 then
                local near, at = p[2] + s * (q[2] - p[2]) + t * (r[2] - p[2]), y * wide + x
                if near > (depth[at] or -1e9) - (spot and spot == owner[at] and .01 or 0) then depth[at], owner[at] = near, spot or true end
              end
            end
          end
        end
        tri(a, b, c)
        if d then tri(a, c, d) end
      end
    end
    -- The colours of bare floor and of bare wall
    local known, many = {[true] = {}, [false] = {}}, {[true] = 0, [false] = 0}
    local seat, count = {}, {}
    for k = 1, l.width * l.height do
      local mid = bit.band(cells[k], 0x3FF)
      count[mid] = (count[mid] or 0) + 1
      for _, side in ipairs({'left', 'right', 'back'}) do
        for _, m in ipairs(CHAIRS[l.pair] and CHAIRS[l.pair][side] or EMPTY) do if m == mid then seat[k - 1] = true end end
      end
    end
    for _, s in ipairs(order) do
      local c = cellAt(s.cx, s.cy)
      local mid = bit.band(cells[s.cy * l.width + s.cx + 1], 0x3FF)
      local same = faces[s.parts[1]][6].tile[2] == mid
      s.plain = count[mid] > 2 or s.wall
      s.bare = same and c and not c.prop and not seat[s.cy * l.width + s.cx]
      if s.bare and (s.wall or (c.collision or 0) ~= 7) then
        s.inks = {}
        for j = 0, 15 do for i = 0, 15 do s.inks[game(s.cx * 16 + i, s.cy * 16 + j)] = true end end
        for ink in pairs(s.inks) do known[s.wall][ink] = (known[s.wall][ink] or 0) + 1 end
        many[s.wall] = many[s.wall] + 1
      end
    end
    -- A mat's or a cupboard's colour is only taken for the floor's right beside it, or if a good part of the floor has it
    local function knows(s, ink)
      if (known[s.wall][ink] or 0) > max(2, many[s.wall] * .15) then return true end
      for j = -1, 1 do for i = -1, 1 do
        local n = spots[(s.cx + i) .. ':' .. (s.cy + j) .. (s.wall and 'w' or 'f')]
        if n and n.inks and n.inks[ink] and n.plain then return true end
      end end
    end
    -- What isn't theirs is a piece of furniture's, and so is a dark line that touches one
    local taken, queue = {}, {}
    local function take(at) if not taken[at] then taken[at] = true queue[#queue + 1] = at end end
    for y = 0, deep - 1 do for x = 0, wide - 1 do
      local at = y * wide + x
      local s = owner[at]
      if type(s) ~= 'table' or not s.bare and not knows(s, game(x, y)) then take(at) end
    end end
    local n = 1
    while queue[n] do
      local at = queue[n]
      n = n + 1
      local x, y = at % wide, floor(at / wide)
      for _, d in ipairs({{-1, 0}, {1, 0}, {0, -1}, {0, 1}}) do
        local u, v = x + d[1], y + d[2]
        if u >= 0 and v >= 0 and u < wide and v < deep and not taken[v * wide + u] and light(game(u, v)) < 100 then take(v * wide + u) end
      end
    end
    -- Where furniture hides the floor, it shows between chairs and table legs in 3D. A rug goes on there if it's the same on both sides.
    local under, pit = {}, id:find('^EM_TRAINER_HILL') ~= nil
    for y = 0, deep - 1 do
      local x = 0
      local function seen(u) local s = owner[y * wide + u] return type(s) == 'table' and not s.wall and not taken[y * wide + u] end
      while x < wide do
        if seen(x) then x = x + 1 else
          local a = x
          while x < wide and not seen(x) do x = x + 1 end
          if a > 1 and x < wide - 1 and x - a <= 96 and seen(a - 2) and seen(x + 1) then
            local ink = game(a - 1, y)
            if ink == game(a - 2, y) and ink == game(x, y) and ink == game(x + 1, y) then for u = a, x - 1 do under[y * wide + u] = ink end end
          end
        end
      end
    end
    local gone
    for _, s in ipairs(order) do
      local function shown(i, j)
        local v
        for _, n in ipairs(s.parts) do
          local w = faces[n][6]
          local ts = H.Tiles.get(w.tile[1])
          local x, y = w.tile[2] % ts.cols * 16 + i, floor(w.tile[2] / ts.cols) * 16 + j
          for _, layer in ipairs(w.tile[3] == 1 and {ts.imageData} or w.tile[3] == 2 and {ts.overImageData} or {ts.imageData, ts.overImageData}) do
            local r, gr, b, a = layer:getPixel(x, y)
            if a > .5 then v = floor(r * 255 + .5) * 65536 + floor(gr * 255 + .5) * 256 + floor(b * 255 + .5) end
          end
        end
        return v or 0
      end
      local ink, differs, has = {}, 0, {}
      for j = 0, 15 do for i = 0, 15 do has[shown(i, j)] = true end end
      for j = 0, 15 do for i = 0, 15 do
        local at = (s.cy * 16 + j) * wide + s.cx * 16 + i
        local now, want = shown(i, j), nil
        if owner[at] == s and not taken[at] then want = game(s.cx * 16 + i, s.cy * 16 + j)
        elseif not s.wall and not s.bare and not (pit and faces[s.parts[1]][6].tile[2] == 0x001) and under[at] and not has[under[at]] then want = under[at] end
        if want and want ~= now then differs = differs + 1 end
        ink[j * 16 + i] = want or now
      end end
      if differs > 0 then
        local picture = love.image.newImageData(16, 16)
        for j = 0, 15 do for i = 0, 15 do
          local v = ink[j * 16 + i]
          picture:setPixel(i, j, floor(v / 65536) / 255, floor(v / 256) % 256 / 255, v % 256 / 255, 1)
        end end
        local at = {data = picture, w = 16, h = 16}
        list[#list + 1] = at
        local f = faces[s.parts[1]]
        local w = f[6]
        for n = 2, 5 do
          local q = f[n]
          f[n] = {q[1], q[2], q[3], q[4] * w.cols - w.cu, q[5] * w.rows - w.cv, q[6]}
        end
        f[6] = {picture = at}
        gone = gone or {}
        for n = 2, #s.parts do gone[s.parts[n]] = true end
        P.restored = (P.restored or 0) + 1
      end
    end
    if gone then
      local kept = {}
      for n, f in ipairs(faces) do if not gone[n] then kept[#kept + 1] = f end end
      faces = kept
    end
  end
  -- The back wall goes on behind whatever stands in front of it: where the voxel mod leaves floor there, or nothing, the row's plain
  -- block of wall goes in
  local function stand(spans)
    local ts = H.Tiles.get(l.pair)
    local y0, clip, south = spans.y or 0, spans.clip or 0, spans.deck and spans.y or 0
    local fronts, tall = {}, {}
    for _, s in ipairs(spans) do
      for cx = s[1], min(s[2], l.width - 1) do fronts[cx], tall[cx] = s[3], s[4] end
    end
    local function bare(cx, cy)
      local c = cellAt(cx, cy)
      return c and not c.prop and not c.stairs and not (id == 'EM_MAUVILLE_CITY_GAME_CORNER' and cy < 2 and cx > 8 and cx < 16)
    end
    if spans.deck then
      -- The voxel mod's own pieces of this wall and its pillars, but not what stands along it
      local rest = {}
      for _, f in ipairs(faces) do
        local near, high, left = -1e9, -1e9, 1e9
        for n = 2, 5 do if f[n] then near, high, left = max(near, f[n][3]), max(high, f[n][2]), min(left, f[n][1]) end end
        local cx = floor(left / 16 + .01)
        local front = fronts[cx]
        if front and front == 4 and (cx < 2 or cx > 12) then front = 5 end
        -- What it cuts from the wall's blocks to stand behind the statues and flames is in the wall already
        local t = f[6].tile
        local cut = front == 4 and high > south + .1 and near < 5 * 16 + south + .2 and t and (t[2] == 0x201 or t[2] >= 0x203 and t[2] <= 0x20A
          or cx == 5 or cx == 11 or t[2] == 0x20C and high > south + 16)
        if not front or f[6].picture or not cut and near > front * 16 + south + .2 then rest[#rest + 1] = f end
      end
      faces = rest
    end
    -- The voxel mod's thin cap along the front of a wall's top, in one colour of the wall. Where the wall is lower than its picture is
    -- tall, the rows above it are drawn there already.
    local function capped(f)
      local lx, hx, ly, hy, lz, hz = 1e9, -1e9, 1e9, -1e9, 1e9, -1e9
      for n = 2, 5 do
        local q = f[n]
        if not q then return false end
        lx, hx, ly, hy, lz, hz = min(lx, q[1]), max(hx, q[1]), min(ly, q[2]), max(hy, q[2]), min(lz, q[3]), max(hz, q[3])
      end
      local cx = floor((lx + hx) / 32)
      local front, n = fronts[cx], tall[cx]
      return front and front > n and hy - ly < .1 and abs(hy - n * 16 - y0) < .1 and abs(hz - front * 16 - south) < .1 and hz - lz < 4.1 and hx - lx > 15.9
    end
    local kept = {}
    for _, f in ipairs(faces) do
      local w, drop = f[6], capped(f)
      if not drop and w.tile and f[5] then
        local lx, hx, ly, hy, lz, hz = 1e9, -1e9, 1e9, -1e9, 1e9, -1e9
        for n = 2, 5 do
          local q = f[n]
          lx, hx, ly, hy, lz, hz = min(lx, q[1]), max(hx, q[1]), min(ly, q[2]), max(hy, q[2]), min(lz, q[3]), max(hz, q[3])
        end
        local cx = floor((lx + hx) / 32)
        local front = fronts[cx]
        -- The voxel mod's own thin walls inside this one
        if front and hy > 31 and lx >= cx * 16 - .1 and hx <= cx * 16 + 16.1 and hz <= front * 16 + .1 and l:collAt(cx, floor((lz + hz) / 32)) == 7 and bare(cx, floor((lz + hz) / 32)) then drop = true end
        if front and lx % 16 < .1 and abs(hx - lx - 16) < .1 and hz <= front * 16 + .1 then
          if hy - ly < .1 then drop = abs(hz - lz - 16) < .1
          elseif hz - lz < .1 then
            for cy = 0, front - 1 do drop = drop or l:midAt(cx, cy) == w.tile[2] and bare(cx, cy) end
          end
        end
      end
      if not drop then kept[#kept + 1] = f end
    end
    faces = kept
    local function put(mid, a, b, c, d)
      local cu, cv = mid % ts.cols, floor(mid / ts.cols)
      for _, q in ipairs({a, b, c, d}) do q[4], q[5], q[6] = (cu + q[4] / 16) / ts.cols, (cv + q[5] / 16) / ts.rows, P.ROUND end
      face(0, a, b, c, d, {tile = {l.pair, mid, 0}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows, set = y0 > 0 or nil})
    end
    if spans.deck then
      for _, cx in ipairs({0, 1, 13, 14}) do
        local x, z = cx * 16, 4 * 16 + south
        put(l:midAt(cx, 4), {x, y0, z, 0, 0}, {x + 16, y0, z, 16, 0}, {x + 16, y0, z + 16, 16, 16}, {x, y0, z + 16, 0, 16})
      end
    end
    -- The block to draw: the game's own, or behind furniture the one the rest of that row has most of
    local function block(cx, cy)
      if bare(cx, cy) then return l:midAt(cx, cy) end
      if spans.plain and spans.plain[cy] then return spans.plain[cy] end
      local tally, best = {}, nil
      for x = 0, l.width - 1 do
        if fronts[x] == fronts[cx] and bare(x, cy) then
          local mid = l:midAt(x, cy)
          tally[mid] = (tally[mid] or 0) + 1
          if not best or tally[mid] > tally[best] then best = mid end
        end
      end
      return best or l:midAt(cx, cy)
    end
    for cx, front in pairs(fronts) do
      local L, R, z, n = cx * 16, cx * 16 + 16, front * 16 + south, tall[cx]
      for cy = 0, front - 1 do
        local mid = cy >= front - n and block(cx, cy) or l:midAt(cx, cy)
        if cy >= front - n then
          local top, cut = (front - cy) * 16 + y0, cy == 0 and clip or 0
          put(mid, {L, top - cut, z, 0, cut}, {R, top - cut, z, 16, cut}, {R, top - 16, z, 16, 16}, {L, top - 16, z, 0, 16})
        else
          local y, near = n * 16 + y0, (cy + n) * 16 + south
          put(mid, {L, y, near, 0, 0}, {R, y, near, 16, 0}, {R, y, near + 16, 16, 16}, {L, y, near + 16, 0, 16})
        end
      end
      -- Where a wall stands further forward than the one beside it, its end shows: its own colours, taken just inside its edge
      for _, side in ipairs({-1, 1}) do
        local other = fronts[cx + side]
        if other and other < front then
          local x, u = side < 0 and L or R, side < 0 and 5 or 11
          for cy = front - n, front - 1 do
            local mid, top = block(cx, cy), (front - cy) * 16 + y0
            for at = other, front - 1 do
              local far, near = at * 16 + south, at * 16 + 16 + south
              if side < 0 then put(mid, {x, top, far, u, 0}, {x, top, near, u, 0}, {x, top - 16, near, u, 16}, {x, top - 16, far, u, 16})
              else put(mid, {x, top, near, u, 0}, {x, top, far, u, 0}, {x, top - 16, far, u, 16}, {x, top - 16, near, u, 16}) end
            end
          end
        end
      end
    end
  end
  -- The roof over Mauville's prize counter: a U on the wall like the counter below it, with a front of its own that is cut off at the
  -- corners. The wall goes on behind it.
  local function kiosk()
    local ts = H.Tiles.get(l.pair)
    local high = 24
    local function put(x, y, a, b, c, d)
      local mid = l:midAt(floor(x / 16), floor(y / 16))
      local cu, cv = mid % ts.cols, floor(mid / ts.cols)
      local u, v = (cu + (x % 16 + .5) / 16) / ts.cols, (cv + (y % 16 + .5) / 16) / ts.rows
      for _, q in ipairs({a, b, c, d}) do q[4], q[5], q[6] = u, v, P.ROUND end
      face(0, a, b, c, d, {tile = {l.pair, mid, 0}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows})
    end
    for i = 0, 111 do
      local X, n = 144 + i, min(i, 111 - i)
      local from, to = min(26, 18 + n), min(30, 23 + n)
      for y = 8, from - 1 do
        -- Inside the U is the wall
        if n < 10 or y >= 18 or n < 12 and y >= n + 6 then
          put(X, y, {X, high, y + high}, {X + 1, high, y + high}, {X + 1, high, y + high + 1}, {X, high, y + high + 1})
        end
      end
      for y = from, to do
        local top, Z = high - (y - from), from + high
        put(X, y, {X, top, Z}, {X + 1, top, Z}, {X + 1, top - 1, Z}, {X, top - 1, Z})
      end
    end
  end
  -- The Elite Four's halls: the platform, the floor below it, the flight between its two rails
  local function flight()
    local ts = H.Tiles.get(l.pair)
    local kept, deep = {}, l.height * 16
    for _, f in ipairs(faces) do
      local near, high = -1e9, -1e9
      for n = 2, 5 do if f[n] then near, high = max(near, f[n][3]), max(high, f[n][2]) end end
      if not (f[6].tile or f[6].picture) or near < 48.1 or high > 49 then kept[#kept + 1] = f end
    end
    faces = kept
    local function put(mid, ...)
      local cu, cv = mid % ts.cols, floor(mid / ts.cols)
      local q = {...}
      for _, p in ipairs(q) do p[4], p[5], p[6] = (cu + p[4] / 16) / ts.cols, (cv + p[5] / 16) / ts.rows, P.ROUND end
      face(0, q[1], q[2], q[3], q[4], {tile = {l.pair, mid, 0}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows, set = true})
    end
    local function flat(mid, x, a, b, y, z, v, w)
      put(mid, {x + a, y, z, a, v}, {x + b, y, z, b, v}, {x + b, y, z + w - v, b, w}, {x + a, y, z + w - v, a, w})
    end
    local function edge(mid, x, a, b)
      flat(mid, x, a, b, 24, 80, 0, 8)
      put(mid, {x + a, 24, 88, a, 8}, {x + b, 24, 88, b, 8}, {x + b, 16, 88, b, 16}, {x + a, 16, 88, a, 16})
      put(0x2E4, {x + a, 16, 88, a, 0}, {x + b, 16, 88, b, 0}, {x + b, 0, 88, b, 16}, {x + a, 0, 88, a, 16})
      flat(0x2E7, x, a, b, 0, 88, 8, 16)
      flat(0x2E7, x, a, b, 0, 96, 0, 16)
    end
    for cx = 0, l.width - 1 do
      local x = cx * 16
      for cy = 3, 4 do flat(l:midAt(cx, cy), x, 0, 16, 24, cy * 16, 0, 16) end
      local rail = (cx == 3 or cx == 7) and (cx == 3 and {3, 15, 0, 3} or {1, 13, 13, 16})
      if rail then edge(0x2DC, x, rail[3], rail[4]) elseif cx < 3 or cx > 7 then edge(0x2DC, x, 0, 16) end
      for cy = 5, l.height - 1 do
        local mid, z = l:midAt(cx, cy), cy * 16
        local a, b = SLOPE(z, deep), SLOPE(z + 16, deep)
        if rail then
          local L, R = rail[1], rail[2]
          if cy > 6 then flat(0x2E7, x, rail[3], rail[4], 0, z, 0, 16) end
          put(mid, {x + L, a + 8, z, L, 0}, {x + R, a + 8, z, R, 0}, {x + R, b + 8, z + 16, R, 16}, {x + L, b + 8, z + 16, L, 16})
          -- Its sides, in the colour just inside its outline
          for _, s in ipairs({{L, L + 1.5, true}, {R, R - 1.5}}) do
            local X, u, west = x + s[1], s[2], s[3]
            local low = (west == (cx == 3 or nil)) and 0 or nil
            if west then put(mid, {X, a + 8, z, u, 8}, {X, b + 8, z + 16, u, 8}, {X, low or b, z + 16, u, 15}, {X, low or a, z, u, 15})
            else put(mid, {X, b + 8, z + 16, u, 8}, {X, a + 8, z, u, 8}, {X, low or a, z, u, 15}, {X, low or b, z + 16, u, 15}) end
          end
        elseif cx > 3 and cx < 7 then
          put(mid, {x, a, z, 0, 0}, {x + 16, a, z, 16, 0}, {x + 16, b, z + 16, 16, 16}, {x, b, z + 16, 0, 16})
        elseif cy > 6 then flat(mid, x, 0, 16, 0, z, 0, 16) end
      end
    end
  end
  local function mend()
    if id == 'EM_BATTLE_FRONTIER_BATTLE_ARENA_LOBBY' then
      -- The game marks one block of the wooden floor's edge as the way down from it: it looks like the one beside it
      local kept = {}
      for _, f in ipairs(faces) do
        local low, high, near, far = 1e9, -1e9, -1e9, 1e9
        for n = 2, 5 do if f[n] then low, high, near, far = min(low, f[n][1]), max(high, f[n][1]), max(near, f[n][3]), min(far, f[n][3]) end end
        local inside = far > 111 and near < 129.5
        if not (inside and low > 111 and high < 129) then kept[#kept + 1] = f end
        if inside and low > 127 and high < 145 and high - low > 15 then
          local g = {unpack(f, 1, 6)}
          for n = 2, 5 do if f[n] then g[n] = {f[n][1] - 16, unpack(f[n], 2, 6)} end end
          kept[#kept + 1] = g
        end
      end
      faces = kept
    end
    if WALLS[id] then
      stand(WALLS[id])
      if id:find('^EM_EVER_GRANDE_CITY_HALL%d$') then flight() end
      if id == 'EM_MAUVILLE_CITY_GAME_CORNER' then kiosk() end
      return
    end
    local walls = {}
    for _, f in ipairs(faces) do
      local cx, cy, wall, front = whole(f)
      if cx and wall then
        walls[cy] = walls[cy] or {}
        walls[cy][cx] = {front, f[6].tile}
      end
    end
    for cy = 0, 2 do
      local row, tally, best, fronts, front = walls[cy], {}, nil, {}, nil
      for cx = 0, l.width - 1 do
        local w = row and row[cx]
        if w then
          tally[w[2][2]] = (tally[w[2][2]] or 0) + 1
          fronts[w[1]] = (fronts[w[1]] or 0) + 1
          if not best or tally[w[2][2]] > tally[best] then best = w[2][2] end
          if not front or fronts[w[1]] > fronts[front] then front = w[1] end
        end
      end
      if best and fronts[front] >= 3 then
        for cx = 0, l.width - 1 do
          if not row[cx] and not (vdef.id and voxel.V.require('InteriorDiorama').VOID_BY_MAP[vdef.id] or EMPTY)[l:midAt(cx, cy)] then
            local ts = H.Tiles.get(l.pair)
            -- A machine or a doorway that no furniture is made of is part of the wall's picture
            local c = cellAt(cx, cy)
            local mid = c and not c.prop and not c.stairs and (cy + 1) * 16 <= front and l:midAt(cx, cy) or id == 'EM_EVER_GRANDE_CITY_HALL_OF_FAME' and 0x2D1 or best
            local cu, cv = mid % ts.cols, floor(mid / ts.cols)
            local L, R, top = cx * 16, cx * 16 + 16, front - cy * 16
            local function at(x, y, u, v) return {x, y, front, (cu + u) / ts.cols, (cv + v) / ts.rows, 1} end
            if cy == 0 then
              face(0, {L, top, front - 4, cu / ts.cols, (cv + .03) / ts.rows, P.ROUND}, {R, top, front - 4, cu / ts.cols, (cv + .03) / ts.rows, P.ROUND},
                {R, top, front, cu / ts.cols, (cv + .03) / ts.rows, P.ROUND}, {L, top, front, cu / ts.cols, (cv + .03) / ts.rows, P.ROUND},
                {tile = {l.pair, mid, 0}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows})
            end
            face(0, at(L, top, 0, 0), at(R, top, 1, 0), at(R, top - 16, 1, 1), at(L, top - 16, 0, 1), {tile = {l.pair, mid, 0}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows})
          end
        end
      end
    end
  end
  if not outdoor and def.mapType == 8 then
    mend()
    restore()
    -- Where the wall beside a room's back wall is lower, the game's picture is black above it. That is no lid on the wall: the back
    -- wall goes on behind it. Deeper black places keep theirs.
    local kept, ts = {}, H.Tiles.get(l.pair)
    local function strip(cx)
      if cx < 0 or cx >= l.width or l.height < 2 then return false end
      local below = Art.tile(ts, bit.band(H.raw()[id].blocks[l.width + cx + 1], 0x3FF))
      for y = 0, 15 do for x = 0, 15 do if Art.pixel(ts, below, x, y) < 0x080808 then return false end end end
      return true
    end
    for _, f in ipairs(faces) do
      local w, x0, x1, y0, y1 = f[6], 0, 16, 0, 16
      if w.tile and w.cols and w.tile[1] == l.pair and f[2][2] > 0 and f[2][2] == f[3][2] and f[3][2] == f[4][2]
        and min(f[2][3], f[3][3], f[4][3]) - f[2][2] < 16 and strip(floor((min(f[2][1], f[3][1], f[4][1]) + .5) / 16)) then
        x0, x1, y0, y1 = 16, 0, 16, 0
        for y = 0, 15 do for x = 0, 15 do
          if Art.pixel(ts, Art.tile(ts, w.tile[2]), x, y) >= 0x080808 then x0, x1, y0, y1 = min(x0, x), max(x1, x + 1), min(y0, y), max(y1, y + 1) end
        end end
      end
      local whole = x0 == 0 and x1 == 16 and y0 == 0 and y1 == 16
      if not whole and x1 > x0 then
        -- The corners with the smallest and the largest place in the picture, across and down
        local across, down = {}, {}
        for n = 2, 5 do
          local q = f[n]
          if q then
            local u, v = q[4] * w.cols - w.cu, q[5] * w.rows - w.cv
            if not across[1] or u < across[1][1] then across[1] = {u, q[1]} end
            if not across[2] or u > across[2][1] then across[2] = {u, q[1]} end
            if not down[1] or v < down[1][1] then down[1] = {v, q[3]} end
            if not down[2] or v > down[2][1] then down[2] = {v, q[3]} end
          end
        end
        local function cut(at, ends, from, to)
          local wide = ends[2][1] - ends[1][1]
          local new = max(from / 16, min(to / 16, at))
          return new, wide > 0 and ends[1][2] + (ends[2][2] - ends[1][2]) * (new - ends[1][1]) / wide or ends[1][2]
        end
        if f[5] and across[1][1] < x1 / 16 and across[2][1] > x0 / 16 and down[1][1] < y1 / 16 and down[2][1] > y0 / 16 then
          for n = 2, 5 do
            local q = f[n]
            local u, x = cut(q[4] * w.cols - w.cu, across, x0, x1)
            local v, z = cut(q[5] * w.rows - w.cv, down, y0, y1)
            f[n] = {x, q[2], z, (u + w.cu) / w.cols, (v + w.cv) / w.rows, q[6]}
          end
          whole = true
        end
      end
      if whole then kept[#kept + 1] = f end
    end
    faces = kept
  end

  local function extent(f)
    local lx, hx, ly, hy, lz, hz = 1e9, -1e9, 1e9, -1e9, 1e9, -1e9
    for n = 2, 5 do
      local q = f[n]
      if q then lx, hx, ly, hy, lz, hz = min(lx, q[1]), max(hx, q[1]), min(ly, q[2]), max(hy, q[2]), min(lz, q[3]), max(hz, q[3]) end
    end
    return lx, hx, ly, hy, lz, hz
  end
  local function piece(mid, a, b, c, d, kind, pair)
    pair = pair or l.pair
    local ts = H.Tiles.get(pair)
    local cu, cv = mid % ts.cols, floor(mid / ts.cols)
    for _, q in ipairs({a, b, c, d}) do q[4], q[5], q[6] = (cu + q[4] / 16) / ts.cols, (cv + q[5] / 16) / ts.rows, P.ROUND end
    face(kind or 0, a, b, c, d, {tile = {pair, mid, 0}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows, set = true})
  end
  -- A boulder: 27 pixels wide, 18 deep and 17 high, with its picture as the game shows it from the front. A small rock is half that, and its
  -- picture is taken from inside the foam round it.
  for z = z0, z1 do for x = x0, x1 do
    local c = cellAt(x, z)
    if c and c.stone and c.stone.lump then
      P.mound(c.stone.lump, c.base or 0, function(...) piece(...) end)
    elseif c and c.stone and c.stone.w and not c.stone.cone then
      -- A wider one: rounded at its corners, level on top, and a little over a block high. A point of it is in the picture where one sees it from the
      -- front, as far up as it's high.
      local w, d, y0 = c.stone.w, c.stone.d, c.base or 0
      local rx, front, rear, high = w * 8 - 2.5, d * 16 - 2.5, 12, d == 2 and 19 or 22
      local rz = (front - rear) / 2
      local X, Z = w * 8, rear + rz
      local rings, turns = 9, w * 12
      local function at(ring, turn)
        local e, way = ring / rings, turn * 2 * math.pi / turns
        local s, k = math.sin(way), math.cos(way)
        local out = (1 - e) ^ .5 / (abs(s) ^ 3 + abs(k) ^ 3) ^ (1 / 3)
        return X + rx * out * s, high * (1 - (1 - e) ^ 2.4), Z + rz * out * k
      end
      for ring = 0, rings - 1 do for turn = 0, turns - 1 do
        local corners, u, v = {}, 0, 0
        for n, q in ipairs({{ring + 1, turn}, {ring + 1, turn + 1}, {ring, turn + 1}, {ring, turn}}) do
          local i, up, k = at(q[1], q[2])
          corners[n] = {x * 16 + i, y0 + up, z * 16 + k, P.pixel(i, k - up, 0, w * 16)}
          u, v = u + corners[n][4] / 4, v + corners[n][5] / 4
        end
        local bx, bz = max(0, min(w - 1, floor(u / 16))), max(0, min(d - 1, floor(v / 16)))
        for _, q in ipairs(corners) do q[4], q[5] = max(.05, min(15.95, q[4] - bx * 16)), max(.05, min(15.95, q[5] - bz * 16)) end
        -- The last ring comes to a point
        if ring == rings - 1 then corners[2], corners[3], corners[4] = corners[3], corners[4], nil end
        piece(c.stone[bz * w + bx + 1], corners[1], corners[2], corners[3], corners[4], nil, c.stone.pairs[bz * w + bx + 1])
      end end
    elseif c and c.stone then
      local small = #c.stone == 1
      local cone = c.stone.cone
      local size, inner = small and .5 or cone and 2 or 1, small and .84 or 1
      local X, Z, y0 = x * 16 + (small and 8 or cone and 30 or 14.5), z * 16 + (cone and 40 or 21 * size), c.base or 0
      local function at(ring, turn)
        local r, up, way = math.cos(ring * math.pi / 16.2), 17 * math.sin(ring * math.pi / 16.2), turn * math.pi / 12
        if cone then up = 19 * (1 - r) ^ .8 end
        return 13.5 * r * math.sin(way), up, 9 * r * math.cos(way)
      end
      for ring = 0, 7 do for turn = 0, 23 do
        local corners, u, v = {}, 0, 0
        for n, q in ipairs({{ring + 1, turn}, {ring + 1, turn + 1}, {ring, turn + 1}, {ring, turn}}) do
          local i, up, k = at(q[1], q[2])
          corners[n] = {X + i * size, y0 + up * size, Z + k * size, ((small and 16 or 14.8) + i * (.93 - up / 120) * inner) * size,
            ((small and 19 or 21) + (max(k, 0) * .96 - up * .93) * inner) * size}
          u, v = u + corners[n][4] / 4, v + corners[n][5] / 4
        end
        local right, low = u >= 16 and 1 or 0, v >= 16 and 1 or 0
        if cone then right, low = max(0, min(3, floor(u / 16))), max(0, min(3, floor(v / 16))) end
        for _, q in ipairs(corners) do q[4], q[5] = max(.05, min(15.95, q[4] - right * 16)), max(.05, min(15.95, q[5] - low * 16)) end
        piece(c.stone[1 + right + low * (cone and 4 or 2)], corners[1], corners[2], corners[3], corners[4], nil, c.pair)
      end end
    end
  end end
  -- Trainer Hill's door: an arch nearly two blocks high against the cliff, a little wider than its block, with a step inside
  if outdoor then
    local doors = {}
    for z = z0 + 1, z1 - 1 do for x = x0 + 1, x1 - 1 do
      local c, up = cellAt(x, z), cellAt(x, z - 1)
      if c and up and c.pair == 'general__mauville' and c.pair == l.pair and c.mid == 0x397 and up.mid == 0x3AD then doors[#doors + 1] = {x, z} end
    end end
    for _, at in ipairs(doors) do
      local kept = {}
      for _, f in ipairs(faces) do
        local lx, hx, ly, hy, lz, hz = extent(f)
        local cx, cz = floor((lx + hx) / 32), floor((lz + hz) / 32)
        -- The front of the block's own step lies right on the line to the next one
        if hz - lz < .1 and abs(hz - at[2] * 16 - 16) < .1 then cz = at[2] end
        if cx ~= at[1] or cz ~= at[2] and cz ~= at[2] - 1 then kept[#kept + 1] = f end
      end
      faces = kept
      local L, N, y0 = at[1] * 16, at[2] * 16, ground(at[1] * 16 + 8, at[2] * 16 + 24) * 16
      -- The arch stands a little out from the rock
      local R, S = L + 16, N + 17
      -- A part of a block standing up. The arch's own lower blocks stand on the ground, the others on top of those.
      local function front(mid, x, u, w, v, h, z)
        local top = y0 + 32 - v - ((mid == 0x3BF or mid == 0x3CF) and 16 or 0)
        piece(mid, {x + u, top, z, u, v}, {x + u + w, top, z, u + w, v}, {x + u + w, top - h, z, u + w, v + h}, {x + u, top - h, z, u, v + h})
      end
      piece(0x07C, {L, y0 + 32, N - 16, 0, 0}, {R, y0 + 32, N - 16, 16, 0}, {R, y0 + 32, N, 16, 16}, {L, y0 + 32, N, 0, 16})
      front(0x3AD, L, 0, 16, 0, 4, N)
      front(0x3AD, L, 0, 16, 3, 13, S)
      for n = 1, 5 do
        front(0x3B7, L - 16, 16 - n, 1, 3 + n, 13 - n, S)
        front(0x3C7, R, n - 1, 1, 3 + n, 13 - n, S)
      end
      front(0x3BF, L - 16, 11, 5, 0, 16, S)
      front(0x3CF, R, 0, 5, 0, 16, S)
      -- Behind the corners' steps, so that nothing shows between them and the slopes
      piece(0x3AD, {L - 5, y0 + 24, S - .1, 0, 4}, {L, y0 + 29, S - .1, 1, 4}, {L, y0 + 20, S - .1, 1, 7}, {L - 5, y0 + 20, S - .1, 0, 7})
      piece(0x3AD, {R, y0 + 29, S - .1, 0, 9}, {R + 5, y0 + 24, S - .1, 1, 9}, {R + 5, y0 + 20, S - .1, 1, 10}, {R, y0 + 20, S - .1, 0, 10})
      -- Its top, the two slopes beside that, and its sides
      piece(0x3AD, {L, y0 + 29, N, 0, 3}, {R, y0 + 29, N, 16, 3}, {R, y0 + 29, S, 16, 7}, {L, y0 + 29, S, 0, 7})
      piece(0x3AD, {L - 5, y0 + 24, N, 0, 4}, {L, y0 + 29, N, 1, 4}, {L, y0 + 29, S, 1, 7}, {L - 5, y0 + 24, S, 0, 7})
      piece(0x3AD, {R, y0 + 29, N, 0, 4}, {R + 5, y0 + 24, N, 1, 4}, {R + 5, y0 + 24, S, 1, 7}, {R, y0 + 29, S, 0, 7})
      piece(0x3AD, {L - 5, y0 + 24, N, 0, 8}, {L - 5, y0 + 24, S, 4, 8}, {L - 5, y0, S, 4, 14}, {L - 5, y0, N, 0, 14})
      piece(0x3AD, {R + 5, y0 + 24, S, 0, 8}, {R + 5, y0 + 24, N, 4, 8}, {R + 5, y0, N, 4, 14}, {R + 5, y0, S, 0, 14})
      -- Inside: dark walls, and the step one stands on
      piece(0x397, {L, y0 + 16, N, 0, 0}, {R, y0 + 16, N, 16, 0}, {R, y0 + 8, N, 16, 8}, {L, y0 + 8, N, 0, 8})
      piece(0x397, {L, y0 + 16, S, 0, 0}, {L, y0 + 16, N, 16, 0}, {L, y0, N, 16, 8}, {L, y0, S, 0, 8})
      piece(0x397, {R, y0 + 16, N, 0, 0}, {R, y0 + 16, S, 16, 0}, {R, y0, S, 16, 8}, {R, y0, N, 0, 8})
      piece(0x397, {L, y0 + 8, N, 0, 11}, {R, y0 + 8, N, 16, 11}, {R, y0 + 8, S, 16, 15}, {L, y0 + 8, S, 0, 15})
      piece(0x397, {L, y0 + 8, S, 0, 13}, {R, y0 + 8, S, 16, 13}, {R, y0, S, 16, 16}, {L, y0, S, 0, 16})
    end
  end
  -- The wing of the Safari Zone's long house, as high as the house, with walls down its sides and across its end. The house's own roof is
  -- plain in its model, and gets the game's picture too.
  for _, w in ipairs(cache.wings or EMPTY) do
    local top = ground(w.x * 16 + 40, w.last * 16 + 8) * 16 + 48
    -- Three blocks, one on the other. The lowest leaves out the dark line at its right where the wall goes on. A house's own kind of face
    -- is what lights its windows at night.
    local function wall(mids, a, b)
      for n, mid in ipairs(mids) do
        local high, low, v = top - n * 16 + 16, top - n * 16, mid == 0x343 and not mids.last and 13 or 16
        piece(mid, {a[1], high, a[2], 0, 0}, {b[1], high, b[2], v, 0}, {b[1], low, b[2], v, 16}, {a[1], low, a[2], 0, 16}, 10)
      end
    end
    for z = max(z0, w.first - 1), min(z1, w.last) do for x = max(x0, w.west), min(x1, w.x + 4) do
      local L, R, N, S = x * 16, x * 16 + 16, z * 16, z * 16 + 16
      local house, y = z < w.first + 2, top + (x < w.x - 1 and .2 or 0)
      if x >= w.x or house then
        local edge = x == w.x + 4 and 1 or x == (house and w.west or w.x) and -1 or 0
        local mid = (z == w.first - 1 and 0x329 or 0x331) + edge
        piece(mid, {L, y, N, 0, 0}, {R, y, N, 16, 0}, {R, y, S, 16, 16}, {L, y, S, 0, 16})
      end
      if x == w.x + 4 then wall({0x339, 0x337 - z % 2, 0x343}, {R, S}, {R, N}) end
      if x == w.x and not house then wall({0x339, 0x336 + z % 2, 0x343}, {L, N}, {L, S}) end
      if x == w.x - 1 and z == w.first + 1 then wall({0x339, 0x337, 0x31C}, {L, S}, {R, S}) end
      if x >= w.x and z == w.last then
        local n = x - w.x + 1
        wall({({0x338, 0x339, 0x339, 0x339, 0x33A})[n], ({0x333, 0x337, 0x334, 0x336, 0x335})[n], n == 1 and 0x342 or 0x343, last = n == 5}, {L, S}, {R, S})
      end
    end end
  end
  -- The voxel mod takes a wall behind a wall for one of four blocks, and squeezes both pictures into it. It also lays the front wall's
  -- doorway and the posts beside the stairs flat on the floor: the whole front wall stands here, all but the stairs.
  for _, s in ipairs(BEHIND[id] or EMPTY) do
    local front, back = s[3] * 16, s[3] * 16 - 32
    local function stands(cx)
      local mid = cx >= 0 and cx < l.width and l:midAt(cx, s[3] - 1)
      return mid and mid ~= 0x2DE and mid ~= 0x0CF
    end
    local kept = {}
    for _, f in ipairs(faces) do
      local lx, hx, ly, hy, lz, hz = extent(f)
      local cx = floor((lx + hx) / 32)
      local inside = stands(cx) and hx - lx < 16.2 and hz <= front + .1 and lz > (cx >= s[1] and cx <= s[2] and back - 32.1 or back - .1)
      -- What stands on the upper floor's last row ends where this wall begins
      if inside and hz <= back + .1 and not (cx >= s[1] and cx <= s[2]) then inside = false end
      if not (inside and (f[6].tile or f[6].picture)) then kept[#kept + 1] = f end
    end
    faces = kept
    for cx = 0, l.width - 1 do
      if stands(cx) then
        local L, R = cx * 16, cx * 16 + 16
        for n = cx >= s[1] and cx <= s[2] and 0 or 2, 3 do
          local z, top, mid = n < 2 and back or front, 32 - n % 2 * 16, l:midAt(cx, s[3] - 4 + n)
          piece(mid, {L, top, z, 0, 0}, {R, top, z, 16, 0}, {R, top - 16, z, 16, 16}, {L, top - 16, z, 0, 16})
          -- Beside the stairs the wall's end shows, in the colour at its edge
          if n > 1 and not stands(cx - 1) and cx > 0 then
            piece(mid, {L, top, z - 6, 1.5, 0}, {L, top, z, 1.5, 0}, {L, top - 16, z, 1.5, 16}, {L, top - 16, z - 6, 1.5, 16})
          end
          if n > 1 and not stands(cx + 1) and cx < l.width - 1 then
            piece(mid, {R, top, z, 14.5, 0}, {R, top, z - 6, 14.5, 0}, {R, top - 16, z - 6, 14.5, 16}, {R, top - 16, z, 14.5, 16})
          end
        end
        for z = back, front - 16, 16 do piece(0x2E7, {L, 0, z, 0, 0}, {R, 0, z, 16, 0}, {R, 0, z + 16, 16, 16}, {L, 0, z + 16, 0, 16}) end
      end
    end
  end
  local low = LOW[id] or (id:find('SQUARE') or id:find('PYRAMID_FLOOR')) and LOW[l.pair] or l.pair:sub(1, 11) == 'secret_base' and LOW.secret_base
  if low then
    local ts, high = H.Tiles.get(l.pair), low.high
    local open, edges, colours = {}, {}, {}
    for mid = low.made or 0x400, 0x3FF do open[mid] = true end
    for _, mid in ipairs(low.wall or EMPTY) do open[mid] = nil end
    for _, mid in ipairs(low.open) do open[mid] = true end
    for _, mid in ipairs(low.edges) do edges[mid] = true end
    for y = 0, 15 do for x = 0, 15 do colours[Art.pixel(ts, Art.tile(ts, low.floor), x, y)] = true end end
    local y0
    for cy = 0, l.height - 1 do for cx = 0, l.width - 1 do
      if not y0 and open[l:midAt(cx, cy)] then y0 = ground(cx * 16 + 8, cy * 16 + 8) * 16 end
    end end
    y0 = y0 or 0
    -- Off the map the rock goes on
    local function rock(cx, cy) return cx < 0 or cy < 0 or cx >= l.width or cy >= l.height or not open[l:midAt(cx, cy)] end
    local function filled(x, y)
      local cx, cy = floor(x / 16), floor(y / 16)
      if not rock(cx, cy) then return false end
      if cx < 0 or cy < 0 or cx >= l.width or cy >= l.height then return true end
      local mid = l:midAt(cx, cy)
      return not edges[mid] or not colours[Art.pixel(ts, Art.tile(ts, mid), x % 16, y % 16)]
    end
    local kept = {}
    for _, f in ipairs(faces) do
      local lx, hx, ly, hy, lz, hz = extent(f)
      local cx, cy = floor((lx + hx) / 32), floor((lz + hz) / 32)
      if hy - ly > 1 then cy = floor((max(lz, hz) - .5) / 16) end
      local on = cx >= 0 and cy >= 0 and cx < l.width and cy < l.height
      if not (f[6].tile and on and not open[f[6].tile[2]]) and not (f[6].tile and on and rock(cx, cy)) and not (f[6].picture and on and rock(cx, cy) and hx - lx < 17 and hz - lz < 17 and lz > 1) then kept[#kept + 1] = f end
    end
    faces = kept
    for cy = 0, l.height - 1 do for cx = 0, l.width - 1 do
      if rock(cx, cy) then
        local mid, X, Z = l:midAt(cx, cy), cx * 16, cy * 16
        local lift = rock(cx, cy + 1) and 16 or 16 - high
        piece(low.floor, {X, y0, Z, 0, 0}, {X + 16, y0, Z, 16, 0}, {X + 16, y0, Z + 16, 16, 16}, {X, y0, Z + 16, 0, 16})
        -- The top, and below it the front, which is as many rows of the picture as it is high
        local function part(a, b, r, s)
          if r < lift then
            local e = min(s, lift)
            piece(mid, {X + a, y0 + high, Z + r + high, a, r}, {X + b, y0 + high, Z + r + high, b, r}, {X + b, y0 + high, Z + e + high, b, e}, {X + a, y0 + high, Z + e + high, a, e})
          end
          if s > lift then
            local e = max(r, lift)
            piece(mid, {X + a, y0 + 16 - e, Z + 16, a, e}, {X + b, y0 + 16 - e, Z + 16, b, e}, {X + b, y0 + 16 - s, Z + 16, b, s}, {X + a, y0 + 16 - s, Z + 16, a, s})
          end
        end
        if not edges[mid] then part(0, 16, 0, 16)
        else
          for r = 0, 15 do
            local from
            for x = 0, 16 do
              local on = x < 16 and filled(X + x, Z + r)
              if on and not from then from = x elseif not on and from then part(from, x, r, r + 1) from = nil end
            end
          end
        end
        -- Its sides, in the colour at the edge
        for r = 0, lift - 1 do for x = 0, 15 do
          if filled(X + x, Z + r) then
            for _, d in ipairs({-1, 1}) do
              if not filled(X + x + d, Z + r) then
                local at, u, v, z = X + x + (d + 1) / 2, x + .5, r + .5, Z + r + high
                local n, m = d < 0 and z or z + 1, d < 0 and z + 1 or z
                piece(mid, {at, y0 + high, n, u, v}, {at, y0 + high, m, u, v}, {at, y0, m, u, v}, {at, y0, n, u, v})
              end
            end
          end
        end end
      end
    end end
  end

  -- Cut corners: the wall's picture goes across them, and the floor in front ends on a slant
  if corners then
    local right = l.width * 16
    local line = corners.line
    for _, f in ipairs(faces) do
      if f[6].tile then
        local lx, hx, ly, hy, lz, hz = 1e9, -1e9, 1e9, -1e9, 1e9, -1e9
        for n = 2, 5 do
          local q = f[n]
          if q then lx, hx, ly, hy, lz, hz = min(lx, q[1]), max(hx, q[1]), min(ly, q[2]), max(hy, q[2]), min(lz, q[3]), max(hz, q[3]) end
        end
        local west, east = lx > -1 and hx < 17, lx > right - 17 and hx < right + 1
        if hy - ly > 1 and abs(lz - line) < 1.5 and abs(hz - line) < 1.5 and (west and corners[1] or east and corners[2]) then
          for n = 2, 5 do
            local q = f[n]
            if q then
              local moved = {unpack(q)}
              moved[3] = q[3] + (west and 16 - q[1] or q[1] - (right - 16))
              f[n] = moved
            end
          end
        elseif hy - ly < .5 and hy < 1 and f[5] and lz > l.height * 16 - 17 and (west and corners[3] or east and corners[4]) then
          -- The corner of the block that is outside the room goes
          local kept = {}
          for n = 2, 5 do
            local q = f[n]
            if not (q[3] > l.height * 16 - 1 and (west and q[1] < 1 or east and q[1] > right - 1)) then kept[#kept + 1] = q end
          end
          if #kept == 3 then f[2], f[3], f[4], f[5] = kept[1], kept[2], kept[3], nil end
        end
      end
    end
  end

  -- What's left of a face where `inside` isn't negative
  local function cut(poly, inside)
    local out = {}
    for n, a in ipairs(poly) do
      local b = poly[n % #poly + 1]
      local p, q = inside(a), inside(b)
      if p >= 0 then out[#out + 1] = a end
      if p >= 0 and q < 0 or p < 0 and q >= 0 then
        local t, v = p / (p - q), {}
        for k = 1, #a do v[k] = type(a[k]) == 'number' and a[k] + (b[k] - a[k]) * t or a[k] end
        out[#out + 1] = v
      end
    end
    return out
  end
  -- The low walls are the highest thing in these squares, a block and a quarter up. The voxel mod puts the end of a room's wall, two blocks high,
  -- beside one that runs up to the square's east edge, and two raised pieces of floor at the sides of square 04.
  if id:find('^EM_BATTLE_PYRAMID_SQUARE') then
    local kept = {}
    for _, f in ipairs(faces) do
      if max(f[2][2], f[3][2], f[4][2], (f[5] or f[4])[2]) < 20.1 then kept[#kept + 1] = f end
    end
    for n = 1, #faces do faces[n] = kept[n] end
    -- A low wall in the last row, or in the first or last column, ends at the next square, and has a front and sides there
    for z = 0, 7 do for x = 0, 7 do
      local c = cellAt(x, z)
      if c and c.mid >= 0x260 and c.mid <= 0x274 then
        local L, R, N, S = x * 16, x * 16 + 16, z * 16, z * 16 + 16
        if z == 7 then piece(0x274, {L, 20, S, 0, 12}, {R, 20, S, 16, 12}, {R, 16, S, 16, 16}, {L, 16, S, 0, 16}) end
        if x == 0 then piece(0x274, {L, 20, N, 0, 12}, {L, 20, S, 16, 12}, {L, 16, S, 16, 16}, {L, 16, N, 0, 16}) end
        if x == 7 then piece(0x274, {R, 20, S, 0, 12}, {R, 20, N, 16, 12}, {R, 16, N, 16, 16}, {R, 16, S, 0, 16}) end
      end
    end end
  end
  -- In these rooms the picture is black beside the walls, in quarters of a block. Nothing is built for those, so that they're like everything
  -- round the room.
  if BLACK[id] then
    local quarters, kept = {}, {}
    local function black(tile)
      local at = tile[1] .. tile[2]
      if quarters[at] == nil then
        local ts = H.Tiles.get(tile[1])
        local slot, own, any = Art.tile(ts, tile[2]), {}, false
        for q = 0, slot and 3 or -1 do
          own[q] = true
          for n = 0, 63 do
            if Art.pixel(ts, slot, q % 2 * 8 + n % 8, floor(q / 2) * 8 + floor(n / 8)) % 16777216 > 0 then own[q] = false break end
          end
          any = any or own[q]
        end
        quarters[at] = any and own
      end
      return quarters[at]
    end
    for _, f in ipairs(faces) do
      local where = f[6]
      local tile = where and where.tile
      local own = tile and tile[1]:sub(1, 10) == 'building__' and black(tile)
      if not own then
        kept[#kept + 1] = f
      else
        local a, b, c, d = f[2], f[3], f[4], f[5] or f[4]
        local function across(p) return (p[4] * where.cols - where.cu) * 16 end
        local function down(p) return (p[5] * where.rows - where.cv) * 16 end
        local function near(m, n) return abs(m - n) < .01 end
        -- Which of the picture's directions goes from the first corner to the second, and which on from there
        local first, second = across, down
        if not near(down(a), down(b)) then first, second = down, across end
        local function cuts(from, to)
          return (from < 7.99 and to > 8.01 or from > 8.01 and to < 7.99) and {0, (8 - from) / (to - from), 1} or {0, 1}
        end
        local square = f[5] and near(second(a), second(b)) and near(second(c), second(d)) and near(first(a), first(d)) and near(first(b), first(c))
        local S, T = square and cuts(first(a), first(b)) or {0, 1}, square and cuts(second(a), second(d)) or {0, 1}
        local function corner(m, n)
          local q = {}
          for k = 1, 5 do
            local one, two = a[k] + (b[k] - a[k]) * m, d[k] + (c[k] - d[k]) * m
            q[k] = one + (two - one) * n
          end
          q[6] = a[6]
          return q
        end
        for m = 1, #S - 1 do for n = 1, #T - 1 do
          local part = {}
          for k, v in pairs(f) do part[k] = v end
          if #S + #T > 4 then part[2], part[3], part[4], part[5] = corner(S[m], T[n]), corner(S[m + 1], T[n]), corner(S[m + 1], T[n + 1]), corner(S[m], T[n + 1]) end
          local u, v = 0, 0
          for k = 2, f[5] and 5 or 4 do u, v = u + across(part[k]), v + down(part[k]) end
          local count = f[5] and 4 or 3
          if not own[(u / count >= 8 and 1 or 0) + (v / count >= 8 and 2 or 0)] then kept[#kept + 1] = part end
        end end
      end
    end
    for n = 1, max(#faces, #kept) do faces[n] = kept[n] end
  end
  -- The voxel mod's side walls beside the way into Mauville's Gym stand in the dark, away from the border
  if id == 'EM_MAUVILLE_CITY_GYM' then
    local kept = {}
    for _, f in ipairs(faces) do
      local x, z = (f[2][1] + f[4][1]) / 2, (f[2][3] + f[4][3]) / 2
      if f[6] and f[6].tile or z < 284 or x < 4 or x > 156 or x > 20 and x < 140 then kept[#kept + 1] = f end
    end
    for n = 1, #faces do faces[n] = kept[n] end
  end
  -- The back wall of the Hall of Fame bends forward at both ends. The voxel mod breaks those ends into pieces, and puts
  -- a plain room round it all. A hack can have a room of its own by this name.
  if id == 'EM_EVER_GRANDE_CITY_HALL_OF_FAME' and l.width == 15 and l.height == 17 and l.pair == 'building__cable_club'
    and l:midAt(0, 0) == 0x2CC then
    local kept = {}
    for _, f in ipairs(faces) do
      local x, z = (f[2][1] + f[4][1]) / 2, (f[2][3] + f[4][3]) / 2
      local ends = (x < 32.1 or x > 207.9) and (z < 49 or z > 240)
      local shell = not (f[6] and f[6].tile) and (x < 2 or x > 238 or z < 2 or z > 253)
      if not (ends or shell or z > 256 and (x > 80 and x < 96 or x > 144 and x < 160)) then kept[#kept + 1] = f end
    end
    for n = 1, #faces do faces[n] = kept[n] end
    for _, side in ipairs({
      {{{0x2CC, 0x2CD}, {0x2D4, 0x2D5}, {0x2DC, 0x2DD}, {0x2EC, 0x2ED}}, 0x2FF, 0x2E0, 0x2E9},
      {{{0x2CF, 0x2CE}, {0x2D7, 0x2D6}, {0x2DF, 0x2DE}, {0x2EF, 0x2EE}}, 0x2F7, 0x2E3, 0x2F0, right = true},
    }) do
      local right, mids = side.right, side[1]
      -- The corners are given for the left end, as places in the room's picture
      local function put(mid, cu, cv, ...)
        local q = {...}
        for n, c in ipairs(q) do q[n] = {right and 240 - c[1] or c[1], c[2], c[3], right and 16 - (c[4] - cu) or c[4] - cu, c[5] - cv} end
        if right then piece(mid, q[2], q[1], q[4], q[3]) else piece(mid, q[1], q[2], q[3], q[4]) end
      end
      -- How much further down the wall is in the picture, and so how much further forward it stands
      local function bend(x) return max(0, 24 - x) / 2 end
      for _, part in ipairs({{8, 16}, {16, 24}, {24, 32}}) do
        local L, R = part[1], part[2]
        local cell = L < 16 and 1 or 2
        local function at(x, v) return {x, 32 + bend(x) - v, 32 + bend(x), x, v} end
        local cu = cell * 16 - 16
        put(mids[1][cell], cu, 0, at(L, bend(L)), at(R, bend(R)), at(R, 16), at(L, 16))
        put(mids[2][cell], cu, 16, at(L, 16), at(R, 16), at(R, 32), at(L, 32))
        if L < 24 then put(mids[3][cell], cu, 32, at(L, 32), at(R, 32), at(R, 32 + max(bend(R), .01)), at(L, 32 + bend(L))) end
        put(mids[1][2], 16, 0, {L, 32, 28 + bend(L), 28, 1}, {R, 32, 28 + bend(R), 28, 1}, {R, 32, 32 + bend(R), 28, 1}, {L, 32, 32 + bend(L), 28, 1})
        put(mids[3][cell], cu, 32, {L, 0, 32 + bend(L), L, 32 + bend(L)}, {R, 0, 32 + bend(R), R, 32 + bend(R)}, {R, 0, 48, R, 48}, {L, 0, 48, L, 48})
        -- The floor ends slanted at the front too
        local function out(x) return min(256, 248 + (x - 8) / 2) end
        put(mids[4][cell], cu, 240, {L, 0, 240, L, 240}, {R, 0, 240, R, 240}, {R, 0, out(R), R, out(R)}, {L, 0, out(L), L, out(L)})
      end
      -- The floor's picture under the big screen: the line down from the wall, the screen's own edge, and the line that
      -- goes on behind the stand. Each strip reaches a little over the floor in front of it.
      local function strip(mid, cu, cv, x0, z0, x1, z1)
        local far, near, l, r = z0 + .1, z1 - .1, x0 + .1, x1 - .1
        put(mid, cu, cv, {x0, .05, z0, l, far}, {x1, .05, z0, r, far}, {x1, .05, z1 + .2, r, near}, {x0, .05, z1 + .2, l, near})
      end
      strip(side[3], 80, 32, 80, 32, 85, 48)
      strip(side[4], 96, 48, 96, 48, 112, 56)
      -- The first half of this block's picture has nothing of the stand
      for x = 96, 112, 8 do strip(side[4], x, 48, x, 56, x + 8, 60) end
      if not right then strip(0x2EA, 112, 48, 112, 48, 128, 56) end
      put(side[2], 80, 256, {80, 0, 256, 80, 256}, {96, 0, 256, 96, 256}, {96, 0, 264, 96, 264}, {80, 0, 256.01, 80, 256.01})
    end
  end
  -- On Trainer Hill's floors a white wall runs from the back to the front on both sides of the black part. The voxel mod ends it a block too
  -- early, with floor in the gap and inside the wall.
  if id:find('^EM_TRAINER_HILL_%dF$') then
    local kept = {}
    for _, f in ipairs(faces) do
      local a, c = f[2], f[4]
      local x, z = floor((a[1] + c[1]) / 32), floor((a[3] + c[3]) / 32)
      local inside = max(a[2], f[3][2], c[2]) < .1 and (x >= 4 and x <= 10 and z >= 0 and z < 4 or z == 4 and (x == 4 or x == 5 or x == 9 or x == 10))
      if not inside then kept[#kept + 1] = f end
    end
    for n = 1, #faces do faces[n] = kept[n] end
    for _, L in ipairs({64, 168}) do
      local R = L + 8
      for _, part in ipairs({{48, 64}, {64, 76}}) do
        local N, S = part[1], part[2]
        local long = S - N
        piece(0x328, {L, 32, N, 8, 0}, {R, 32, N, 16, 0}, {R, 32, S, 16, long}, {L, 32, S, 8, long})
        for n, mid in ipairs({0x321, 0x329}) do
          local top = 48 - n * 16
          piece(mid, {L, top, N, 0, 0}, {L, top, S, long, 0}, {L, top - 16, S, long, 16}, {L, top - 16, N, 0, 16})
          piece(mid, {R, top, S, 0, 0}, {R, top, N, long, 0}, {R, top - 16, N, long, 16}, {R, top - 16, S, 0, 16})
        end
      end
    end
  end
  -- The voxel mod stands two posts beside the short passages between these cabins, where the picture has nothing
  if id:find('^EM_ABANDONED_SHIP_ROOMS') then
    local kept = {}
    for _, f in ipairs(faces) do
      local cx, cz = floor((f[2][1] + f[4][1]) / 32), floor((f[2][3] + f[4][3]) / 32)
      local post = false
      if not (f[6] and f[6].tile) then
        for z = cz - 1, cz + 1 do for x = cx - 1, cx + 1 do
          local c, l, r = cellAt(x, z), cellAt(x - 1, z), cellAt(x + 1, z)
          if c and c.mid ~= 0x201 and (not l or l.mid == 0x201) and (not r or r.mid == 0x201) then post = true end
        end end
      end
      if not post then kept[#kept + 1] = f end
    end
    for n = 1, #faces do faces[n] = kept[n] end
  end
  -- The rock along this hideout's front is as high as the floor behind it. The voxel mod piles it up in uneven blocks.
  if id == 'EM_AQUA_HIDEOUT_1F' then
    local kept, high = {}, {}
    local function front(x, z) return (z == 28 or z == 29) and (x > 1 and x < 10 or x > 16 and x < 26) end
    for _, f in ipairs(faces) do
      local x, z = floor((f[2][1] + f[4][1]) / 32), floor((f[2][3] + f[4][3]) / 32)
      if z == 27 then high[x] = max(high[x] or 0, f[2][2]) end
      local bare = x > 9 and x < 17 and z > 27 and f[6] and f[6].tile and f[6].tile[2] == 0x228
      if not front(x, z) and not bare then kept[#kept + 1] = f end
    end
    for n = 1, #faces do faces[n] = kept[n] end
    for x = 10, 16 do piece(0x06C, {x * 16, 0, 464, 0, 0}, {x * 16 + 16, 0, 464, 16, 0}, {x * 16 + 16, 0, 480, 16, 16}, {x * 16, 0, 480, 0, 16}) end
    for x = 2, 25 do if front(x, 28) then
      local h, L, R = floor((high[x] or 0) / 16 + .5) * 16, x * 16, x * 16 + 16
      for z = 28, 29 do
        local N, S = z * 16, z * 16 + 16
        piece(z == 28 and 0x071 or 0x06C, {L, h, N, 0, 0}, {R, h, N, 16, 0}, {R, h, S, 16, 16}, {L, h, S, 0, 16})
        for side = -1, 1, 2 do
          local low = front(x + side, z) and floor((high[x + side] or 0) / 16 + .5) * 16 or h
          local at = side < 0 and L or R
          if low < h then piece(0x079, {at, h, side < 0 and N or S, 0, 0}, {at, h, side < 0 and S or N, 16, 0}, {at, low, side < 0 and S or N, 16, 16}, {at, low, side < 0 and N or S, 0, 16}) end
        end
      end
      if h > 0 then piece(0x079, {L, h, 480, 0, 0}, {R, h, 480, 16, 0}, {R, 0, 480, 16, 16}, {L, 0, 480, 0, 16}) end
    end end
  end
  -- The passage at the back of this room starts in the middle of its first block and ends in the middle of its last. Its walls end where the
  -- back wall stands.
  if id == 'EM_TRAINER_HILL_ENTRANCE' then
    local kept = {}
    for _, f in ipairs(faces) do
      local poly, far, high = {f[2], f[3], f[4], f[5]}, -1e9, -1e9
      for _, q in ipairs(poly) do far, high = max(far, q[3]), max(high, q[2]) end
      if far < 7 * 16 + 1 then
        poly = cut(poly, function(q) return q[1] - 6.5 * 16 end)
        poly = cut(poly, function(q) return 12.5 * 16 - q[1] end)
        if high > 1 then poly = cut(poly, function(q) return q[3] - 31.8 end) end
        for n = 3, #poly do kept[#kept + 1] = {f[1], poly[1], poly[n - 1], poly[n], nil, f[6]} end
      else
        kept[#kept + 1] = f
      end
    end
    for n = 1, max(#faces, #kept) do faces[n] = kept[n] end
  end
  -- What's black past a slanted corner goes: at the back the wall behind fills the corner, and at the front the floor ends there
  local slant = SLANTED[id]
  if slant then
    local walls = WALLS[id] or {{0, l.width - 1, 2, 2}}
    local x0, x1 = walls[1][1] * 16 + slant[1], (walls[#walls][2] + 1) * 16 - slant[1]
    local z1 = (id == 'EM_EVER_GRANDE_CITY_CHAMPIONS_ROOM' and l.height or l.height - 1) * 16
    local top = walls[1][4] * 16 - (walls.clip or 0)
    local kept = {}
    for _, f in ipairs(faces) do
      local poly, low, high = {f[2], f[3], f[4], f[5]}, 1e9, -1e9
      for _, q in ipairs(poly) do low, high = min(low, q[2]), max(high, q[2]) end
      if f[6].tile and (high - low > .5 or high < 1 or low > top - 1) then
        local flat = high < 1
        for _, across in ipairs({function(q) return q[1] - x0 end, function(q) return x1 - q[1] end}) do
          poly = cut(poly, function(q) return across(q) end)
          poly = cut(poly, function(q) return (flat and z1 - q[3] or top - q[2]) + across(q) * slant[3] - slant[2] end)
        end
        for n = 3, #poly do kept[#kept + 1] = {f[1], poly[1], poly[n - 1], poly[n], nil, f[6]} end
      else
        kept[#kept + 1] = f
      end
    end
    for n = 1, max(#faces, #kept) do faces[n] = kept[n] end
  end

  -- Papermon's plants, in Emerald's colours
  local function stamp(pair, rows)
    local first
    for j, row in ipairs(rows) do for i, mid in ipairs(row) do
      local s = slot(pair, mid, 0)
      first = first or s
    end end
    return first
  end
  local plants = {}
  local trees = 0
  for _, batch in ipairs(cache.treeInstances or EMPTY) do
    for _, p in ipairs(batch.offsets.v) do plants[#plants + 1] = {'tree', p[1] / 16, p[2] / 16, p[3] / 16} trees = trees + 1 end
  end
  for name, at in pairs(placed) do
    for _, pine in ipairs(outdoor and voxel.mapOf(name).pines or EMPTY) do
      local x, z = pine[1] + at.x, pine[2] + at.y
      if x >= x0 and x < x1 and z >= z0 and z < z1 then
        plants[#plants + 1] = {'tree', x + 1, ground(x * 16 + 16, z * 16 + 24), z + 1.5, ash = pine[3]}
        trees = trees + 1
      end
    end
  end
  -- A Wailmer's back just shows above the water, and the rest of it lies dark below
  for name, at in pairs(outdoor and placed or EMPTY) do
    for _, w in ipairs(voxel.mapOf(name).wailmer) do
      local X, Z = (w[1] + at.x) * 16, (w[2] + at.y) * 16
      if X >= x0 * 16 and X < x1 * 16 and Z >= z0 * 16 and Z < z1 * 16 then
        local function up(i, k)
          local e = ((i - 16.5) / 10) ^ 2 + ((k - 14) / 7) ^ 2
          return .8 + 5 * math.sqrt(max(0, 1 - e))
        end
        for k = 7, 25 do for i = 3, 29 do
          if ((i - 16) / 13.5) ^ 2 + ((k - 15.5) / 9) ^ 2 < 1 then
            local mid = (k < 16 and w[3] or 0x2A0) + (i < 16 and 0 or 1)
            local u, v = i % 16, k % 16
            piece(mid, {X + i, up(i, k), Z + k, u, v}, {X + i + 1, up(i + 1, k), Z + k, u + 1, v}, {X + i + 1, up(i + 1, k + 1), Z + k + 1, u + 1, v + 1},
              {X + i, up(i, k + 1), Z + k + 1, u, v + 1}, nil, 'general__lilycove')
          end
        end end
      end
    end
  end
  local mouths = {}
  for name, at in pairs(placed) do
    for _, mouth in ipairs(voxel.mapOf(name).mouths) do
      local x, z = mouth[1] + at.x, mouth[2] + at.y
      -- Only where the voxel mod has a wall now
      if x >= x0 and x <= x1 and z >= z0 and z <= z1 and cellAt(x, z) and cellAt(x, z).mid ~= mouth[4] then
        local y = ground(x * 16 + 8, z * 16 + 20)
        mouths[#mouths + 1], entered[key(x, z)] = {x = x, z = z, y = y, mid = mouth[3]}, y
      end
    end
  end
  table.sort(mouths, function(a, b) if a.z ~= b.z then return a.z < b.z end return a.x < b.x end)
  for _, s in ipairs(mouths) do s.wall = slot((cellAt(s.x, s.z) or l).pair, s.mid, 0) end
  for name, at in pairs(outdoor and placed or EMPTY) do
    for _, big in ipairs(voxel.mapOf(name).big) do
      local x, z = big[1] + at.x, big[2] + at.y
      if x >= x0 and x < x1 and z >= z0 and z < z1 then
        plants[#plants + 1] = {'tree', x, ground(x * 16, z * 16 + 8), z + .8, big = true}
        trees = trees + 1
      end
    end
  end
  -- One tree for every two by two cells of a wood, on a grid that runs on from map to map
  for z = z0, z1 do for x = x0, x1 do
    if (x + g.originX) % 2 == 0 and (z + g.originZ) % 2 == 0 then
      local n = 0
      for j = 0, 1 do for i = 0, 1 do if woods[key(x + i, z + j)] then n = n + 1 end end end
      if n >= 2 then plants[#plants + 1] = {'tree', x + 1, ground(x * 16 + 16, z * 16 + 16), z + 1.4} trees = trees + 1 end
    end
  end end
  -- In the same order each time
  table.sort(plants, function(a, b)
    if a[4] ~= b[4] then return a[4] < b[4] end
    if a[2] ~= b[2] then return a[2] < b[2] end
    return a[3] < b[3]
  end)
  for z = z0, z1 do for x = x0, x1 do
    local c = g:at(x, z)
    -- Tall grass, long grass and grass with ash on it
    if c and (c.beh == 0x02 or c.beh == 0x03 or c.beh == 0x24) and c.pair:sub(1, 9) == 'general__' then plants[#plants + 1] = {'grass', x, ground(x * 16 + 8, z * 16 + 8), z, c}
    elseif bare[key(x, z)] then
      local what = bare[key(x, z)]
      if what == 'bush' then plants[#plants + 1] = {'bush', x, ground(x * 16 + 8, z * 16 + 8), z, c}
      else plants[#plants + 1] = {'grass', x, ground(x * 16 + 8, z * 16 + 8), z, {pair = what.pair, mid = what.mid}} end
    elseif c and c.kind == 'flowers' then plants[#plants + 1] = {'flower', x, ground(x * 16 + 8, z * 16 + 8), z, c} end
  end end
  local chairs = {}
  if CHAIRS[l.pair] then
    for z = 0, l.height - 1 do for x = 0, l.width - 1 do
      for _, side in ipairs({'left', 'right', 'back'}) do
        for _, mid in ipairs(CHAIRS[l.pair][side] or EMPTY) do
          if l:midAt(x, z) == mid then chairs[#chairs + 1] = {x, z, side, slot(l.pair, mid, 0)} end
        end
      end
    end end
  end
  -- The leafy plants. Which pixels are the plant's is read once, off the one on the Pokémon Centers' plain floor; the rest of its
  -- picture is painted over in the nearest colour of the plant's.
  local pots, palms = {}, {}
  for _, mids in ipairs(WALL_PALMS[l.pair] or EMPTY) do palms[#palms + 1] = {mids, 10, 6} end
  for _, recipe in ipairs(voxel.V.require('Gen3PixelFurniture').recipes) do
    if isPalm(recipe.name) and #recipe.rows == 2 and l.pair:match('__(.+)$') == recipe.secondary then
      palms[#palms + 1] = {{recipe.rows[1][1], recipe.rows[2][1]}, 2, 9}
    end
  end
  for _, kind in ipairs(palms) do
    local mids, picture = kind[1], nil
    for z = 0, l.height - #mids do for x = 0, l.width - 1 do
      local here = true
      for k = 1, #mids do here = here and l:midAt(x, z + k - 1) == mids[k] end
      if here then
        if not picture then
          if not P.palm then
            local center, behind = H.Tiles.get('building__pokemon_center'), {}
            for _, mid in ipairs({0x202, 0x206, 0x22F}) do
              local t = Art.tile(center, mid)
              for j = 0, 15 do for i = 0, 15 do behind[Art.pixel(center, t, i, j)] = true end end
            end
            P.palm = {}
            for j = 0, 29 do
              local row = 2 + j
              local t = Art.tile(center, row < 16 and 0x25E or 0x266)
              for i = 0, 15 do P.palm[j * 16 + i] = not behind[Art.pixel(center, t, i, row % 16)] end
            end
          end
          local ts, data, ink = H.Tiles.get(l.pair), love.image.newImageData(16, 32), nil
          for j = 0, 31 do
            local row = min(kind[2] + j, #mids * 16 - 1)
            local t = Art.tile(ts, mids[floor(row / 16) + 1])
            local function own(i, bright)
              if i < 0 or i > 15 or not P.palm[j * 16 + i] then return end
              local v = Art.pixel(ts, t, i, row % 16)
              if not bright or floor(v / 65536) + floor(v / 256) % 256 + v % 256 >= 330 then return v end
            end
            for i = 0, 15 do
              -- Around the plant goes the nearest colour that isn't its outline's
              local here = own(i)
              for d = 1, here and 0 or 15 do
                here = own(i - d, true) or own(i + d, true)
                if here then break end
              end
              ink = here or ink or 0x9CC54A
              data:setPixel(i, j, floor(ink / 65536) % 256 / 255, floor(ink / 256) % 256 / 255, ink % 256 / 255, 1)
            end
          end
          picture = {data = data, w = 16, h = 32}
          list[#list + 1] = picture
        end
        pots[#pots + 1] = {x, z + #mids - 1, kind[3], picture}
      end
    end end
  end
  -- The sky below Navel Rock's top is the map's border too, one plain blue
  if id == 'EM_NAVEL_ROCK_TOP' then
    local ts = H.Tiles.get(l.pair)
    local cu, cv = 0x33C % ts.cols, floor(0x33C / ts.cols)
    local where, u, v = {tile = {l.pair, 0x33C, 0}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows}, (cu + .5) / ts.cols, (cv + .5) / ts.rows
    local function sky(left, back, right, front)
      for z = back, front - 1, 4 do for x = left, right - 1, 4 do
        local X, Z = min(x + 4, right) * 16, min(z + 4, front) * 16
        face(nil, {x * 16, 0, z * 16, u, v}, {x * 16, 0, Z, u, v}, {X, 0, Z, u, v}, {X, 0, z * 16, u, v}, where)
      end end
    end
    sky(x0, z0, x1 + 1, 0)
    sky(x0, 0, 0, l.height)
    sky(l.width, 0, x1 + 1, l.height)
  end
  -- Sides that the voxel mod leaves out
  if outdoor and l.pair:sub(1, 9) == 'general__' and id ~= 'EM_NAVEL_ROCK_TOP' or CLIFF[l.pair] then
    local sides, where = {}, {}
    Made.sides(faces, function(x, z, u, v)
      if ledges and (ledges.kinds[g.key(x, z)] or ledges.kinds[g.key(u, v)]) then return true end
      local high, low = cellAt(x, z), cellAt(u, v)
      -- A waterfall has its own
      if not high or not low or high.bldModel or high.civic or high.behavior == 0x13 then return true end
      -- And a cave's way out is dark
      if low.mid == 0x2FE and low.pair == 'general__cave' then return true end
      if flown[key(x, z)] or flown[key(u, v)] or domes[key(x, z)] or domes[key(u, v)] or domes[key(2 * x - u, 2 * z - v)] then return true end
      -- A fence's foot is ground too, on top of a cliff, and so is the sea's own cliff
      local kind = high.shape and high.shape.kind
      return not (GROUND[kind] or kind == 'extrude' and low.shape and low.shape.kind == 'cliff' or kind == 'rock' and (high.mid == 0x17A or high.mid == 0x17C))
    end, function(...) sides[#sides + 1] = {...} end)
    table.sort(sides, function(a, b) for n = 1, 4 do if a[n] ~= b[n] then return a[n] < b[n] end end return a[5] < b[5] end)
    for _, s in ipairs(sides) do
      local x, z, way, top, low = unpack(s, 1, 5)
      local high, below = cellAt(s[6], s[7]), cellAt(s[8], s[9])
      -- Mossdeep has a few brown blocks of its own
      local function own(c) return c.mid >= 0x200 and not (c.pair == 'general__mossdeep' and c.mid >= 0x33B and c.mid <= 0x33E) and c.shape and c.shape.kind ~= 'water' end
      local pair = high.pair
      local rock = CLIFF[pair] and (not outdoor or own(high) or own(below)) and CLIFF[pair] or 0x079
      -- Seafloor Cavern has blue-grey rock in the caves' tileset
      if pair == 'general__cave' and (SEAFLOOR(high.mid) or SEAFLOOR(below.mid)) then rock = 0x2F9 end
      local ts = H.Tiles.get(pair)
      local cu, cv = rock % ts.cols, floor(rock / ts.cols)
      where[pair .. rock] = where[pair .. rock] or {tile = {pair, rock, 0}, cu = cu, cv = cv, cols = ts.cols, rows = ts.rows}
      local from = (way == 'south' and x or z) % 16
      while top - low > .01 do
        local step = min(16, top - low)
        local function corner(along, y, v)
          return {way == 'south' and x + along or x, y, way == 'south' and z or z + along, (cu + (from + along) / 16) / ts.cols, (cv + v / 16) / ts.rows, P.ROUND}
        end
        local a, b, c, d = corner(0, top, 0), corner(4, top, 0), corner(4, top - step, step), corner(0, top - step, step)
        if way == 'east' then a, b, c, d = b, a, d, c end
        face(0, a, d, c, b, where[pair .. rock])
        top = top - step
      end
    end
  end
  P.debug = {trees = trees, plants = #plants, faces = #faces, pictures = #list}

  -- Everything asked for its picture: lay the sheet out, then make the triangles
  -- The three rows of Emerald's round tree. Its leaves start 7 pixels further down their picture than FireRed's.
  local treeRows, treeDown = {{0x1CE, 0x1CF}, {0x1D6, 0x1D7}, {0x1E6, 0x1E7}}, 7 / 16
  local pair = l.pair
  local general
  for p in pairs(g.sources) do if p:sub(1, 9) == 'general__' then general = (not general or p < general) and p or general end end
  while count % WIDE ~= 0 do count = count + 1 end
  local treeV
  if general then
    treeV = floor(count / WIDE)
    for j, row in ipairs(treeRows) do for i, mid in ipairs(row) do
      order[#order + 1] = {pair = general, mid = mid, mode = 0, u = i - 1, v = treeV + j - 1}
    end end
    count = count + WIDE * 4
  end
  -- Jagged Pass's trees under ash have the same picture in other colours
  local ashV
  for _, p in ipairs(plants) do if p.ash then ashV = true break end end
  if ashV then
    ashV = floor(count / WIDE)
    for j, mid in ipairs({0x2D0, 0x2C0, 0x2C8}) do for i = 0, 1 do
      order[#order + 1] = {pair = 'general__lavaridge', mid = mid + i, mode = 0, u = i, v = ashV + j - 1}
    end end
    count = count + WIDE * 4
  end
  local used = {}
  for _, f in ipairs(faces) do
    local t = f[6].tile
    if t then f[6].at = slot(t[1], t[2], t[3] == 'water' and 0 or t[3]) end
  end
  for _, p in ipairs(plants) do if p[5] then p[6] = slot(p[5].pair, p[5].mid, 0) end end
  local rows = math.ceil(count / WIDE)
  local y, x, tall = rows * 16, 0, 0
  table.sort(list, function(a, b) return a.h > b.h end)
  for _, p in ipairs(list) do
    if x + p.w > WIDE * 16 then y, x, tall = y + tall, 0, 0 end
    p.x, p.y = x, y
    x, tall = x + p.w, max(tall, p.h)
  end
  g.texture = love.graphics.newCanvas(max(WIDE * 16, 16), math.ceil((y + tall) / 16) * 16)
  g.sheet, g.pictures = order, list

  local m = Mesh.new(g.texture, 0, 0)
  m.solids = nil
  -- Whether the part of a block a face shows is mostly the ground's grass, which is bluer than any plant
  local function meadow(w, pts)
    local pair, mid = w.tile[1], w.tile[2]
    if pair:sub(1, 9) ~= 'general__' then return false end
    local ts = H.Tiles.get(pair)
    local lu, lv, hu, hv = 16, 16, 0, 0
    for _, p in ipairs(pts) do
      local u, v = (p[4] * w.cols - w.cu) * 16, (p[5] * w.rows - w.cv) * 16
      lu, lv, hu, hv = min(lu, u), min(lv, v), max(hu, u), max(hv, v)
    end
    lu, lv, hu, hv = max(0, min(15, floor(lu + .1))), max(0, min(15, floor(lv + .1))), max(0, min(15, math.ceil(hu - .1) - 1)), max(0, min(15, math.ceil(hv - .1) - 1))
    local t, green, all = Art.tile(ts, mid), 0, 0
    if not t then return false end
    for j = lv, max(lv, hv) do for i = lu, max(lu, hu) do
      local c = Art.pixel(ts, t, i, j)
      local red, gr, b = floor(c / 65536) % 256, floor(c / 256) % 256, c % 256
      all = all + 1
      if gr > red + 30 and gr > b + 5 and b > red + 15 then green = green + 1 end
    end end
    return green > all / 2
  end
  local function emit(f)
    local kind, a, b, c, d, w = unpack(f, 1, 6)
    local pts = {a, b, c, d}
    local function pos(p) return {p[1] / 16, p[2] / 16, p[3] / 16} end
    local function uv(p)
      if w.at then return w.at.u + p[4] * w.cols - w.cu, w.at.v + p[5] * w.rows - w.cv end
      return (w.picture.x + p[4] * w.picture.w) / 16, (w.picture.y + p[5] * w.picture.h) / 16
    end
    local A, Bp, C = pos(a), pos(b), pos(c)
    local ex, ey, ez = Bp[1] - A[1], Bp[2] - A[2], Bp[3] - A[3]
    local fx, fy, fz = C[1] - A[1], C[2] - A[2], C[3] - A[3]
    local ny = fz * ex - fx * ez
    local nx, nz = fy * ez - fz * ey, fx * ey - fy * ex
    local len = math.sqrt(nx * nx + ny * ny + nz * nz)
    if len < 1e-9 then return end
    local up = abs(ny) / len
    -- The voxel mod draws both sides of a face; Papermon lights the side it faces. The mod's own shade tells a north wall,
    -- which Papermon's camera never sees, and a model's two side walls apart. The tiles' faces are wound outwards already.
    local side, shade = up <= .3 and abs(nx) > abs(nz), a[6] or 1
    if up <= .3 and not side and shade < .7 and (w.picture or nz < 0) then return end
    local flip
    if shade == P.ROUND then flip = false
    elseif up > .3 then flip = ny < 0
    elseif not side then flip = nz < 0
    elseif w.picture then flip = (nx > 0) ~= (shade == w.east)
    else flip = false end
    -- Grass that slopes up to a ledge or a bank is ground too: only ground has Papermon's colours for grass
    local light, tint = 1, nil
    if kind == nil then
      local green = up <= .95 and outdoor and w.at and (up > .3 or ledges.blocks[w.tile[1] .. w.tile[2]]) and meadow(w, pts)
      kind = (up > .95 or green and up > .6) and 5 or 0
      -- The ground casts no shadow, and a steep side has to: it gets the colour alone, as the shader makes it for the ground
      if green and kind == 0 then light, tint = 1.19, 0xFFC9A8 end
    end
    local region
    if w.at then region = {w.at.u, w.at.v, w.at.u + 1, w.at.v + 1}
    else
      local lu, lv, hu, hv = 1e9, 1e9, -1e9, -1e9
      for _, p in ipairs(pts) do local u, v = uv(p) lu, lv, hu, hv = min(lu, u), min(lv, v), max(hu, u), max(hv, v) end
      region = {lu, lv, hu, hv}
    end
    -- A block's upper picture lies in the same place as its lower one: it goes a hair in front, or only the lower would show
    local over = w.tile and w.tile[3] == 2 and (flip and -.004 or .004) / len or 0
    local function lifted(p) local q = pos(p) return {q[1] + nx * over, q[2] + ny * over, q[3] + nz * over} end
    local function tri(p, q, r)
      if flip then q, r = r, q end
      local u1, v1 = uv(p) local u2, v2 = uv(q) local u3, v3 = uv(r)
      m:tri(lifted(p), lifted(q), lifted(r), u1, v1, u2, v2, u3, v3, light, tint, kind, region)
    end
    local V, I = m.vertices, m.indices
    local first = #V
    tri(a, b, c)
    if not d then return end
    tri(a, c, d)
    -- The two triangles of a quad share their long edge
    if #V == first + 6 then
      local n, k = #I, flip and {1, 4, 2} or {1, 3, 4}
      V[first + 4] = flip and V[first + 5] or V[first + 6]
      V[first + 5], V[first + 6] = nil, nil
      I[n - 2], I[n - 1], I[n] = first + k[1], first + k[2], first + k[3]
    end
  end
  -- South of a cave's last row there's nothing, so from below one sees under the rock there: the back of a wall round an exit hangs in the
  -- dark. Whether a triangle in the last three rows shows only that way: the rock south of it hides all its corners from above, and the line from
  -- at least one to the camera passes below the edge. A side wall leans over its own rock, so there has to be rock south of both its sides.
  -- How fast that line rises in the middle of the view: FloorDepth / WallRise in FieldCamera.cs
  local STEEP = 1.1375
  local function beneath(a, b, c)
    local edge = l.height * 16
    if max(a[3], b[3], c[3]) < edge - 48 then return false end
    local x, low = (a[1] + b[1] + c[1]) / 3, false
    local top = ground(x, edge - 1) * 16
    for _, p in ipairs({a, b, c}) do
      local y, z = p[2], p[3]
      local hidden = false
      for south = z + 2, edge - 1, 2 do hidden = hidden or min(ground(x - 4, south), ground(x + 4, south)) * 16 > y + (south - z) * STEEP + .5 end
      if not hidden then return false end
      low = low or y + (edge - z) * STEEP < top - .5
    end
    return low
  end
  -- A face without its triangles that show only from beneath, or nothing
  local function above(f)
    local kind, a, b, c, d, w = unpack(f, 1, 6)
    local first, second = beneath(a, b, c), d and beneath(a, c, d)
    if not first and not second then return f end
    return not first and {kind, a, b, c, nil, w} or d and not second and {kind, a, c, d, nil, w} or nil
  end
  local cave = not outdoor and l.pair:sub(1, 9) == 'general__'
  for _, f in ipairs(faces) do
    -- What the voxel mod made of a ledge gives way to Papermon's bank
    local bank
    if next(banked) and f[6].tile then
      local n, x, z, high = 0, 0, 0, -1e9
      for k = 2, 5 do if f[k] then n, x, z, high = n + 1, x + f[k][1], z + f[k][3], max(high, f[k][2]) end end
      x, z = x / n / 16, z / n / 16
      bank = banked[key(floor(x), floor(z - .001))]
      bank = bank and (f[6].tile[2] == bank.mid or high < bank.y * 16 + 11)
      -- Its rock leans out over the next cell, which can have a ledge of its own
      local own = cellAt(floor(x), floor(z))
      if not bank and not (own and own.mid == f[6].tile[2]) then
        for i = -1, 1 do for j = -1, 1 do
          local side = banked[key(floor(x + i * .3), floor(z + j * .3))]
          bank = bank or side and f[6].tile[2] == side.mid
        end end
      end
    end
    for _, s in ipairs(f[6].tile and loose or EMPTY) do
      if f[6].tile[2] == s.mid and f[2][1] >= s.x * 16 and f[2][1] <= s.x * 16 + 33 and f[2][3] > s.z * 16 + 1 and f[2][3] < s.z * 16 + 16 then bank = s end
    end
    if cave and not bank then f = above(f) end
    if f and not bank then emit(f) end
  end
  if ledges then Made.makeLedges(g, m, ledges) end
  Made.makeStones(g, m, stones)
  Made.makeMounds(g, m, mounds)
  Made.makeSigns(g, m, signs)
  for _, s in ipairs(mouths) do
    local wall = s.wall
    local from = {sampleOr = function() return wall.u, wall.v end}
    -- Emerald's entrances are taller than FireRed's. Where the step has room for that, so is the arch.
    local step = ((cellAt(s.x, s.z) or EMPTY).base or 0) / 16 - s.y
    module('archway')(m, from, s.x, s.z, s.mid, wall.pair, step > 1.5 and 1.45 or 1, 0, 1, s.y)
  end
  Made.makeVines(m, vines)
  Made.makeFlags(m, flags)
  Made.makeSubs(g, m, subs)
  Made.makeFlights(m, flights)
  if boxes then Made.makeBoxes(g, m, boxes) end
  if coils then Made.makeCoils(g, m, coils, Art) end

  local blooms = {}
  for _, p in ipairs(plants) do
    local what, px, py, pz, c, s = unpack(p, 1, 6)
    local sx, sz = px + g.originX, pz + g.originZ
    local n = own.hash(sx, sz)
    if what == 'tree' and treeV then
      local wide, tall, light = .92 * (.957 + .074 * n), .88 * (.936 + .135 * own.hash(sz, sx)), .953 + .077 * own.hash(sx + 31, sz - 9)
      -- The one a secret base can be in is low, wide and dark, as the game draws it, so that players can tell it apart
      if secrets[key(floor(px + .01) - 1, floor(pz))] then wide, tall, light = 1.02, .58, .74 end
      local deep, shade = .92, 1
      if p.big then wide, tall, deep, shade = 1.55, 1.3, 1.45, 1.65 end
      I.place(g, (p.ash and own.ashen or own.pines)[1 + floor(n * 3)], px + (n - .5) * .084, py, pz, wide, tall, deep, x0, z0 + (p.ash and ashV or treeV) + treeDown, light)
      g:contact(px, pz, 1.3 * shade, 1.23 * shade, .84, py > .024 and py or nil)
    elseif what == 'grass' then
      I.place(g, cover.grass, px + .5, py, pz + .55 + .035 * math.sin(n * 19), 1, .92 + .16 * n, 1, x0 + s.u, z0 + s.v, 1)
      g:contact(px + .5, pz + .65, .85, .66, .29, py > .024 and py or nil)
    elseif what == 'bush' then
      I.place(g, cover.shrub, px + .5, py, pz + .55, 1, .941 + .1 * n, 1, x0 + s.u, z0 + s.v, 1)
      g:contact(px + .5, pz + .6, .95, .8, .5, py > .024 and py or nil)
    elseif what == 'flower' then
      local ts = H.Tiles.get(c.pair)
      -- Each looks at a tile of its own, since it keeps what it found there
      local function fresh() local t = {} for k, v in pairs(Art.tile(ts, c.mid)) do if k ~= 'bloom' then t[k] = v end end return t end
      local k = c.pair .. c.mid
      if blooms[k] == nil then
        local t = fresh()
        for j = 0, 15 do for i = 0, 15 do
          local ink = Art.pixel(ts, t, i, j)
          local r, gr, b = floor(ink / 65536) % 256, floor(ink / 256) % 256, ink % 256
          if gr > r + 20 and gr > b + 40 or gr > r and gr > b + 60 then
            if not t.light or gr > t.light then t.light, t.leaf = gr, ink end
            if not t.dim or gr < t.dim then t.dim, t.shade = gr, ink end
          end
        end end
        blooms[k] = t.leaf and cover.dark(ts, t) or cover.blossom(ts, fresh()) or false
        if t.leaf and not blooms[k] then
          -- Blue petals and yellow ones, each with its own brightest shade
          local h = fresh()
          h.leaf, h.shade, h.petals, h.middles = t.leaf, t.shade, {}, {}
          local top, ink = {}, {}
          for j = 0, 15 do for i = 0, 15 do
            local c = Art.pixel(ts, h, i, j)
            local r, gr, b = floor(c / 65536) % 256, floor(c / 256) % 256, c % 256
            local hue = b > gr + 25 and b > r + 25 and 'blue' or r > b + 60 and r >= gr and 'yellow'
            if hue then
              h.petals[c] = true
              local light = r + gr * 2 + b
              if light > (top[hue] or -1) then top[hue], ink[hue] = light, c end
            end
          end end
          for _, c in pairs(ink) do h.middles[c] = true end
          if next(ink) then blooms[k] = cover.hued(ts, h) or false end
        end
      end
      local bloom = blooms[k]
      if not bloom then
        -- A flower Papermon can't make keeps its flat picture
        local y, u, v, box = py + .01, s.u, s.v, {s.u, s.v, s.u + 1, s.v + 1}
        m:tri({px, y, pz}, {px + 1, y, pz + 1}, {px, y, pz + 1}, u, v, u + 1, v + 1, u, v + 1, 1, nil, 5, box)
        m:tri({px, y, pz}, {px + 1, y, pz}, {px + 1, y, pz + 1}, u, v, u + 1, v, u + 1, v + 1, 1, nil, 5, box)
        P.flat = P.flat or {}
        if not P.flat[k] then P.flat[k] = true print('flat flower ' .. k .. ': its middle was not found') end
      else
        I.place(g, bloom, px + .47 + n * .064, py, pz + .567, 1, 1, 1, x0 + s.u, z0 + s.v)
        g:contact(px + .5, pz + .57, .67, .53, .74, py > .024 and py or nil)
      end
    end
  end
  for _, seat in ipairs(chairs) do
    local x, z, side, s = unpack(seat)
    seats[l.pair].chair(module('parts').at(m, g, x, z, s.u, s.v), {key = 'house_chair', back = side == 'back' and 'north' or side, finish = 'red'})
  end
  for _, pot in ipairs(pots) do
    local x, z, depth, picture = unpack(pot)
    local c = g:at(x, z)
    local before = c.object
    c.object = {left = picture.x / 16, top = picture.y / 16, art = {0, 0}}
    module('fixtures').plant(module('parts').at(m, g, x, z), 8, depth, .95)
    c.object = before
  end
  -- Shade where walls and props meet the ground
  for z = z0, z1 do for x = x0, x1 do
    local c = g:at(x, z)
    if c and (c.kind == 'extrude' or c.kind == 'wall' or c.kind == 'obwall' or c.kind == 'fence' or c.kind == 'sign' or c.kind == 'rock' or c.kind == 'shrub') then
      local h = ground(x * 16 + 8, z * 16 + 15)
      g:contact(x + .5, z + .6, .95, .9, .5, h > .024 and h or nil)
    end
  end end
  -- Where the healing machine's balls and screen are. The game draws both at fixed places on its screen, with the player at the
  -- nurse's counter (7, 4), so each corner is a pixel of the map's picture: it's where the face showing that pixel has it.
  if id:match('_POKEMON_CENTER_1F$') then
    local function at(px, pz)
      local cx, cz = floor(px / 16), floor(pz / 16)
      local mid, best = l:midAt(cx, cz), nil
      for _, f in ipairs(faces) do
        local w = f[6]
        if w.tile and w.tile[2] == mid then
          for _, t in ipairs({{f[2], f[3], f[4]}, f[5] and {f[2], f[4], f[5]} or nil}) do
            local function lu(p) return (p[4] * w.cols - w.cu) * 16, (p[5] * w.rows - w.cv) * 16 end
            local au, av = lu(t[1]) local bu, bv = lu(t[2]) local cu, cv = lu(t[3])
            local u, v = px - cx * 16, pz - cz * 16
            local d = (bu - au) * (cv - av) - (cu - au) * (bv - av)
            if abs(d) > 1e-6 then
              local s, q = ((u - au) * (cv - av) - (cu - au) * (v - av)) / d, ((bu - au) * (v - av) - (u - au) * (bv - av)) / d
              if s > -.02 and q > -.02 and s + q < 1.02 then
                local p = {}
                for k = 1, 3 do p[k] = t[1][k] + s * (t[2][k] - t[1][k]) + q * (t[3][k] - t[1][k]) end
                -- The same picture can lie on the floor beneath too, out of sight, and stand elsewhere in the room
                if abs(p[1] - px) < 1 and abs(p[3] - pz) < 32 and (not best or p[2] > best[2]) then best = p end
              end
            end
          end
        end
      end
      return best
    end
    local function rect(x, z, X, Z)
      local a, b, c, d = at(x, z), at(X, z), at(X, Z), at(x, Z)
      if not (a and b and c and d) then return end
      local out = {}
      for k, p in ipairs({a, b, c, d}) do out[k] = {p[1] / 16, p[2] / 16 + .012, p[3] / 16 + .012} end
      return out
    end
    local tray, monitor = rect(89.5, 24.5, 102.5, 39.5), rect(112.5, 8.5, 135.5, 23.5)
    if tray and monitor then g.anchors = {tray = tray, monitor = monitor} else print('flat healing machine of ' .. id .. ': no face shows it') end
  end
  -- Doors that open stand at the front of their cell, on the ground before them
  g.doors, g.doorFront = {}, 1.012
  for z = z0, z1 do for x = x0, x1 do
    local c = g:at(x, z)
    if c and c.beh == 0x69 then for _, v in ipairs({x, z, ground(x * 16 + 8, z * 16 + 24), 1}) do g.doors[#g.doors + 1] = v end end
  end end
  -- In front of a cave's exit the rock is one to three blocks high here, not a third of a block as in Kanto, and would hide whoever stands in it.
  -- They're drawn in front of it, as the game does: each such cell, and how high the rock is that they have to come in front of.
  g.inFront = {}
  -- What the game counts as an exit to the south: on foot, in the water, and Shoal Cave's own
  local SOUTH_EXIT = {[0x65] = true, [0x6D] = true, [0x1C] = true}
  for z = z0, z1 do for x = x0, x1 do
    local c = g:at(x, z)
    if not outdoor and c and SOUTH_EXIT[c.beh] and l.pair:sub(1, 9) == 'general__' then
      local own, high = g:surface(x, z), 0
      for n = 1, 3 do high = math.max(high, g:surface(x, z + n) - own) end
      if high > .5 then g.inFront[#g.inFront + 1] = {x, z, high} end
    end
  end end
  -- On the last step into an entrance its arch would cover them. It stands so close that coming as far forward as for .3 of a block is enough.
  -- Sootopolis's has a frame that the game draws over them.
  if id ~= 'EM_SOOTOPOLIS_CITY' then for _, s in ipairs(mouths) do g.inFront[#g.inFront + 1] = {s.x, s.z, .3} end end
  if #g.inFront == 0 then g.inFront = nil end
  g:prepareContact()
  if #m.indices > 768 then m:partition(g, 8) end
  Water.prepare(g)
  return g, m
end
-- The voxel mod knows a TV and a PC by the block they have while they're off. A room where one is on is built with that block, and shows the
-- other's picture.
function P.build(id, module, padX, padZ, folder)
  local raw, maps = H.raw()[id], H.maps()
  local own, blocks, lit = raw.blocks, {}, nil
  for i, block in ipairs(own) do
    local mid = bit.band(block, 0x3FF)
    local off = raw.pair:sub(1, 10) == 'building__' and SCREENS[mid] or raw.pair == 'building__brendans_mays_house' and BEDROOM[mid]
    if off then
      lit = lit or {}
      lit[off] = mid
    end
    blocks[i] = off and block - mid + off or block
  end
  if not lit then return build(id, module, padX, padZ, folder) end
  raw.blocks, maps[id].midLayout = blocks, nil
  local ok, g, m = xpcall(function() return build(id, module, padX, padZ, folder, lit) end, debug.traceback)
  raw.blocks, maps[id].midLayout = own, nil
  if not ok then error(g, 0) end
  return g, m
end
return P
