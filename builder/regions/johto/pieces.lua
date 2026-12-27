-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Models for the rows of `things.lua` that name one. Each gets the parts from the north-west corner of its thing, the thing, a function
-- that tells a cell's block and one that tells the colour of a pixel of its picture. Measures are pixels.
return function(module)
local G = module('geometry')
local ink, slate, blue, orange = 0x52526a, 0x838393, 0xbdc5d5, 0xde8b31
local green, edge, glint = 0x299c62, 0x396a52, 0x5acd73
local loop = G.lathe({{2, -.8}, {3.8, -.8, 'edge'}, {3.8, .8}, {2, .8, 'edge'}, {2, -.8}}, 8)
local enamel = {body = green, edge = edge}
local pictured = require('shapes').pictured
local R = {}

-- One side of a railing, from a to b, with the middle of its kerb at c
local function run(p, side, a, b, c)
  local function bar(l, y, t, r, Y, f, colour)
    if side then p:box(c + t, y, l, c + f, Y, r, colour) else p:box(l, y, c + t, r, Y, c + f, colour) end
  end
  bar(a, 6, -1.5, b, 8, 1.5, edge)
  bar(a, 8, -1.5, b, 9, 1.5, green)
  bar(a, 9, -1, b, 10, 1, glint)
  bar(a, 21, -1.75, b, 22, 1.75, ink)
  bar(a, 22, -1.75, b, 24, 1.75, green)
  bar(a, 24, -1.75, b, 25, 1.75, edge)
  bar(a, 25, -1, b, 25.25, 1, glint)
  local n = math.max(1, math.floor((b - a) / 16 + .5))
  for i = 1, n do
    local x = a + (b - a) * (i - .5) / n
    for _, u in ipairs({x - 4.25, x + 4.25}) do
      bar(u - 1, 10, -1, u + 1, 21, 1, edge)
      bar(u - .5, 10, -1.05, u + .5, 21, 1.05, green)
    end
    p:shape(loop, enamel, {side and c or x, 15, side and x or c, pitch = math.pi / 2, yaw = side and math.pi / 2 or 0})
  end
end
-- A railing on a kerb round a rectangle, given by the outside of the kerb
local function fence(p, l, t, r, f, wide)
  local function kerb(a, b, c, d)
    p:box(a, 0, b, c, 2, d, ink)
    p:box(a, 2, b, c, 6, d, slate)
    p:box(a, 6, b, c, 6.5, d, blue)
  end
  kerb(l, t, r, t + wide)
  kerb(l, f - wide, r, f)
  kerb(l, t + wide, l + wide, f - wide)
  kerb(r - wide, t + wide, r, f - wide)
  local h = wide / 2
  run(p, false, l + h + 2, r - h - 2, t + h)
  run(p, false, l + h + 2, r - h - 2, f - h)
  run(p, true, t + h + 2, f - h - 2, l + h)
  run(p, true, t + h + 2, f - h - 2, r - h)
  for _, x in ipairs({l + h, r - h}) do for _, z in ipairs({t + h, f - h}) do
    p:box(x - 2, 6.5, z - 2, x + 2, 25, z + 2, edge)
    p:box(x - 1, 25, z - 1, x + 1, 25.25, z + 1, glint)
  end end
end
-- The roof of Goldenrod's Department Store. Its railing is the one on the roof of Celadon's.
function R.edge(p, t)
  fence(p, 0, 8, (t.x1 - t.x0 + 1) * 16, (t.z1 - t.z0 + 1) * 16, 14)
end

-- The front of the store, straight down from the roof's edge
function R.front(p, t)
  for _, at in ipairs(t.cells) do
    local x, y = (at[1] - t.x0) * 16, (at[2] - t.z0) * 16
    p:front(x, x + 16, -y - 16, -y, 0, x, y, 16, 16, 1, 8)
  end
end

-- A boulder of two by two cells: Papermon's cut stone, with its own picture on it
local rock
function R.boulder(p)
  rock = rock or require('shapes').lumps({{15.4, 15.2, 30, 40, 15.6, 15.5, 26, 27}, {23, 21.6, 17, 21, 23, 23, 14, 13}, {8, 22, 16, 17, 8, 23.5, 12, 11}})
  module('instances').place(p.g, rock, p.x, 0, p.z, 1, 1, 1, p.u, p.v, 1.04)
  p:foot(16, 18, 32, 28, .6)
