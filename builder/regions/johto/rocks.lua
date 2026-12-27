-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Loose rocks in caves that are several lumps, made as Papermon makes its heaps, and at the end big rocks on top of cliffs.
-- Each lump: its middle from the west and the north, how wide and how high it is, then the part of the block's picture it wears: the middle,
-- half the width and half the height. All in pixels.
local tan = {{10.4, 7.2, 12, 15.5, 10.8, 5.6, 6.6, 9}, {4.9, 8.4, 9.8, 10.5, 5, 7, 5.8, 7}, {7.3, 12.3, 6.4, 4.8, 7.6, 13.2, 3.8, 2.4}}
local four = {{4.8, 5.4, 9.4, 11.5, 5, 4.6, 5, 5.6}, {12, 5.6, 8, 9.2, 12.2, 5.4, 4.2, 4.2}, {3.6, 12, 7.2, 6.4, 3.7, 12.4, 3.8, 3.4},
  {11.7, 11.6, 8.4, 8, 11.9, 11.6, 4.2, 4.4}}
local five = {{8, 6, 9.6, 11.5, 8, 5.6, 4.8, 5.4}, {2.9, 5.2, 6.2, 6.8, 3, 5, 3, 3.2}, {13.3, 4.6, 6.2, 8, 13.3, 4, 2.8, 4}, {4, 12.6, 7.8, 6.6, 4, 12.6, 4, 3},
  {12, 12.2, 8.2, 8.2, 12, 12.2, 4.2, 4.4}}
-- Mt. Mortar's: a boulder of two lumps, and a tall one that narrows towards the top
local double = {{6, 8.4, 11.6, 11.5, 6, 7.6, 6, 7.6}, {10.9, 7.6, 10.6, 13, 10.6, 6, 5.6, 8.4}}
local spire = {{7.4, 7.4, 9.6, 22, 7, 6, 5.4, 10}, {9.6, 9, 12.4, 13, 9.4, 8, 6.4, 8}, {4.8, 10.4, 8.4, 8.4, 4.6, 10.6, 4, 5}}
local out = {}
local function add(tileset, rows, list) for _, n in ipairs(list) do out[tileset .. ' ' .. n - 640] = rows end end
add('whirlislands', tan, {830, 951, 975})
add('whirlislands', four, {642, 771, 950, 989})
add('whirlislands', five, {643, 779, 880})
add('cavegray', double, {870, 887, 891, 900, 911, 924, 938})
add('cavegray', spire, {679, 854, 876, 892, 903, 923, 927, 947, 967})
-- Mt. Silver's, with snow on them
add('mtsilversnow', {{8.2, 8.6, 14.5, 12, 8.2, 7.4, 7, 7}, {5, 10.4, 8.4, 7.4, 5, 10, 4.4, 5}}, {644, 894})
-- Big rocks on top of a cliff: four blocks that would be a cliff's corners, the plain rock that lies there instead (`on`), and the
-- blocks of the same rock somewhere else on the map, whose picture it wears
out.tops = {{of = 'cianwoodcity', blocks = {0xC5, 0xC7, 0xD5, 0xD7}, on = 0xCB, wears = {{0xC2, 0xC4, 0xD2, 0xD4}, {0xC0, 0xC1, 0xD0, 0xD1}}, model = 'searock'}}
return out
