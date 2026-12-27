-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Places where a map itself can't be built as it is: from x, y to x, y, then `solid` for cells of rock or wall that the map leaves
-- open, or a list of the blocks among them, `row` for the blocks that lie there instead, repeated from
-- the left, `thing` for a row like those of `things.lua` (`of` limits it to one block), or `level` for how high rock lies that would
-- be piled up on its neighbours and `rise` for how much higher its top is, `ground` for how high ground lies that nobody can reach
-- (`like` names the cell whose picture it has under a house or a watchtower),
-- `apart` for a map whose slopes stay as they are (S.even),
-- `straight` for rock that Papermon would bend down to open ground under a building,
-- `courses` for a high cliff (courses.lua), whose heights are in courses of .375, `lift` for how much higher the ground lies and the rock that isn't
-- that high yet, `stairs` for the heights of a flight's foot and top (ground above as high as its top lies level), `fall` for a river that has to fall on to the water below,
-- `up` for how much higher rock lies than the planner found,
-- `wet` beside `level` for a corner of rock with water in its picture,
-- `free` for ground that the map blocks,
-- or `perch` for a roof's cells that a Pokemon stands on: true, or how high it stands where the roof starts further south or its height there is wrong
local ledge = {high = 6}
-- The sides of Mt. Silver's summit
local sides = {}
for _, n in ipairs({646, 651, 652, 653, 655, 661, 662, 663}) do sides[n] = true end
-- The tan lower course of the Whirl Islands' rock, which stands on the ground
local foot = {}
for _, n in ipairs({280, 281, 29, 30, 37, 38, 315, 316, 317, 318, 319, 323, 324, 325, 326, 327, 331, 332, 333, 282}) do foot['whirlislands ' .. n] = true end
-- Cliff Edge Gate's western room lies five steps above the other, at the top of its stairs. Its walls climb from there, and the rock with the
-- stairs falls to the east.
local gate = {{3, 6, 10, 26, ground = 1.875}, {0, 27, 10, 28, level = 1.5}, {24, 21, 25, 22, thing = {model = 'boulder', wet = true, under = 'cavedefault 170'}}}
for z = 0, 26 do
  local edge = z < 12 and 5 or z < 17 and 4 or z < 23 and 3 or 2
  if z < 6 then gate[#gate + 1] = {z, z, 12, z, level = 3.75 - .375 * z} end
  for x = 0, z < 6 and z - 1 or edge do gate[#gate + 1] = {x, z, x, z, level = z < 6 and 3.75 - .375 * x or 1.875 + .375 * (edge - x)} end
end
for i = 0, 3 do
  local h = 1.5 - .375 * i
  gate[#gate + 1] = {11 + i, 6 + i, 11 + i, 28, level = h}
  gate[#gate + 1] = {11 + i, 7 + i, 11 + i, 11 + i, ground = h}
end
-- Route 44: three painted steps lead from the pond up a hill of six. In the west each is twice as high, and the shelf south of the pond comes
-- down to the east, where the hill has more steps.
local shelf = {{2, 17, 2, 24, level = 0, rise = .75}, {1, 17, 1, 26, level = .75, rise = .75}, {2, 25, 2, 26, level = .75, rise = .75},
  {0, 17, 0, 28, level = 1.5, rise = .75}, {1, 28, 1, 30, level = 1.5, rise = .75}, {3, 21, 4, 25, level = 0, rise = .75}}
for x = 1, 62 do
  local rise = .75 - .375 * math.max(0, math.min(1, (x - 4) / 56))
  if x > 2 and x < 61 then shelf[#shelf + 1] = {x, 26, x, 26, level = 0, rise = rise} end
  shelf[#shelf + 1] = {x, 27, x, x > 1 and 29 or 27, level = rise, rise = rise}
end
-- The corner of the hill in the east climbs from halfway up, or it stands in front of the rim beside it
shelf[#shelf + 1] = {64, 19, 64, 19, level = 1.125, rise = 1.125}
-- Route 28: the hill is seven steps high and has four painted ones, so they are one, two, two and two, on both sides of the valley and at its
-- southern end. Behind the eastern side the lowest rim climbs to the height it has further east.
local hill = {{1, 27, 18, 27, level = .375, rise = .75}, {-7, 28, 17, 28, level = 1.125, rise = .75}, {18, 28, 18, 32, level = .375, rise = .75},
  {17, 29, 17, 33, level = 1.125, rise = .75}, {16, 29, 16, 34, level = 1.875, rise = .75}, {30, 27, 30, 31, level = 0, rise = .375},
  {31, 28, 31, 31, level = .375, rise = .75}, {32, 28, 32, 32, level = 1.125, rise = .75}, {33, 28, 33, 33, level = 1.875, rise = .75},
  {19, 32, 31, 32, level = .375, rise = .75}, {18, 33, 32, 33, level = 1.125, rise = .75}, {17, 34, 33, 34, level = 1.875, rise = .75}}
for x = 31, 39 do hill[#hill + 1] = {x, 27, x, 27, level = .125 * (x - 30), rise = .375} end
-- In the far east the painted slopes end at three rims. Those start low in the west, and rise where the slopes behind them do.
for x = 51, 65 do
  local t = math.max(0, math.min(1, (x - 56) / 5))
  if x < 64 then hill[#hill + 1] = {x, 24, x, x == 51 and 26 or 24, level = .375 * (t - 1), rise = .375 * (t + 1)} end
  if x > 51 and x < 64 then hill[#hill + 1] = {x, 25, x, x == 52 and 26 or 25, level = .75 * t, rise = .375 * (2 - t)} end
  if x > 52 then hill[#hill + 1] = {x, 26, x, 26, level = .375 * (2 + t), rise = .375 * (2 - t)} end
end
hill[#hill + 1] = {50, 27, 52, 27, level = 1.125, rise = .375}
-- Route 48's river lies a step higher east of its tenth column. It rises to that over those ten.
local ramp = {{10, 12, 10, 13, ground = .375}}
for x = 0, 9 do ramp[#ramp + 1] = {x, 10, x, 13, ground = .0375 * x} end
-- The corner of the rim in Blackthorn's Gym with the rock beside it: floor under the rim, rock under its top corner
local floor = 'blackthorngym 169'
local rim = {high = 10, ground = {['blackthorngym 162'] = 'blackthorngym 145', ['blackthorngym 170'] = floor, ['blackthorngym 178'] = floor, ['blackthorngym 25'] = floor}}
-- Mt. Mortar's platform with the ladder lies three steps above the ground round it. In the south six rows of rock and a flight of stairs lead up
-- to it from ground as high as that, so each is half a step.
local mortar = {{24, 35, 24, 37, level = 0, rise = .75}, {23, 32, 23, 33, level = .375}, {23, 34, 23, 34, level = 0, rise = .75}, {16, 49, 16, 51, level = 1.875}, {16, 53, 18, 53, level = 1.5}, {48, 47, 60, 47, ground = 1.125}, {49, 48, 59, 48, ground = 1.5}, {50, 49, 58, 52, ground = 1.875},
  {48, 54, 50, 57, solid = true}, {52, 53, 53, 58, stairs = {0, 1.125}}}
for i = 0, 2 do
  mortar[#mortar + 1] = {47 + i, 48, 47 + i, 52, level = .75 + .375 * i}
  mortar[#mortar + 1] = {61 - i, 48, 61 - i, 52, level = .75 + .375 * i}
end
for i = 0, 5 do
  local west, east = i < 3 and 43 or 44 + i, i < 3 and 59 or 63 - i
  for _, q in ipairs({{west, 51}, {54, east}}) do mortar[#mortar + 1] = {q[1], 58 - i, q[2], 58 - i, level = .75 + .1875 * i, rise = .1875} end
end
-- Tohjo Falls: the rock behind the lower cave is as high as the rock round the river above. South of that it comes down in steps to the rock in front.
local tohjo = {{70, 22, 70, 23, level = 0, rise = 1.5}}
for z = 22, 27 do
  local low, high = z < 24 and 1.5 or .375, .375 + .7 * (28 - z)
  tohjo[#tohjo + 1] = {71, z, 71, z, row = {707}, level = low, rise = high - low}
  tohjo[#tohjo + 1] = {72, z, 77, z, row = {708}, level = high - .7, rise = .7}
end
-- The south-eastern corner of the Whirl Islands comes down in the same way
local whirl = {}
for z = 21, 26 do
  local high = .375 * (28 - z)
  whirl[#whirl + 1] = {66, z, 66, z, row = {664}, level = .375, rise = high - .375}
  whirl[#whirl + 1] = {67, z, 69, z, row = {665}, level = high - .375, rise = .375}
end
-- Victory Road: the rock in front of the southern room is two steps higher than in the west, and climbs to that so slowly that nobody sees it
local victory = {}
for x = 1, 22 do
  victory[#victory + 1] = {x, 45, x, 49, level = .75 * x / 23}
end
-- Its northern row stays low as far as the open path reaches, or it would hide the legs of whoever walks there
for x = 15, 22 do victory[#victory + 1] = {x, 44, x, 44, level = .75 * (x - 14) / 9} end
local function join(a, b)
  for _, q in ipairs(b) do a[#a + 1] = q end
  return a
end
return {
  -- The end of a low rail beside the wall
  JO_ECRUTEAK_CITY_SAGE_OFFICE1 = {{17, 5, 17, 5, thing = {high = 6}}, {2, 5, 2, 5, thing = {high = 6}}},
  -- Stones on top of a rock that nobody can reach: only its top
  JO_WHIRL_ISLANDS_DESCENT = {{0, 0, 99, 199, level = .375, foot = foot}, {50, 13, 63, 23, level = .375, foot = foot, floor = true},
    -- Openings in the terraces
    {58, 17, 69, 30, ground = .75}, {61, 21, 63, 23, ground = .375},
    -- Two islands' tops, which the map leaves open
    {23, 89, 31, 93, solid = true}, {42, 90, 48, 95, solid = true},
    {65, 43, 65, 43, row = {649}}, {64, 44, 66, 44, row = {641}}, {63, 45, 63, 45, row = {641}}, {65, 81, 65, 81, row = {641}},
    {64, 82, 64, 82, row = {641}}, {63, 48, 63, 48, row = {967}}},
  -- The rock at both sides goes on past the edge of the map
  JO_TOHJO_FALLS_GIOVANNI_ROOM = {{0, 9, 0, 10, row = {711}}, {10, 9, 10, 10, row = {710}}},
  -- Boulders on the floor
  JO_WHIRL_ISLANDS_B1F = {{78, 66, 80, 66, ground = 0}, {77, 67, 78, 67, ground = 0}, {77, 68, 77, 68, ground = 0}, {74, 67, 74, 67, ground = 0}},
  JO_WHIRL_ISLANDS_B2F = whirl,
  -- Plain ground, and the edge of a ledge
  JO_SLOWPOKE_WELL_B1F = {{29, 30, 31, 31, row = {710}}, {15, 12, 15, 12, free = true, ground = 0}, {17, 10, 17, 10, free = true, ground = .375}, {19, 14, 20, 15, ground = .375}, {12, 13, 13, 13, ground = .375}},
  -- The wall behind the northern hall starts at its floor
  JO_MT_MORTAR_1F_SOUTH = {{20, 2, 65, 2, level = 0}, {19, 1, 66, 1, level = .375}, {18, 0, 67, 0, level = .75},
    -- The south-western heights, which stand on the floor to their east
    {-60, 14, 17, 32, up = 1.125}, {-60, 33, 12, 90, up = 1.125}, {13, 34, 13, 35, up = 1.125}, {18, 17, 20, 32, up = 1.125}, {21, 17, 31, 26, up = 1.125}, {21, 31, 21, 32, up = 1.125},
    {13, 30, 13, 30, level = .75}, {13, 31, 13, 31, level = .375}, {13, 32, 13, 32, level = 0},
    {16, 30, 16, 30, level = .75}, {16, 31, 16, 31, level = .375}, {16, 32, 16, 32, level = 0}},
  -- Rock that has to be as high as what goes on beside it
  JO_MT_MORTAR_2F = {{17, 5, 19, 5, level = .375}},
  JO_WHIRL_ISLANDS_LUGIA_CHAMBER = {{21, 36, 21, 37, level = 0}},
  -- The river lies as high as the waterfalls that it feeds, and the island two courses higher. At the end the rock beside the way out,
  -- which the map leaves open.
  JO_TOHJO_FALLS_CAVERN = join({{24, 7, 68, 11, ground = 1.875}, {36, 10, 56, 11, ground = 2.625}, {57, 10, 57, 11, level = 2.25}, {35, 10, 35, 11, level = 2.25},
    {29, 12, 34, 12, fall = true}, {58, 12, 64, 12, fall = true}, {28, 12, 28, 12, solid = true, level = 1.875}, {57, 12, 57, 12, solid = true, level = 1.875},
    {38, 25, 53, 26, solid = true}}, tohjo),
  JO_MT_SILVER_SUMMIT_DAY = {{0, 0, 99, 99, solid = sides, apart = true}, {0, 21, 99, 21, level = -.375}},
  JO_MT_SILVER_SUMMIT_NIGHT = {{0, 0, 99, 99, solid = sides, apart = true}, {0, 21, 99, 21, level = -.375}},
  -- The hill's back ledges, which trees and stones close off, and the terraces between them from the outside in
  JO_MT_SILVER_SNOW = {{0, 0, 54, 63, solid = {[646] = true, [647] = true, [894] = true, [898] = true, [899] = true}},
    {0, 18, 36, 49, ground = .75}, {0, 21, 32, 45, ground = 1.5}, {0, 24, 28, 41, ground = 2.25}},
  -- The ledges on the south side climb like those on the other two
  JO_MT_SILVER_1F_MOLTRES_ROOM = {{9, 26, 25, 26, level = .375}, {8, 27, 26, 27, level = .75}, {7, 28, 27, 28, level = 1.125}, {6, 29, 28, 29, level = 1.5},
    {5, 30, 29, 30, level = 1.875}, {1, 33, 33, 33, level = 2.625}},
  -- Tops of rock between the paths
  JO_MT_SILVER_2F = {{12, 38, 34, 39, solid = true}, {14, 37, 34, 39, ground = .75}, {9, 44, 44, 45, solid = true}, {1, 49, 49, 49, level = 3},
    -- The steps in the walls between them
    {5, 5, 5, 45, level = 2.25}, {8, 8, 8, 42, level = 1.875}, {9, 9, 9, 42, level = 1.5}, {12, 13, 12, 39, level = 1.125}, {13, 13, 13, 39, level = .75}},
  -- A room's corners, and its floor below the two courses round it
  JO_UNION_CAVE_B2F = {{36, 16, 36, 16, level = .375}, {36, 17, 36, 17, level = 0}, {30, 20, 30, 20, level = .375}, {38, 20, 38, 20, level = .375},
    {38, 21, 38, 25, level = 0}, {31, 21, 37, 25, ground = 0}, {30, 26, 30, 26, level = .375}, {38, 26, 38, 26, level = .375}},
  JO_CLIFF_EDGE_CAVE = {{0, 15, 60, 17, level = 1.125}, {0, 18, 13, 23, level = 1.125}, {14, 18, 14, 23, level = 1.125}, {15, 18, 15, 18, level = 1.125}, {15, 19, 15, 23, level = .75},
    {33, 18, 60, 23, level = 1.125}, {32, 18, 32, 18, level = 1.125}, {32, 19, 32, 23, level = .75}},
  JO_UNION_CAVE_1F = {{16, 17, 16, 19, solid = true}},
  JO_DARK_CAVE_SOUTH_SIDE = {{2, 7, 6, 11, ground = 0}, {5, 12, 5, 12, ground = 0}, {0, 0, 37, 3, level = .375}, {0, 4, 9, 5, level = .375}, {10, 4, 37, 4, ground = .75}, {38, 0, 40, 3, level = 1.5}, {42, 0, 42, 3, level = 1.5}, {38, 0, 42, 6, ground = 1.875}, {38, 7, 39, 10, ground = 1.875}, {37, 6, 37, 10, level = .375, rise = 1.5}, {31, 27, 48, 28, level = 0}, {31, 27, 31, 27, solid = true}, {36, 28, 36, 28, solid = true}, {43, 15, 45, 20, level = 1.125}, {44, 16, 44, 20, ground = 1.5}, {34, 15, 36, 15, solid = true}, {34, 15, 36, 15, level = 1.125}, {34, 16, 36, 17, ground = 1.5}, {37, 12, 38, 17, ground = 1.5}, {37, 11, 38, 11, level = 1.5},
    {61, 2, 67, 2, level = 2.625}, {61, 3, 68, 3, level = 2.25}, {61, 4, 69, 4, level = 1.875}, {62, 5, 77, 13, level = 1.5}, {65, 14, 77, 49, level = 1.5}, {67, 0, 77, 1, level = 1.5}, {68, 2, 77, 2, level = 1.5}, {69, 3, 77, 3, level = 1.5}, {70, 4, 77, 4, level = 1.5},
    {61, 5, 61, 13, level = 1.5}, {61, 14, 64, 14, level = 1.5}, {64, 15, 64, 47, level = 1.5}, {62, 5, 63, 6, level = 1.875, rise = 0}, {62, 8, 63, 9, level = 1.875, rise = 0}},
  -- The wall behind the rock that stands out of it
  JO_MT_SILVER_1F_ITEM_ROOM = {{6, 0, 8, 0, level = .75}, {6, 1, 8, 1, level = .375}},
  -- Rock beside water, which lies as low as the water
  JO_MT_SILVER_1F_WATERFALL_ROOM = {{11, 4, 15, 4, level = .75}, {11, 3, 15, 3, level = 1.125, rise = .75}, {6, 12, 9, 13, solid = true}, {6, 12, 10, 13, level = 0},
    -- The wall over a doorway in the upper room
    {50, 0, 50, 0, level = 3.75}, {50, 1, 50, 1, level = 3.375}, {50, 2, 50, 2, level = 3}, {50, 3, 50, 3, level = 2.625}, {50, 4, 50, 4, level = 1.875, rise = .75}, {50, 5, 50, 5, ground = 1.875}},
  -- The rims of islands
  JO_DRAGONS_DEN_CAVERN = {{36, 24, 40, 31, solid = {[873] = true, [675] = true}}, {38, 25, 39, 27, ground = .375}, {36, 30, 37, 30, ground = .375},
    {45, 24, 45, 24, row = {872}}, {46, 24, 48, 24, solid = true}, {46, 25, 48, 28, ground = .375},
    {13, 40, 13, 44, level = 0}},
  JO_DARK_CAVE_NORTH_SIDE = {{14, 37, 16, 37, level = 0}, {15, 38, 16, 38, level = 0}, {15, 39, 20, 39, level = 0}, {19, 40, 20, 40, level = 0}, {19, 41, 28, 41, level = 0},
    {42, 27, 48, 27, level = .375}, {42, 28, 49, 28, level = 0}, {45, 27, 45, 27, ground = .75}},
  JO_CLIFF_EDGE_GATE = gate,
  -- The rim round the platform, and the rock beside the lava, level with the rim in front of it
  JO_BLACKTHORN_CITY_GYM = {{14, 45, 18, 46, thing = {high = 10, ground = floor}}, {22, 41, 23, 46, thing = rim}, {9, 33, 16, 45, of = 'blackthorngym 145', thing = {high = 1}}},
  -- The wall round the eastern door, as high as the one to its west, and the plateau in front of it. The rest of the edge stays as low as it is.
  JO_VICTORY_ROAD_KANTO_B1F = {{36, 3, 38, 3, level = 2.25}, {36, 4, 38, 4, level = 1.875}, {36, 5, 38, 5, level = 1.5}, {36, 6, 38, 6, level = 1.125}, {36, 7, 38, 7, level = .75}, {38, 8, 38, 8, level = .75},
    {18, 0, 59, 2, level = 1.5}, {39, 3, 58, 3, level = 1.5}, {59, 0, 61, 31, level = 1.5}},
  JO_VICTORY_ROAD_KANTO_1F = {{15, 22, 17, 25, level = 0}, {8, 8, 8, 8, row = {650}}, {0, 8, 8, 24, level = 0}},
  -- Stones in front of a ridge and the rock south of them, on the higher ground
  JO_VICTORY_ROAD_KANTO_B2F = join({{32, 48, 33, 49, row = {710}}, {32, 48, 32, 49, level = 1.125}, {33, 48, 39, 49, level = 1.5}, {23, 44, 27, 44, level = .75}, {23, 45, 31, 49, level = .75}, {13, 28, 15, 28, ground = 1.125}, {11, 28, 12, 30, ground = 1.125}, {12, 29, 12, 31, level = 1.125}, {13, 29, 13, 29, level = 1.125}}, victory),
  -- The way out lies on the floor
  JO_DRAGONS_DEN_ENTRANCE = {{5, 16, 5, 16, ground = 0}},
  JO_ICE_PATH_1F = {{10, 11, 10, 14, level = 0}},
  JO_ICE_PATH_B1F = {{0, 23, 30, 23, ground = .75}, {0, 24, 30, 24, level = .75}, {0, 24, 30, 24, ground = 1.125}, {31, 23, 34, 24, solid = true}, {31, 23, 34, 24, level = 1.125}, {28, 45, 31, 45, level = 0}, {24, 29, 26, 30, ground = 0}},
  -- The bank under a bridge, whose blocks are all left corners
  JO_ROUTE45 = {{14, 9, 15, 9, level = .375}, {18, 12, 19, 12, row = {108}}},
  -- The grass before the Dragon's Den lies as high as the town, and the wall goes on behind the lanterns
  -- In the south of Blackthorn City, the shelf at the water is two steps high and the hill behind it another two.
  JO_BLACKTHORN_CITY = {{23, 12, 23, 12, row = {121}}, {30, 12, 30, 12, row = {121}}, {23, 12, 30, 12, level = .75}, {23, 13, 30, 16, ground = .75}, {2, 58, 6, 58, level = 1.125, rise = .75},
    {38, 53, 46, 55, solid = true}, {34, 55, 37, 55, level = 0, rise = .75}, {37, 53, 58, 53, level = 0, rise = .75}, {37, 54, 46, 55, level = 0, rise = .75},
    {37, 56, 58, 56, level = .75, rise = .75}, {35, 56, 35, 56, level = 1.125, rise = .375}, {36, 56, 36, 56, level = 0, rise = 1.5},
    {47, 56, 47, 56, level = 1.125, rise = .375}, {47, 54, 58, 54, level = .75, rise = .75}, {47, 55, 47, 55, level = .75, rise = .75}},
  -- The ground at Mt. Mortar's upper entrance, three steps up like the stairs beside it. The rock
  -- round the lower entrance in the east is one step high, as its arch needs, and the course over it two. At the
  -- foot of the eastern stairs the rim runs straight past the slope behind it.
  JO_ROUTE42 = {{53, 3, 55, 4, ground = 1.125}, {52, 2, 52, 4, level = 1.125}, {53, 2, 55, 2, level = 1.125}, {55, 5, 55, 5, level = 1.125},
    {73, 10, 85, 10, level = 0}, {74, 9, 85, 9, level = .375, rise = .75},
    {72, 14, 72, 15, level = 0}, {73, 15, 73, 15, level = 0, rise = .75}, {72, 16, 73, 16, row = {108}}},
  -- The ends of two terraces, which trees close off
  JO_MT_SILVER_MOUNTAIN_SIDE = {{21, 45, 25, 60, ground = 2.25}, {28, 50, 32, 60, ground = 1.5}},
  -- The floor and the wall behind it are as high in the middle as at both ends
  JO_WHIRL_ISLANDS_B1F_INNER = {{9, 1, 20, 1, level = .375}, {9, 2, 20, 2, level = 0}, {8, 3, 21, 3, ground = 0}, {9, 3, 20, 3, level = 0, rise = 0}, {9, 9, 20, 9, level = .375}, {9, 10, 20, 10, level = 0}, {8, 11, 21, 11, ground = 0}, {9, 11, 20, 11, level = 0, rise = 0}},
  JO_MT_MORTAR_B1F = {{28, 57, 28, 57, ground = .375}},
  JO_MT_MORTAR_1F_NORTH = mortar,
  -- The lower half of the Gym's back wall
  JO_GOLDENROD_CITY_GYM = {{0, 4, 99, 4, solid = true}},
  JO_ROUTE28 = hill,
  JO_ROUTE44 = shelf,
  JO_ROUTE48 = ramp,
  -- A ledge that turns a corner
  JO_ROUTE38 = {{7, 27, 7, 27, thing = ledge}},
  -- Pokemon on roofs. Ecruteak's Rattata and Goldenrod's Pidgey walk about on theirs.
  -- Mahogany Town has the hill behind its watchtowers here too, and Violet City the foot of a tree that a house covers.
  JO_AZALEA_TOWN = {{22, 21, 22, 21, perch = true}},
  JO_BELLCHIME_TRAIL = {{37, 39, 37, 39, perch = true}, {54, 56, 54, 56, perch = true}},
  JO_ECRUTEAK_CITY = {{23, 38, 23, 38, perch = true}, {41, 38, 41, 38, perch = true}, {40, 20, 41, 20, perch = true}, {20, 9, 24, 11, perch = true}, {2, 53, 5, 54, solid = true}},
  JO_GOLDENROD_CITY = {{28, 33, 29, 33, perch = true}, {41, 10, 41, 10, perch = true}, {22, 27, 23, 27, perch = true}, {44, 32, 45, 32, perch = true}, {42, 19, 43, 19, perch = 1.35}},
  JO_MAHOGANYTOWN = {{8, 1, 10, 1, row = {113, 113, 117}}, {8, 2, 10, 2, ground = .75, like = {7, 1}}, {31, 3, 33, 3, row = {124}}, {8, 16, 8, 16, perch = true}},
  -- Route 47's cliff. The land above it, as far as one can see past the map's edges, lies twelve courses over the sea.
  JO_ROUTE47 = {{-40, -60, 160, 24, lift = 4.5}, {-40, 25, -1, 40, lift = 4.5}, {courses = {from = 25, -- `lift` raises the rows above, and the planner has raised the eastern cliff's already
    {0, 0, 47, 28, 12, 13}, {48, 0, 81, 24, 12, 14}, {82, 0, 119, 24, 12, 15},
    -- The western cliff with its two ledges
    {0, 29, 47, 44, 13, 13}, {0, 45, 47, 50, 6, 6}, {0, 51, 47, 52, 3, 3}, {0, 53, 47, 60, 0, 0},
    -- The first bridge and the meadow behind it
    {48, 25, 62, 40, 12, 13}, {48, 41, 62, 60, 0, 0}, {48, 41, 49, 42, 12, 12},
    -- The upper path with its big rock, and the lower one to the south
    {63, 25, 75, 46, 12, 12}, {63, 25, 75, 27, 14, 14}, {63, 28, 66, 46, 12, 14}, {71, 33, 75, 46, 9, 9}, {63, 47, 75, 60, 0, 0}, {69, 47, 73, 48, 9, 9},
    {65, 39, 67, 41, 12, 13, whole = true}, {63, 36, 63, 37, 12, 13, whole = true}, {63, 38, 63, 41, 12, 12}, {63, 47, 69, 47, foot = 9},
    -- The second waterfall
    {76, 25, 81, 30, 12, 12}, {76, 31, 81, 38, 9, 9}, {76, 39, 81, 60, 0, 0},
    -- The eastern cliff
    {82, 25, 119, 47, 9, 9}, {82, 25, 101, 39, 9, 15}, {102, 25, 119, 30, 9, 15}, {82, 28, 86, 31, 12, 12}, {82, 32, 86, 47, 9, 9},
    {82, 48, 119, 60, 0, 0}, {103, 43, 119, 60, 0, 0}, {106, 40, 119, 60, 0, 0}}},
    -- The river falls on from the second bridge to the sea's height
    {76, 39, 81, 41, fall = true},
    -- Pokemon on top of the rock
    {100, 31, 100, 31, perch = true}, {64, 24, 64, 24, perch = true}, {38, 29, 46, 37, perch = true},
    {82, 27, 86, 27, level = 4.875, rise = .75}, {82, 28, 86, 28, level = 4.5},
    {36, 26, 36, 28, level = 4.5, rise = .1875, wet = true}, {37, 26, 37, 28, level = 4.6875, rise = .1875}, {37, 25, 37, 25, level = 4.5, rise = .375, wet = true}, {49, 25, 49, 25, level = 4.5, wet = true},
    {52, 41, 52, 43, stairs = {0, 4.5}}, {52, 37, 52, 37, stairs = {4.5, 4.875}}, {-40, -60, 160, 80, straight = true}},
  -- Mt. Silver's rock keeps straight courses over the Pokemon Center.
  JO_MT_SILVER_OUTSIDE = {{24, 11, 24, 11, perch = true}, {23, 9, 27, 9, level = 1.125, rise = .375}, {18, 0, 40, 11, straight = true}},
  JO_NATIONAL_PARK_NORMAL = {{13, 51, 14, 51, perch = true}, {42, 16, 42, 16, perch = 1.3}},
  JO_OLIVINE_CITY = {{9, 24, 9, 24, perch = true}, {11, 11, 11, 11, perch = 2.75}},
  JO_ROUTE31 = {{3, 8, 3, 8, perch = true}},
  JO_VIOLET_CITY = {{6, 28, 7, 28, row = {28, 29}}, {22, 33, 22, 33, perch = true}, {38, 32, 38, 32, perch = true}, {41, 34, 41, 34, perch = true}},
  -- Watchtowers on a hill: the ground under them and behind Mahogany Town's, and a Pokemon on one
  JO_ROUTE43 = {{6, 55, 8, 55, ground = .75, like = {5, 52}}, {6, 33, 8, 37, ground = .375, like = {5, 35}}, {28, 21, 30, 25, ground = .375, like = {27, 25}}, {7, 35, 7, 35, perch = 2.7}},
  JO_LAKE_OF_RAGE = {{47, 37, 49, 41, ground = .375, like = {51, 40}}},
  JO_LAKE_OF_RAGE_LOW_TIDE = {{47, 37, 49, 41, ground = .375, like = {51, 40}}},
  -- Pieces of rock that the map lets people walk on: a hill's corner on Route 23, a slope beside Route 40's gate, and half a hill in Ecruteak City
  JO_ROUTE40 = {{14, 7, 14, 11, solid = true}},
  -- Near the southern end lie two rows of Indigo Plateau's stairs that nobody can reach. As stairs they'd raise the whole route.
  JO_ROUTE23 = {{10, 152, 12, 153, solid = true}, {17, 17, 18, 17, level = .375}, {19, 17, 19, 17, solid = true, level = 0, rise = .75}},
  -- The rim where Route 26 and its northern part join: it stays level where the slopes behind it end. And a Pokemon on a roof
  JO_ROUTE26 = {{1, 0, 5, 0, level = 2.25}},
  JO_ROUTE26NORTH = {{11, 2, 11, 2, perch = true}, {0, 30, 5, 30, level = 2.25}},
  -- Cliff tops
  JO_CIANWOOD_CITY = {{9, 30, 10, 39, solid = true}, {15, 49, 15, 49, perch = true}},
  -- The feet of the trees above the railway, without the tops of the row that the railway covers
  -- And the railway itself, whose western end has trees painted under it
  -- And a ledge that turns a corner
  -- And the slopes beside the northern meadow, two steps each, so that they meet the terrace south of them
  JO_ROUTE32 = {{28, 27, 28, 34, level = 0, rise = .75}, {29, 27, 29, 34, level = .75, rise = .75},
    {20, 92, 20, 93, thing = ledge}, {19, 93, 19, 93, thing = ledge}, {0, 48, 7, 48, row = {36, 37}}, {0, 54, 7, 54, row = {14, 15}},
    {0, 49, 7, 49, row = {786, 779, 786, 779, 780, 781, 779, 780}},
    {0, 50, 7, 50, row = {744, 747, 744, 747, 748, 749, 747, 748}}, {0, 51, 7, 51, row = {752, 755, 752, 755, 756, 757, 755, 756}},
    {0, 52, 7, 52, row = {760, 763, 760, 763, 764, 765, 763, 764}}, {0, 53, 7, 53, row = {768, 771, 768, 771, 772, 773, 771, 772}}},
}
