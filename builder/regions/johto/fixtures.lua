-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Things in rooms that FireRed doesn't have, as models. Each goes by the block at its north-west corner: `wide` and `high` are its blocks,
-- `wall` the blocks of the wall it hangs on, from the top (otherwise it stands on the floor), `over` puts it on what's there, `free` may lean its top against a wall, `rug` is the floor under it. Measures are pixels: x from the left, y up, z to the south.
return function(F, module)
local list = {}
local ink, white, porcelain, grey = 0x52526b, 0xffffff, 0xe5e8e8, 0xb5b5a5
local sin, cos, pi, abs = math.sin, math.cos, math.pi, math.abs

local function plant(p, c)
  -- Papermon's own plant takes its colours from the picture of the thing on its cell
  local before = c.object
  c.object = {left = p.x, top = p.z - 1}
  F.plant(p, 8, 8, .95)
  c.object = before
end

-- A round clock: the picture's face in front, a rim that stands out from the wall
-- `row` is the picture's row its middle is on, counted from the top of the wall
local function clock(row)
 return function(p)
  local cx, cy, z, Z, n = 8, 12 + (23.8 - row) * 1.32, 15.8, 17.3, 20
  local function at(r, i, d)
    local a = i * 2 * pi / n
    return p:pt(cx + r * sin(a), cy + r * 1.06 * cos(a), d)
  end
  local middle = p:pt(cx, cy, Z)
  local u, v = p.u + 7.5 / 16, p.v + row / 16
  for i = 0, n - 1 do
    local a, b = i * 2 * pi / n, (i + 1) * 2 * pi / n
    p.m:solid(at(6.6, i + 1, Z), at(6.6, i, Z), at(6.6, i, z), at(6.6, i + 1, z), ink, nil, true)
    p.m:tri(middle, at(6.6, i, Z), at(6.6, i + 1, Z), u, v, u + 5.9 * sin(a) / 16, v - 5.9 * cos(a) / 16, u + 5.9 * sin(b) / 16,
      v - 5.9 * cos(b) / 16, 1.14, nil, 21)
  end
 end
end

-- The round glass table: a white rim round the pane, on a rounded foot that's open in front
local function table_(p)
  local n, high, mid = 32, 12, 19.5
  local function ring(r, y, turn)
    local out = {}
    for i = 1, n do
      local a = (i - .5) * 2 * pi / n
      local s, c = sin(a), cos(a)
      -- Between a circle and a square, as in the picture
      local k = r / (abs(s) ^ 3 + abs(c) ^ 3) ^ (1 / 3)
      out[i] = p:pt(16 + k * s, y, mid + k * .94 * c)
    end
    return out
  end
  local function band(a, b, colour)
    for i = 1, n do
      local j = i % n + 1
      p.m:solid(a[i], a[j], b[j], b[i], colour, nil, true)
    end
  end
  p:foot(16, mid, 25, 22, .36)
  -- The foot, hollow, with a gap to the front
  local foot, waist, inner, innerFoot = ring(12.4, 0), ring(13.2, 8.6), ring(11.2, 8.6), ring(10.6, 0)
  for i = 1, n do
    local j = i % n + 1
    local a = (i % n) * 2 * pi / n
    if not (cos(a) > 0 and abs(sin(a)) < .62) then
      p.m:solid(waist[i], waist[j], foot[j], foot[i], i % 2 == 0 and grey or 0xbdbdae, nil, true)
      p.m:solid(inner[j], inner[i], innerFoot[i], innerFoot[j], 0x8c8c86, nil, true)
    end
  end
  local under, low, edge, lip, seam, pane = ring(12.6, 8.4), ring(14.2, 9), ring(14.7, 10), ring(14.4, high), ring(12.6, high), ring(12.1, high)
  band(low, under, grey)
  band(edge, low, ink)
  band(lip, edge, porcelain)
  band(seam, lip, white)
  band(pane, seam, 0x8cb5de)
  local centre = p:pt(16, high, mid)
  for i = 1, n do p.m:pane(centre, pane[i], pane[i % n + 1], 0xcfe6f5) end
  local function glint(x, z, length, width)
    local y = high + .045
    p.m:solid(p:pt(x, y, z), p:pt(x + width, y, z), p:pt(x + width - length, y, z + length), p:pt(x - length, y, z + length), white, nil, true)
  end
  glint(14, 10, 7, 2)
  glint(19, 10, 12, 1.2)
  glint(24.5, 12, 13, 2.4)
  p:support(2, 2, high)