end
-- The big rocks in the sea: round, with their picture draped over them from the front
function R.searock(p, t, block)
  local n, rings = 20, {{1, 0}, {.96, 3}, {.84, 9}, {.64, 15}, {.42, 19.6}, {.2, 23}, {0, 24.4}}
  for _, at in ipairs(t.cells) do
    local name = block(at[1], at[2])
    if name:match(' 475$') or name:match('^cianwoodcity 19[24]$') then
      local X, Z = (at[1] - t.x0) * 16 + 15.6, (at[2] - t.z0) * 16 + 18
      local function corner(ring, i)
        local a = i * 2 * math.pi / n
        local r, y = ring[1] * (1 + .035 * math.sin(3 * a + 1)), ring[2]
        local x, z = r * 14.8 * math.sin(a), r * 11.6 * math.cos(a)
        -- The picture shows the rock from the south and above, and narrows towards its top
        local v = 30.4 - y * .8 - (11.6 - z) * .75
        local half = math.min(14, 1.5 + v * .72)
        return p:pt(X + x, y, Z + z), p.u + (X + math.max(-half, math.min(half, x))) / 16, p.v + (Z - 18 + math.max(1.5, v)) / 16
      end
      local u, v = p.u + X / 16, p.v + (Z - 18) / 16
      local all = {u - 1, v, u + 1, v + 2}
      p:foot(X, Z, 31, 25, .5)
      -- Foam along the waterline, as Papermon's own rocks in the sea have it. The same rock stands on land too.
      local sea = 0
      for j = 0, 1 do for _, i in ipairs({-1, 2}) do
        if module('water').wet(p.g:behavior(at[1] + i, at[2] + j)) then sea = sea + 1 end
        if module('water').wet(p.g:behavior(at[1] + j, at[2] + i)) then sea = sea + 1 end
      end end
      if sea > 4 then for i = 0, n - 1 do
        local function foam(j, r)
          local a = j * 2 * math.pi / n
          r = r * (1 + .035 * math.sin(3 * a + 1))
          return p:pt(X + r * 14.8 * math.sin(a), .15, Z + r * 11.6 * math.cos(a))
        end
        p.m:quad(foam(i, .98), foam(i, 1.09), foam(i + 1, 1.09), foam(i + 1, .98), 0, 0, 1, 1, 1, nil, 13)
      end end
      for k = 1, #rings - 1 do for i = 0, n - 1 do
        local a, au, av = corner(rings[k + 1], i)
        local b, bu, bv = corner(rings[k + 1], i + 1)
        local c, cu, cv = corner(rings[k], i + 1)
        local d, du, dv = corner(rings[k], i)
        if k < #rings - 1 then p.m:tri(a, b, c, au, av, bu, bv, cu, cv, 1.04, nil, 10, all) end
        p.m:tri(a, c, d, au, av, cu, cv, du, dv, 1.04, nil, 10, all)
      end end
    end
  end
end
local stone
function R.pondstone(p)
  stone = stone or require('shapes').lumps({{8.2, 8, 14, 15, 8.2, 8, 7, 7}, {4.8, 11, 8, 8, 5, 11.4, 4.2, 4}})
  module('instances').place(p.g, stone, p.x, 0, p.z, 1, 1, 1, p.u, p.v, 1.04)
  p:foot(8, 9, 15, 13, .5)
end
-- The same stone in the sea, with foam round it
function R.seastone(p)
  R.pondstone(p)
  local function foam(i, r)
    local a = i * math.pi / 8
    return p:pt(8.2 + r * 7.2 * math.sin(a), .15, 8.4 + r * 7.4 * math.cos(a))
  end
  for i = 0, 15 do p.m:quad(foam(i, .98), foam(i, 1.12), foam(i + 1, 1.12), foam(i + 1, .98), 0, 0, 1, 1, 1, nil, 13) end
end
-- Which end of a low ledge a block is: the left or the right
local ends = {['cavegray 60'] = 1, ['cavegray 233'] = 1, ['cavegray 253'] = 1, ['cavegray 61'] = 2, ['cavegray 254'] = 2}
-- The top of a rock in a room, level with its rim, and whoever stands on it
function R.top(p, t)
  -- The rim's picture lies as far to the front as it's high
  local y, x0, x1, z0, z1 = .62, t.x0 - .3, t.x1 + 1.2, t.z0, t.z1 + 1.625
  p.m:quad({x0, y, z0}, {x1, y, z0}, {x1, y, z1}, {x0, y, z1}, x0, z0 - y, x1 - x0, z1 - z0, 1.05, nil, 10)
  for _, at in ipairs(t.cells) do
    local x, z = at[1], at[2]
    p.g.propHeights = p.g.propHeights or {}
    p.g.propHeights[p.g.key(x, z)] = y
  end
end
-- A low ledge in a cave: a rounded rim of rock with its own picture in front
function R.ledge(p, t, block)
  for _, at in ipairs(t.cells) do
    local x, z = (at[1] - t.x0) * 16, (at[2] - t.z0) * 16
    local tip = ends[block(at[1], at[2])]
    local a, b = tip == 1 and 2 or 0, tip == 2 and 14 or 16
    -- From the ground behind it up over its back and down its front: how far south, how high, the row of the picture
    local line = {{9.5, 0, 10}, {10.4, 4.2, 9.6}, {11.8, 5.6, 9.2}, {13.4, 5.2, 10.4}, {14.8, 3, 13}, {15.4, 0, 15.6}}
    local light = {.8, 1.02, 1.12, 1.06, .96}
    -- Where the ground behind is higher, it runs on to the rim
    local back, front = p.g:at(at[1], at[2] - 1), p.g:at(at[1], at[2] + 1)
    local low = front and front.plate or 0
    local up = math.max(low, back and back.plate or 0)
    if up > low then
      local h = up * 16
      line = {{10, h, 9.4}, {11.6, h + .9, 9.8}, {13.4, h * .72 + low * 4.5, 11.6}, {14.8, h * .36 + low * 10.2, 13.8}, {15.4, low * 16, 15.8}}
      light, a, b = {1.1, 1.06, .98, .92}, 0, 16
      p.m:floor(at[1], at[2], 1, 10.1 / 16, up, at[1], at[2])
    end
    if low > 0 then
      if up == low then for _, q in ipairs(line) do q[2] = q[2] + low * 16 end end
      p.m:floor(at[1], at[2], 1, 1, low, at[1], at[2])
    end
    for i = 1, #line - 1 do
      local q, r = line[i], line[i + 1]
      local u, v = p.u + x / 16, p.v + z / 16
      local A, B = p:pt(x + a, q[2], z + q[1]), p:pt(x + b, q[2], z + q[1])
      local C, D = p:pt(x + a, r[2], z + r[1]), p:pt(x + b, r[2], z + r[1])
      p.m:tri(A, B, C, u + a / 16, v + q[3] / 16, u + b / 16, v + q[3] / 16, u + a / 16, v + r[3] / 16, light[i], nil, 21)
      p.m:tri(B, D, C, u + b / 16, v + q[3] / 16, u + b / 16, v + r[3] / 16, u + a / 16, v + r[3] / 16, light[i], nil, 21)
    end
    p:foot(x + (a + b) / 2, z + 14, b - a, 6, .4)
  end
end

-- National Park's fountains are Papermon's own, with its moving water: the one in the round basin and the one that stands in a pool.
-- `size` makes one smaller round its foot, at x and z.
local function fountain(p, make, x, z, size, high)
  local first, X, Z = #p.m.vertices, p.x + x / 16, p.z + z / 16
  module('fountains')[make](p.m, p.g, X - .5, Z - (make == 'garden' and 1.01 or 1.85))
  for i = first + 1, #p.m.vertices do
    local v = p.m.vertices[i]
    v[1], v[2], v[3] = X + (v[1] - X) * size, v[2] * high, Z + (v[3] - Z) * size
    -- A drop also knows the place it leaves from
    if v[9] == 32 then v[13], v[14] = X + (v[13] - X) * size, Z + (v[14] - Z) * size end
  end