end

local blue, light, pale, shade = 0x5a84b5, 0x8cb5de, 0xbde6ff, 0x4a6e9c
-- A sofa against the right-hand wall, seen from its side
local function sofa(seen, _, _, _, west)
  local p = seen
  if west then
    -- The same against the left-hand wall
    p = setmetatable({}, {__index = seen})
    function p:box(x, y, z, X, Y, Z, ...) return seen:box(16 - X, y, z, 16 - x, Y, Z, ...) end
    function p:case(x, y, z, X, Y, Z, ...) return seen:case(16 - X, y, z, 16 - x, Y, Z, ...) end
  end
  p:foot(8, 20, 19, 30, .45)
  for _, x in ipairs({1.6, 12.6}) do for _, z in ipairs({7, 28}) do p:box(x, 0, z, x + 2, 1.6, z + 2, 0xc6ad42) end end
  p:case(1, 1.5, 6.5, 15.8, 5.2, 31, 1, ink, blue)
  p:case(2, 5.2, 10.5, 12, 8, 27, 1.3, light, pale)
  for _, z in ipairs({6, 26.6}) do
    p:case(1, 5.2, z, 12.6, 10.6, z + 4.6, 1.3, blue, light)
  end
  p:case(11.4, 5.2, 5.4, 15.8, 17, 31.4, 1.4, blue, light)
  p:case(11, 8.6, 11, 11.5, 15.4, 26.4, .2, pale)
end

-- The glass counter of the white Pokémon Centers: a U of glass on a white body that's open below, with a blue ledge along its inside
local function counter(p, _, wide)
  local w, y, ledge = wide * 16, 12.4, 13.4
  local g0, g1, b0, b1 = 45, 63.4, 13, 16
  p:foot(w / 2, 57, w * .7, 17, .5)
  for _, x in ipairs({8, w - 8}) do p:foot(x, 40, 13, 22, .5) end
  -- The body in front: two legs and the beam between them
  p:box(5, 5.4, 60.4, w - 5, 10.6, 62.8, grey)
  for _, side in ipairs({0, 1}) do
    local function box(x, a, z, X, b, Z, c)
      if side == 1 then x, X = w - X, w - x end
      p:box(x, a, z, X, b, Z, c)
    end
    box(3.4, 0, 59.8, 17, 10.6, 62.6, grey)
    box(17, 3.4, 60, 19, 5.4, 62.6, grey)
    box(3, 0, 59.6, 17.4, .9, 63, ink)
    -- The return's outer wall, white, with a dark foot
    box(1.2, .9, 21, 3.4, y - 1, 60.4, porcelain)
    box(.9, 0, 20.6, 3.7, .9, 60.6, ink)
    -- Rims outside, ledge inside
    box(.4, y - 1.8, 20, 2, y, 58, white)
    box(b0, y - 1.6, 20, b1, ledge, g0 + 2, blue)
    box(b0 + .3, ledge, 20.2, b1 - .3, ledge + .12, g0 + 1, light)
  end
  p:box(5.4, y - 1.8, g1 - 1.7, w - 5.4, y, g1, white)
  p:box(b0, y - 1.6, g0, w - b0, ledge, g0 + 3.2, blue)
  p:box(b0 + .3, ledge, g0 + .3, w - b0 - .3, ledge + .12, g0 + 2.9, light)
  -- Rounded corners in front
  for _, side in ipairs({0, 1}) do
    local before
    for i = 0, 6 do
      local a = i * pi / 12
      local r, R = 4, 5.6
      local cx = side == 0 and 6 or w - 6
      local s = side == 0 and -1 or 1
      local z = 57.8
      local function at(q, h) return p:pt(cx + s * q * cos(a), h, z + q * sin(a)) end
      local now = {at(R, y), at(r, y), at(R, y - 1.8), at(4.4, y - 1.8), at(4.4, 0)}
      if before then
        local function quad(a1, a2, a3, a4, c) if side == 1 then a1, a2, a3, a4 = a2, a1, a4, a3 end p.m:solid(a1, a2, a3, a4, c, nil, true) end
        quad(before[2], now[2], now[1], before[1], white)
        quad(before[1], now[1], now[3], before[3], white)
        quad(before[4], now[4], now[5], before[5], porcelain)
      end
      before = now
    end
  end
  -- The panes
  local function pane(x, z, X, Z)
    p.m:pane(p:pt(x, y - .3, z), p:pt(x, y - .3, Z), p:pt(X, y - .3, Z), 0xdcecf5)
    p.m:pane(p:pt(x, y - .3, z), p:pt(X, y - .3, Z), p:pt(X, y - .3, z), 0xdcecf5)
  end
  pane(2, 20, b0, g0 + 3)
  pane(w - b0, 20, w - 2, g0 + 3)
  pane(2, g0 + 3, w - 2, g1 - 1.7)
  local function glint(x, z, length, width)
    p.m:solid(p:pt(x, y, z), p:pt(x + width, y, z), p:pt(x + width - length, y, z + length), p:pt(x - length, y, z + length), white, nil, true)
  end
  glint(31, g0 + 3.5, 10, 2.6)
  glint(35, g0 + 3.5, 10, 1)
  glint(w - 4, 36, 8, 2)
  glint(w - 18, g0 + 3.5, 9, 1.4)
end
local function terminal(p, _, wide)
  -- The nurse's screen, as on Papermon's own counter
  local x = wide * 16 - 112
  p:case(x + 80.4, 0, 22, x + 95.6, 8.7, 43.87, 1.12, ink, 0x9ca4ac)
  p:case(x + 84.5, 8, 23, x + 95.74, 16.33, 40, 1.36, 0x9ca4ac, white)
  p:top(x + 85.1, x + 94.98, 24, 38.89, 16.38, x + 85.21, 25, 9.14, 9.8)
  p:front(x + 85.96, x + 94.68, 9.23, 15.81, 40.09, x + 86, 35, 8.65, 5.25)
end

-- The wall that stands out into the player's house, as high as the one at the back
local function partition(p)
  local high, front = 41, 31.6
  p:foot(8, 17, 21, 34, .5)
  p:box(.4, 0, -.2, 15.6, high, front, 0xadc6b5)
  p:box(0, 0, -.2, 16, 9.4, front + .2, 0x5abdad)
  p:box(0, 0, -.2, 16, 2.6, front + .3, ink)
  p:box(0, high, -14, 16, high + .6, front + .3, 0xe6eff7)
  p:front(0, 16, 0, high, front + .4, 0, 0, 16, 32, 1.12)
end

for _, t in ipairs({'kantopokemoncenter', 'pokemoncenterwhite'}) do
  list[t .. ' 28'] = {wide = 2, high = 2, draw = table_}
  list[t .. ' 39'] = {wide = 1, high = 2, draw = sofa}