end
function R.jet(p) fountain(p, 'lobby', 16, 24, 1, 1.25) end
function R.basin(p) fountain(p, 'garden', 16, 30, .82, 1) end
-- A temple's lantern: a round foot, a bowl with the light in it and a wide cap. It stands on the lower of its two blocks.
local feet = {}
for _, f in ipairs({'bellchimetrail 90', 'bellchimetrail 275', 'bellchimetrail 278', 'blackthorn 32', 'blackthorn 33', 'ecruteakcity 15',
  'ecruteakcity 90', 'ecruteakcity 101', 'ecruteakcity 324', 'violetcity 103', 'violetcity 119', 'violetcity 135', 'violetcity 151',
  'violetcity 167', 'violetcity 183', 'violetcity 199', 'violetcity 207', 'violetcity 223', 'violetcity 262', 'violetcity 270',
  'ruinsofalphoutside 177', 'ruinsofalphoutside 181', 'safarizonejohto 59'}) do feet[f] = true end
function R.lantern(p, t, block)
  local navy, tan, sand, gold, brown = 0x424a6b, 0xd6b56b, 0xe6cd94, 0xad944a, 0xa57b19
  local shadow, stone, pale = 0x636b7b, 0xa59ca5, 0xc5b5bd
  for _, at in ipairs(t.cells) do
    if feet[block(at[1], at[2])] then
      local x, z = (at[1] - t.x0) * 16 + 8, (at[2] - t.z0) * 16 + 8.5
      p:foot(x, z + .5, 14, 12, .55)
      p:lathe(x, z, 6.3, 6.6, 0, 1, navy, navy, 16)
      p:lathe(x, z, 6.4, 6.4, 1, 1.6, gold, gold, 16)
      p:lathe(x, z, 6.4, 5.4, 2.6, 2.4, tan, sand, 16)
      p:lathe(x, z, 4.2, 3.6, 5, 1.6, brown, brown, 16)
      p:lathe(x, z, 3.8, 5.8, 6.6, 1.8, gold, navy, 16)
      p:lathe(x, z, 4.7, 4.9, 8.4, 4.4, 0xd67310, brown, 16)
      for _, q in ipairs({{-4, -4}, {4, -4}, {-4, 4}, {4, 4}}) do
        p:box(x + q[1] - .9, 8, z + q[2] - .9, x + q[1] + .9, 12.8, z + q[2] + .9, gold)
      end
      p:box(x - 6.6, 12.8, z - 6, x + 6.6, 13.8, z + 6, navy)
      p:box(x - 7, 13.8, z - 6.4, x + 7, 15.2, z + 6.4, shadow)
      p:box(x - 6.6, 15.2, z - 6, x + 6.6, 15.8, z + 6, stone)
      -- The cap rises to a small knob
      local a, b, h, H = {6.6, 6}, {2.2, 2}, 15.8, 18.6
      local function c(r, i, j, y) return p:pt(x + r[1] * i, y, z + r[2] * j) end
      local m = p.m
      m:solid(c(b, -1, 1, H), c(b, 1, 1, H), c(a, 1, 1, h), c(a, -1, 1, h), pale, 1.08)
      m:solid(c(b, 1, 1, H), c(b, 1, -1, H), c(a, 1, -1, h), c(a, 1, 1, h), stone, .98)
      m:solid(c(b, 1, -1, H), c(b, -1, -1, H), c(a, -1, -1, h), c(a, 1, -1, h), stone, .9)
      m:solid(c(b, -1, -1, H), c(b, -1, 1, H), c(a, -1, 1, h), c(a, -1, -1, h), stone, 1.02)
      p:box(x - 2.2, H - .1, z - 2, x + 2.2, H + 1.3, z + 2, 0x846bad)
      p:box(x - 1.5, H + 1.3, z - 1.4, x + 1.5, H + 2, z + 1.4, pale)
    end
  end
end