end
list['kantopokemoncenter 256'] = {wide = 1, high = 2, foot = 1, draw = plant}
list['pokemoncenterwhite 128'] = {wide = 1, high = 2, foot = 1, draw = plant}
list['pokemoncenterwhite 162'] = {wide = 1, high = 2, foot = 1, draw = plant}
list['pokemoncenterwhite 83'] = {wide = 1, high = 2, foot = 2, wall = {4, 0xC}, draw = plant, around = function() return {{0, 2}} end}
list['kantopokemoncenter 255'] = {wide = 1, high = 1, wall = {0xC}, foot = -1, draw = clock(22.5)}
list['pokemoncenterwhite 191'] = {wide = 1, high = 2, wall = {4, 0xC}, draw = clock(16)}
-- The counter goes by its front's left end, up to the right one (61). The wall is plain behind it, and the healing machine stays.
list['pokemoncenterwhite 57'] = {foot = -3, last = 61, high = 1, draw = function(p, c, wide, name)
  counter(p, c, wide)
  if name(wide - 2, -2) == 'pokemoncenterwhite 44' then terminal(p, c, wide) end
end, around = function(wide, name)
  local out = {}
  for i = 0, wide - 1 do
    local back, behind = name(i, -2), name(i, -1)
    if back ~= 'pokemoncenterwhite 42' and back ~= 'pokemoncenterwhite 43' then
      if back == 'pokemoncenterwhite 41' or back == 'pokemoncenterwhite 45' or back == 'pokemoncenterwhite 44' then out[#out + 1] = {i, -2, 0xC} end
      if behind then out[#out + 1] = {i, -1} end
    end
  end
  return out
end}
list['playershouse 14'] = {wide = 1, high = 1, over = true, draw = function(p)
  p:foot(8, 11.5, 13, 8, .4)
  p:case(2.4, 0, 8, 14, 3.4, 15, .6, ink, porcelain)
  p:top(3.2, 13.2, 8.6, 14.4, 3.46, 3, 9, 10, 4)
  p:front(3.2, 13.2, .7, 3, 15.06, 3, 13, 10, 2)
end}
-- A Gym's statue: a stone ball in a white dish on a plinth with a plaque
local function statue(p)
  p:foot(8, 9, 17, 13, .6)
  p:box(0, 0, 2.6, 16, 1.8, 15, ink)
  p:box(.6, 1.8, 3, 15.4, 13.4, 14.4, 0x7b7b7b)
  p:front(.6, 15.4, 1.8, 13.4, 14.46, .6, 5, 14.8, 9, 1.12)
  p:box(0, 13.4, 2.4, 16, 15.2, 15, 0xdee6e6)
  p:lathe(8, 8.8, 5, 6.8, 15.2, 2.2, 0xdee6e6, 0xb5b5a5, 16)
  local r = 5.8
  for i = 0, 7 do
    local a, b = (i / 8 - .42) * pi, ((i + 1) / 8 - .42) * pi
    if b > pi / 2 then b = pi / 2 end
    local y, Y = 21.4 + r * sin(a), 21.4 + r * sin(b)
    if Y - y > .05 then p:lathe(8, 8.8, r * cos(a), r * cos(b), y, Y - y, i < 3 and 0x7b7b7b or i < 5 and 0x9c9c94 or 0xc6c6bd, 0xe6eeee, 16) end
  end
end
for t, tops in pairs({azaleatowngym = {74}, blackthorngym = {296}, cafe = {134}, cianwoodcitygym = {103},   ecruteaktheater = {113, 197}, sootopolisgym = {54}}) do
  for _, n in ipairs(tops) do list[t .. ' ' .. n] = {wide = 1, high = 2, foot = 1, draw = statue} end
end
-- The flower shop's brick crates. Their blooms reach into the block behind.
local function crate(bloom, dark, light)
  return function(p)
    p:foot(8, 9, 15, 13, .5)
    p:box(.4, 0, 3, 15.6, 7.6, 15.4, 0x7b5a21)
    p:front(.4, 15.6, 0, 7.6, 15.46, .4, 8, 15.2, 8, 1.1)
    p:box(0, 7.6, 2.6, 16, 9, 15.8, 0x4a3929)
    p:box(1.6, 9, 4, 14.4, 9.5, 14.4, 0x429c5a)
    for i, l in ipairs({{3.6, 6.6, 4.4, 0x429c5a}, {12, 7, 5.4, 0x8cef4a}, {4.4, 11.6, 3.6, 0x8cef4a}, {12.4, 12, 2.8, 0x429c5a}, {8, 12.8, 2.4, 0x429c5a}}) do
      p:lathe(l[1], l[2], 1.2, 2, 9.4, l[3] * .5, l[4], l[4], 8)
      p:lathe(l[1], l[2], 2, .3, 9.4 + l[3] * .5, l[3] * .5, l[4], l[4], 8)
    end
    for _, b in ipairs({{6, 7.6, 11.4, 2.9}, {9.8, 10.6, 10.6, 2.7}}) do
      p:lathe(b[1], b[2], b[4] * .55, b[4], b[3], 1.7, dark, bloom, 10)
      p:lathe(b[1], b[2], b[4], b[4] * .8, b[3] + 1.7, 1.6, bloom, bloom, 10)
      p:lathe(b[1], b[2], b[4] * .8, .3, b[3] + 3.3, 1.3, bloom, light, 10)
    end
  end
end
for _, n in ipairs({182, 188, 189, 198}) do list['pokemondaycare ' .. n] = {wide = 1, high = 1, draw = crate(0xf77b84, 0xad4a5a, 0xffa5ad)} end
for _, n in ipairs({183, 190, 191, 197}) do list['pokemondaycare ' .. n] = {wide = 1, high = 1, draw = crate(0xf7de4a, 0xb58c21, 0xffff8c)} end
for _, n in ipairs({174, 175}) do list['pokemondaycare ' .. n] = {wide = 1, high = 1, draw = function() end} end
for _, n in ipairs({192, 193}) do list['pokemondaycare ' .. n] = {wide = 1, high = 1, wall = {10}, draw = function() end} end
-- A lift's door: the posts and the lamps above stand out from the wall, the doors stay back in it. `base` is the picture's row where the
-- wall meets the floor, `foot` where the posts end, `lamps` the rows of the piece above, `scale` the wall's height for each row.
local function lift(base, foot, lamps, scale, body, cap)
  return function(p)
    local z, Z = base, base + 3.4
    local high, top = (base - lamps[2]) * scale, (base - lamps[1]) * scale
    for _, x in ipairs({9, 33}) do
      p:box(x, 0, z, x + 6, high, Z, body)
      p:front(x, x + 6, 0, high, Z + .06, x, lamps[2], 6, foot - lamps[2], 1.1)
    end
    p:box(8, high, z, 40, top, Z + 1, cap)
    p:front(8, 40, high, top, Z + 1.06, 8, lamps[1], 32, lamps[2] - lamps[1], 1.12)
  end
end
list['departmentstore 12'] = {wide = 3, high = 1, foot = -1, on = true, draw = lift(32, 32, {8, 14}, 1.0, 0x7b5a31, 0x73737b)}
list['goldenrodundergroundstorage 34'] = {wide = 3, high = 1, on = true, draw = lift(32, 32, {8, 14}, 1.46, 0x9c5a42, 0xc6bdd6)}
list['goldenrodundergroundtunnel 82'] = {wide = 3, high = 1, on = true, draw = lift(16, 22, {-6, 2}, 1.28, 0x7b5a31, 0x73737b)}
-- The Reception Gate's walls turn towards the hall at a slant. The picture is the straight wall's beside it.
local function slant(side)
  return function(p)
    local high, thick = 41, 4
    local x, X, u = 0, 16, -16
    local z, Z = 48, 32
    if side == 1 then z, Z, u = 32, 48, 16 end
    p:plane(p:pt(x, high, z), p:pt(X, high, Z), p:pt(X, 0, Z), p:pt(x, 0, z), u, 16, 16, 32, 1.04)
    local a, b, c, d = p:pt(x, high, z - thick), p:pt(X, high, Z - thick), p:pt(X, high, Z), p:pt(x, high, z)
    p.m:solid(a, b, c, d, 0xf4f4f0, nil, true)
    local e = side == 1 and x or X
    local w = side == 1 and z or Z
    p.m:solid(p:pt(e, high, w - thick), p:pt(e, high, w), p:pt(e, 0, w), p:pt(e, 0, w - thick), 0xd6d6ce, nil, true)
  end
end
list['pokemoncenterwhite 32'] = {wide = 1, high = 3, crossing = true, draw = slant(-1)}
list['pokemoncenterwhite 38'] = {wide = 1, high = 3, crossing = true, draw = slant(1)}
-- Mahogany Town's shop: a cupboard whose front is its picture from row `top` to row `base`, and the counter behind the shelves
local function cupboard(first, top, base, depth)
  return function(p)
    local high = (base - top) * 1.28
    p:foot(8, base - depth / 2, 16, depth, .5)
    p:box(0, 0, base - depth, 16, high, base, 0x84735a)
    p:front(0, 16, 0, high, base + .06, 0, top, 16, base - top, 1.1)
    p:top(0, 16, base - depth, base, high + .06, 0, first, 16, top - first, 1.12)
  end
end
for _, n in ipairs({49, 50, 51}) do list['house2 ' .. n] = {wide = 1, high = 2, draw = cupboard(0, 7, 24, 12)} end
list['house2 48'] = {wide = 1, high = 3, draw = cupboard(8, 16, 40, 13)}
list['house2 17'] = {wide = 1, high = 2, draw = function(p)
  p:foot(8, 24, 16, 40, .5)
  p:box(.6, 0, 6, 15.4, 21.7, 44, 0x84735a)
  p:top(.6, 15.4, 6, 44, 21.76, .6, 0, 14.8, 32, 1.12)
end}
-- The Champion's fangs, two in a column. The second one's tip is painted on the first one's plinth.
for n, finish in pairs({[335] = 'right', [356] = 'left'}) do
  list['pokemonleague ' .. n] = {wide = 1, high = 5, draw = function(p)
    for _, z in ipairs({2, 4}) do
      local q = module('parts').at(p.m, p.g, p.x, p.z + z, p.u, p.v + z - 1.5)
      q:foot(8, 8, 14, 13, .64)
      module('league').art.dragon_fang(q, {finish = finish})
    end
  end}
end
-- The Rocket Hideout's white table against a wall, with or without a computer
list['goldenrodundergroundrocket 48'] = {wide = 3, high = 3, wall = {17}, draw = function(p, _, _, name)
  local top = 11
  p:foot(24, 31, 46, 18, .55)
  for _, x in ipairs({3, 42}) do for _, z in ipairs({23, 37}) do p:box(x, 0, z, x + 3, top - 2.4, z + 3, 0x73737b) end end
  p:box(1, top - 2.4, 21.6, 47, top, 41, 0x52526b)
  p:box(1, top, 21.6, 3.4, top + .5, 41, 0xd69c21)
  p:box(44.6, top, 21.6, 47, top + .5, 41, 0xd69c21)
  p:box(3.4, top, 21.6, 44.6, top + .4, 41, 0xf7f7f7)
  for i = 0, 5 do p:box(3.4, top + .4, 23.4 + i * 3, 44.6, top + .46, 24.2 + i * 3, 0xd6d6de) end
  if name(1, 0) ~= 'goldenrodundergroundrocket 314' then return end
  local y = top + .5
  p:case(19, y, 27, 30, y + 2, 34, .8, ink, 0xc6c6bd)
  p:case(17, y + 2, 25.5, 31.4, y + 14.4, 34, 1, ink, 0xe6e6de)
  p:front(17.4, 31, y + 2.6, y + 14, 34.1, 17.4, 9.5, 13.6, 9.6, 1.14)
  p:front(19, 30, y + .1, y + 2, 34.1, 19, 20, 11, 3, 1.14)
  p:case(33, y, 25.5, 39.6, y + 16, 35, .8, ink, 0xe7f7f7)
  p:front(33.2, 39.4, y + .4, y + 15.6, 35.1, 33, 11.5, 6.4, 12.4, 1.14)
end}
-- The hideout's cat statues, with their backs to a wall
list['goldenrodundergroundrocket 32'] = {wide = 1, high = 3, foot = 2, wall = {9, 17}, draw = function(p)
  local stone, dark, pale = 0x7b7b7b, 0x52526b, 0xb5b5a5
  p:foot(8, 9, 17, 13, .6)
  p:box(.4, 0, 2, 15.6, 1.4, 15.2, dark)
  p:box(1, 1.4, 2.4, 15, 13.4, 14.8, stone)
  p:front(1, 15, 1.4, 13.4, 14.86, 1, 4.6, 14, 10, 1.12)
  p:box(.4, 13.4, 2, 15.6, 15, 15.2, pale)
  p:lathe(8, 8.6, 5.4, 5.8, 15, 2, 0x8c8c84, pale, 14)
  require('shapes').pictured(p, 8, 8.6, 7.5, {{5.8, 16.6, -.6}, {6.7, 19, -3.2}, {6.8, 21.6, -5.6}, {6, 24.4, -8}, {4, 26.4, -10}, {.05, 27.2, -11.4}})
  for _, s in ipairs({-1, 1}) do p:lathe(8 + s * 4.4, 8, 2, .2, 24, 5, 0x8c8c84, pale, 6) end
  for i, q in ipairs({{8, 24.5}, {9, 27.5}, {9.6, 30.5}, {8.6, 33}, {6.4, 34}, {4.6, 32.4}, {5.2, 30.4}}) do
    p:box(q[1] - 1.3, q[2] - 1.7, 2.6, q[1] + 1.3, q[2] + 1.7, 5.2, i % 2 == 0 and 0x9c9c94 or pale)
  end
end}
-- A sliding gate between two walls: its posts as high as they are, its green panes a little back
list['johtobuilding 435'] = {wide = 3, high = 2, foot = 1, draw = function(p, _, _, name)
  -- Lower where the walls beside it have a steel lid
  local lid = name(-1, 0) or ''
  local high, post, dark = (lid:find(' 38[23]$') and 1.45 or module('partitions').height) * 16, 0xb5b5a5, 0x52526b
  for _, x in ipairs({0, 40}) do
    p:box(x, 0, 3.6, x + 8, high, 16, post)
    p:box(x + (x == 0 and 7 or 0), 0, 3.4, x + (x == 0 and 8 or 1), high, 16.1, dark)
    p:box(x, high, 3.4, x + 8, high + 1.3, 16.6, 0xf4f4f0)
  end
  p:box(8, 0, 7, 40, 2.4, 13, 0x737373)
  for i = 0, 3 do
    local x = 8 + i * 8
    p:front(x, x + 8, 2.4, high - 5, 11.6, x, -11, 8, 22, 1.1)
    p:box(x, 2.4, 8.4, x + 8, high - 5, 11.5, 0x4a7369)
  end
  p:box(8, high - 5, 7.6, 40, high - 3, 12.4, 0xced6d6)
  p:foot(24, 10, 44, 12, .5)
end}
-- A short wall that runs towards the front, seen from above
list['goldenrodundergroundrocket 374'] = {wide = 1, high = 1, draw = function(p)
  local high = module('partitions').voidHeight * 16
  p:box(0, 0, 0, 16, high, 16, 0xb5b5a5)
  p:top(0, 16, 0, 16, high + .05, 0, 0, 16, 16, 1.02)
end}
-- The clipped bushes in Azalea's Gym. A block can hold the foot of one and the top of the next.
local function clipped(dark, body, bright)
  return function(p)
    p:foot(8, 9, 14, 12, .5)
    p:lathe(8, 9, 1.4, 1.4, 0, 3, 0x73523a, 0x73523a)
    for i, t in ipairs({{5, 7.2, 2.4, 3.6, dark}, {7.2, 6.6, 6, 4.4, body}, {6.8, 5.4, 10.4, 4.4, body}, {5.6, 3, 14.8, 3.8, bright}}) do
      p:lathe(8, 9, t[1], t[2], t[3], t[4], t[5], i == 4 and bright or body, 14)
    end
    p:lathe(8, 9, 3, .4, 18.6, 1.4, bright, bright, 14)
  end
end
for _, n in ipairs({69, 78, 80}) do list['azaleatowngym ' .. n] = {wide = 1, high = 1, draw = clipped(0x297b7b, 0x31bdad, 0x42e6bd)} end
list['azaleatowngym 109'] = {wide = 1, high = 1, draw = clipped(0x4a9c5a, 0x73ce5a, 0x94ef4a)}
-- The big one stands on its roots
list['azaleatowngym 102'] = {wide = 2, high = 3, draw = function(p)
  local dark, body, bright = 0x429c52, 0x73ce5a, 0xa5f75a
  p:foot(16, 36, 34, 26, .55)
  for i = 0, 6 do
    local a = i / 7 * 2 * math.pi + .3
    p:lathe(16 + 7 * sin(a), 35 + 6 * cos(a), 2.6, 1.4, 0, 4.5, 0xe68c63, 0xe68c63, 7)
  end
  local rings = {{8, 3}, {12.6, 7}, {15.2, 12}, {15.6, 17}, {14, 23}, {10.8, 28}, {6.4, 32}, {.3, 34}}
  for i = 1, #rings - 1 do
    local a, b = rings[i], rings[i + 1]
    p:lathe(16, 34, a[1], b[1], a[2], b[2] - a[2], i < 2 and dark or i < 5 and body or bright, bright, 18)
  end
end}
for _, n in ipairs({67, 77, 108}) do list['azaleatowngym ' .. n] = {wide = 1, high = 1, draw = function() end} end
for t, tops in pairs({cafe = {42}, johtobikeshop = {20}, departmentstore = {62}, pokemondaycare = {48, 49}}) do
  for _, n in ipairs(tops) do list[t .. ' ' .. n] = {wide = 1, high = 2, foot = 1, free = true, draw = plant} end
end
-- The lighthouse's top floor has glass in its outer wall
for _, n in ipairs({330, 331}) do
  list['lighthouse ' .. n] = {wide = 1, high = 1, on = true, draw = function(p) p:front(0, 16, 11, 43, 32.1, 0, 0, 16, 32, 1.08) end}
end
-- The Radio Tower's counter, a cabinet at each end
list['goldenrodundergroundrocket 87'] = {wide = 10, high = 2, around = function()
  local row = {}
  for i = 0, 9 do row[i + 1] = {i, -1} end
  return row
end, draw = function(p)
  local dark, high = 0x52526b, 10
  -- Rows of the picture from the corner of the block at its left end: the lid from v to V, the front under it
  local function part(x, X, v, V)
    local z, Z = v + high, V + high
    p:box(x, 0, z, X, high - .1, Z - .1, dark)
    p:top(x, X, z, Z, high, x, v, X - x, V - v, 1.05)
    p:front(x, X, 0, high, Z, x, V, X - x, high, 1.1)
  end
  part(16, 144, -3, 7)
  part(.5, 15.5, -3, 22)
  part(144.5, 159.5, -3, 22)
end}
-- The bed in the lighthouse's lamp room stands between two blocks
list['lighthouse 334'] = {wide = 2, high = 2, draw = function(p) module('worktops').bed(module('parts').at(p.m, p.g, p.x + .5, p.z, p.u + .5, p.v), 'bed') end}
list['playershouse 24'] = {wide = 1, high = 4, foot = 2, wall = {168 - 640, 176 - 640}, draw = partition}
list['houselab 204'] = {wide = 1, high = 2, wall = {168 - 640, 176 - 640}, draw = clock(16)}
-- The dining table with an open book on it
list['houselab 133'] = {wide = 2, high = 2, rug = 0x12c, draw = function(p)
  local h = module('domestic').tableSet(p)
  p:case(8, h, 3, 24, h + 1.5, 16.5, .4, 0xc55a4a)
  p:top(8, 24, 3, 16.5, h + 1.55, 8, 3, 16, 11, 1.07)
end}
-- The cut corners of the League's lobby are floor
for _, n in ipairs({33, 34}) do list['pokemoncenterwhite ' .. n] = {wide = 1, high = 1, map = 'JO_INDIGO_PLATEAU_POKEMON_CENTER', draw = function() end} end
for _, n in ipairs({139, 140}) do list['johtobuilding ' .. n] = {wide = 1, high = 2, foot = 1, draw = plant} end
list['trainerschool 1'] = {wide = 1, high = 2, foot = 1, draw = plant}
list['trainerschool 2'] = {wide = 1, high = 2, foot = 1, draw = plant}
list['johtobuilding 172'] = {wide = 1, high = 2, wall = {168 - 640, 176 - 640}, draw = clock(16), unless = 'kurtshouse'}
return list, {sofa = sofa, plant = plant}
end