-- The Dragon's Den: the wooden posts round the shrine, the dragons between them and the shrine itself
local function post(p, x, z)
  p:foot(x + .6, z + .4, 6, 5, .45)
  p:lathe(x, z, 2.9, 2.9, 0, 9.4, 0x84633a, 0x6b4a39, 10)
  p:lathe(x, z, 2.9, 2.2, 9.4, .8, 0x6b4a39, 0xc59c73, 10)
end
local posts = {['cavedragonsden 197'] = {{12, 14}}, ['cavedragonsden 199'] = {{4, 14}}, ['cavedragonsden 198'] = {{4, 14}, {12, 14}},
  ['cavedragonsden 211'] = {{4, 14}, {12, 14}}, ['cavedragonsden 212'] = {{4, 14}, {12, 14}},
  ['cavedragonsden 205'] = {{12, 6}, {12, 14}}, ['cavedragonsden 207'] = {{4, 6}, {4, 14}},
  ['cavedragonsden 213'] = {{12, 6}, {12, 14}}, ['cavedragonsden 215'] = {{4, 6}, {4, 14}}}
function R.palisade(p, t, block)
  for _, at in ipairs(t.cells) do
    for _, q in ipairs(posts[block(at[1], at[2])] or {}) do post(p, (at[1] - t.x0) * 16 + q[1], (at[2] - t.z0) * 16 + q[2] - 2.6) end
  end
end
function R.none() end
function R.dragon(p)
  local dark, stone = 0x4a4a52, 0x7b7b84
  p:foot(8, 24, 18, 14, .6)
  p:box(0, 0, 17, 16, 1.4, 31, dark)
  p:box(.5, 1.4, 17.4, 15.5, 11.6, 30.6, stone)
  p:front(.5, 15.5, 1.4, 11.6, 30.66, .5, 21, 15, 10, 1.12)
  p:box(0, 11.6, 17, 16, 13, 31, 0x94a5b5)
  pictured(p, 8, 24, 8, {{6.4, 13, 19}, {6.8, 16, 16}, {6.4, 19.5, 12}, {5.4, 22.5, 9}, {5.6, 25.5, 6}, {4.8, 28.4, 3}, {.05, 29.6, 2}})
  for _, s in ipairs({-1, 1}) do
    p:lathe(8 + s * 4.6, 23, 1.3, .2, 27, 4.6, 0x94a5b5, 0xcedeef, 6)
    p:lathe(8 + s * 4.8, 27.6, 2, 1.6, 13, 3, 0x94a5b5, 0xcedeef, 8)
  end
end
-- `houses.lua` measures from the front of a house backwards. This gives its models the parts they ask for.
local function housed(p, deep)
  local q = {}
  function q.v(x, y, d) return p:pt(x, y, deep - d) end
  function q.box(x, y, d, X, Y, D, c, l) p:box(x, y, deep - D, X, Y, deep - d, c, l) end
  function q.skin(a, b, c, d, u, v, w, h, l, kind) p.m:quad(a, b, c, d, p.u + u / 16, p.v + v / 16, w / 16, h / 16, l or 1, nil, kind or 10) end
  function q.solid(a, b, c, d, colour, l) p.m:solid(a, b, c, d, colour, l) end
  function q.tri(a, b, c, u, v, U, V, s, t, l)
    p.m:tri(a, b, c, p.u + u / 16, p.v + v / 16, p.u + U / 16, p.v + V / 16, p.u + s / 16, p.v + t / 16, l, nil, 10)
  end
  function q.front(x, y, d, X, Y, u, v, w, h, l, kind) q.skin(q.v(x, Y, d), q.v(X, Y, d), q.v(X, y, d), q.v(x, y, d), u, v, w, h, l, kind) end
  function q.bounds() end
  return q
end
function R.shrine(p)
  p:foot(56, 56, 112, 100, .6)
  require('shapes').models.shrine(housed(p, 112), {})
  -- The red lanterns under the eave
  for _, x in ipairs({4.4, 18.6, 42.6, 69.4, 93.4, 107.6}) do
    p:box(x - .3, 27, 107.7, x + .3, 32, 108.3, 0x5a5a73)
    p:lathe(x, 108, 1.4, 2.9, 21.6, 1.6, 0xbd4a5a, 0xbd4a5a, 10)
    p:lathe(x, 108, 2.9, 2.9, 23.2, 2, 0xf7735a, 0xf7735a, 10)
    p:lathe(x, 108, 2.9, 1.3, 25.2, 1.6, 0xe65a5a, 0x5a5a73, 10)
  end
  post(p, 4, 107.4)
  post(p, 108, 107.4)
end
-- A street lamp on its foot at x and z
local function lamp(p, x, z, light)
  local post, dark, pale = 0x6b7b94, 0x424a5a, 0x5a6373
  p:foot(x, z + 1, 9, 7, .5)
  p:lathe(x, z, 3.2, 2.8, 0, 4, dark, pale, 8)
  p:lathe(x, z, 1.7, 1.5, 4, 22, post, post, 8)
  p:lathe(x, z, 2.8, 2.8, 24, 1.6, dark, pale, 8)
  p:lathe(x, z, 2.4, 4.4, 25.6, 7.4, light, light, 8)
  p:lathe(x, z, 5.2, 4.8, 33, 1.2, dark, dark, 10)
  p:lathe(x, z, 4.8, 1.8, 34.2, 2.6, pale, 0x73849c, 10)
  p:lathe(x, z, 1.2, .3, 36.8, 2, dark, dark, 8)
end
-- National Park's lamps stand on the block with their foot. The ones above it in the picture are ground.
function R.lamp(p, t, block)
  for _, at in ipairs(t.cells) do
    local name = block(at[1], at[2])
    local x, z = (at[1] - t.x0) * 16 + 8, (at[2] - t.z0) * 16 + 10
    if name == 'nationalpark 107' then
      lamp(p, x, z, 0xffe7ad)
    elseif name == 'nationalpark 91' then
      p:case(x - 2, 0, z - 6, x + 2, 11, z - 2, 1, 0x7b8494, 0xdedee7)
    end
  end
end
-- Olivine City's small stone lighthouses, with the end of the sea wall beside them
function R.beacon(p, t, block)
  local navy, grey, stone, pale, white = 0x424a6b, 0x7b7b84, 0xadbdce, 0xcedeef, 0xf7f7ff
  local west = block(t.x0, t.z0) == 'olivinecity 155'
  local x, z = 16, 36
  p:foot(x, z + 1, 28, 22, .55)
  p:box(4, 0, 26, 28, 4, 46, grey)
  p:box(4, 4, 26, 28, 5, 46, navy)
  p:box(5, 5, 27, 27, 5.6, 45, pale)
  p:lathe(x, z, 7.8, 7.6, 5.6, 1, navy, navy, 20)
  p:lathe(x, z, 7.5, 7.5, 6.6, 2.6, stone, stone, 20)
  p:lathe(x, z, 7.6, 7.6, 9.2, 2.2, 0xde6b63, 0xde6b63, 20)
  p:lathe(x, z, 7.5, 7.3, 11.4, 5.6, stone, pale, 20)
  p:lathe(x, z, 5.2, 4.8, 17, 7, 0x94a5b5, stone, 16)
  p:lathe(x, z, 5.4, 7.6, 24, 1.6, navy, navy, 20)
  p:lathe(x, z, 7.6, 7.9, 25.6, 1.8, grey, grey, 20)
  p:lathe(x, z, 7.9, 6.6, 27.4, 2.6, pale, pale, 20)
  p:lathe(x, z, 6.6, 3, 30, 2.4, pale, white, 20)
  p:lathe(x, z, 1.5, 1.3, 32.4, 3.4, grey, white, 10)
  for _, q in ipairs(west and {{0, 15}, {15.6, 23}} or {{8, 23}}) do
    p:box(0, 0, q[1], 8, 5, q[2], 0x5a5a73)
    p:box(1, 5, q[1] + 1, 7, 6, q[2] - 1, white)
  end
end
-- Olivine City: two lamps with flags on a line between them
function R.flags(p, t)
  local W = (t.x1 - t.x0 + 1) * 16
  lamp(p, 8, 45, 0x9cbde6)
  lamp(p, W - 8, 45, 0x9cbde6)
  for i = 0, 11 do
    local function at(k) return 9.5 + k * (W - 19) / 12, 23 - 3.4 * math.sin(math.pi * k / 12) end
    local x, y = at(i)
    local X, Y = at(i + 1)
    p.m:solid(p:pt(x, y + .7, 45.4), p:pt(X, Y + .7, 45.4), p:pt(X, Y, 45.4), p:pt(x, y, 45.4), 0xb5b5bd)
    p.m:solid(p:pt(x, y + .7, 44.8), p:pt(X, Y + .7, 44.8), p:pt(X, Y + .7, 45.4), p:pt(x, y + .7, 45.4), 0xe6e6ee)
  end
  for _, f in ipairs({{W / 2 - 12, 0x298c63, 0x52bd8c}, {W / 2, 0x4273ad, 0x73a5de, true}, {W / 2 + 12, 0xc69c18, 0xffe74a}}) do
    local x, y = f[1], 20.4
    p:box(x - 4.4, y - .6, 44.6, x + 4.4, y + .8, 45.8, f[2])
    if f[4] then
      p.m:triangle(p:pt(x - 4.4, y - .6, 45.6), p:pt(x + 4.4, y - .6, 45.6), p:pt(x, y - 7, 45.8), f[3], 1.1)
      p.m:triangle(p:pt(x + 4.4, y - .6, 44.8), p:pt(x - 4.4, y - .6, 44.8), p:pt(x, y - 7, 44.6), f[2], .8)
    else
      p:box(x - 3.8, y - 7, 44.8, x + 3.8, y - .6, 45.6, f[3])
    end
  end
end
-- The metal hoops round the lawns, from the front and from the side
function R.hoop(p, t, block)
  for _, at in ipairs(t.cells) do
    local side = block(at[1], at[2]) == 'nationalpark 14'
    local X, Z = (at[1] - t.x0) * 16 + 8, (at[2] - t.z0) * 16 + (side and 8 or 11)
    local function pt(r, a, d, y)
      local u = -r * math.cos(a)
      return p:pt(X + (side and d or u), y or 2.5 + r * 1.15 * math.sin(a), Z + (side and u or d))
    end
    p:foot(X, Z, side and 5 or 14, side and 14 or 5, .4)
    for i = 0, 8 do
      local a, b = math.pi * i / 9, math.pi * (i + 1) / 9
      local shade = math.sin((a + b) / 2)
      p.m:solid(pt(6.8, a, -1.3), pt(6.8, b, -1.3), pt(6.8, b, 1.3), pt(6.8, a, 1.3), shade > .6 and 0xe6e6ef or 0xb5b5c5)
      for _, d in ipairs({1.3, -1.3}) do
        local s, e = a, b
        if (d > 0) == side then s, e = b, a end
        p.m:solid(pt(6.8, s, d), pt(6.8, e, d), pt(4.4, e, d), pt(4.4, s, d), 0x9c9cad)
      end
      p.m:solid(pt(4.4, b, -1.3), pt(4.4, a, -1.3), pt(4.4, a, 1.3), pt(4.4, b, 1.3), 0x73738c)
    end
    for _, u in ipairs({-5.6, 5.6}) do
      local x, z = X + (side and 0 or u), Z + (side and u or 0)
      p:box(x - 1.2, 0, z - 1.2, x + 1.2, 2.6, z + 1.2, 0x73738c)
    end
  end
end
-- The flower bed. Its flowers stand up, each with the pixels of its picture.
function R.bed(p, t, _, picture)
  local W = (t.x1 - t.x0 + 1) * 16
  p:foot(W / 2, 36, W + 6, 30, .45)
  p:box(0, 0, 21, W, 8, 47, 0x5a3910)
  p:front(0, W, 0, 8, 47.05, 0, 40, W, 8, 1.1)
  p:box(1.5, 8, 22.5, W - 1.5, 8.2, 45.5, 0x5abd7b)
  p:box(0, 8, 21, W, 9, 22.5, 0x8c6b21)
  p:box(0, 8, 45.5, W, 9, 47, 0x8c6b21)
  p:box(0, 8, 22.5, 1.5, 9, 45.5, 0x8c6b21)
  p:box(W - 1.5, 8, 22.5, W, 9, 45.5, 0x8c6b21)
  local function flower(x, y)
    local c = picture(x, y)
    if not c then return false end
    local r, g, b = math.floor(c / 65536), math.floor(c / 256) % 256, c % 256
    return r > 150 and b < 150 and not (r < 190 and g > 110) or g > 190 and b < 110
  end
  for _, row in ipairs({{10, 23, 30}, {26, 39, 42}}) do
    for y = row[1], row[2] - 1 do
      local from
      for x = 0, W do
        local on = x < W and flower(x, y)
        if on and not from then from = x end
        if from and (not on or x % 16 == 0 and x > from) then
          local top = 8 + (row[2] - y) * .95
          local z = row[3] - (row[2] - y) * .25
          p:plane(p:pt(from, top, z), p:pt(x, top, z), p:pt(x, top - .97, z + .25), p:pt(from, top - .97, z + .25), from, y, x - from, 1, 1.12)
          from = on and x or nil
        end
      end
    end
  end
end

local function each(t, f) for _, at in ipairs(t.cells) do f(at[1], at[2]) end end
local function papermon(key)
  return function(p, t)
    each(t, function(x, z)
      if z == t.z0 then module('roofobjects').fit(p.m, p.g, {key = key, x = x, z = z, w = 1, h = 1}, function() end) end
    end)
  end
end
R.drinks, R.bin = papermon('roof_vending'), papermon('roof_bin')

-- A bench along the west side, with its back to the railing
function R.bench(p, t)
  for row = 0, t.z1 - t.z0, 2 do
    local z = row * 16
    p:foot(8, z + 16, 14, 30, .5)
    for _, x in ipairs({2, 12}) do for _, q in ipairs({3, 26}) do p:box(x, 0, z + q, x + 2, 5, z + q + 2, 0x73626a) end end
    p:case(1, 5, z + 1, 15, 8, z + 30, .8, ink, 0x9c7bac)
    p:case(5, 8, z + 1.6, 15, 10, z + 29.4, 1, 0xcdcdde, 0xf6f6ff)
    p:case(1, 8, z + 1, 5, 16, z + 30, 1, 0x7b5a8b, 0xbd9ccd)
  end
end

-- The railed opening, with the floor below it
function R.well(p)
  local low = -26
  p:box(5, low - 1, 21, 59, low, 53, orange)
  for x = 18, 46, 14 do p:box(x, low, 21, x + .8, low + .05, 53, 0xb56a20) end
  p:box(5, low, 35, 59, low + .05, 35.8, 0xb56a20)
  p:box(0, low, 16, 64, 0, 21, 0x9c8bac)
  p:box(5, -7, 21, 59, 0, 21.2, slate)
  p:box(0, low, 21, 5, 0, 53, 0x8b7b9c)
  p:box(59, low, 21, 64, 0, 53, 0x8b7b9c)
  fence(p, 0, 16, 64, 53, 5)
end

-- The stairs to the floor below, behind their white walls. They're entered from the carpet to the east.
function R.stairs(p)
  local low, white, side = -24, 0xf6f6ff, 0xc5c5d5
  p:box(16, low, -4, 48, 0, 0, ink)
  p:box(10, low, 0, 16, 0, 32, 0x62627b)
  for i = 0, 5 do
    local r, y = 48 - i * 32 / 6, -i * 3.4
    p:box(r - 32 / 6, low, 0, r, y, 26, i % 2 == 0 and 0x9c8bb4 or 0x8b7ba4)
    p:box(r - 32 / 6, y, 0, r - 32 / 6 + .9, y + .1, 26, 0xcdb4de)
  end
  for _, w in ipairs({{9, 0, 16, 32}, {16, 26, 48, 32}}) do
    p:box(w[1], 0, w[2], w[3], 10, w[4], side)
    p:box(w[1], 10, w[2], w[3], 11, w[4], ink)
    p:box(w[1] + .8, 11, w[2], w[3], 11.3, w[4] - .8, white)
  end
  p:case(47, 0, 25, 52, 14, 32, .8, 0x9c5229, 0xffac4a)
end
return R
end
