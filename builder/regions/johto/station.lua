-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- The Magnet Train's stations, modelled whole. Measures are pixels of the map: x from the west, y up from the platforms, z to the south.
return function(F, P, module, things, fixtures)
local min, max, floor = math.min, math.max, math.floor
local ink, white, bright, pale, stone = 0x52526b, 0xf7ffff, 0xffffff, 0xdee6e6, 0xb5b5a5
local steel, glass, navy, shade = 0x8c94a5, 0x7bbdff, 0x3a3a52, 0x9c9c8c
local BED = -6

-- Half of the train's cross section, from the skirt up over the shoulder to the middle of the roof: how far from the middle, how high
local section = {{9.6, -4.4}, {12, -1.6}, {12, 6.6}, {12, 13.6}, {11.5, 16.6}, {9.8, 20}, {6, 22.8}, {0, 23.8}}
local LOW, HIGH = -4.4, 23.8

-- Joins cross sections along x. Each is {x, share of the width, share of the height}. `paint(band, x)` gives a band's colour.
local function loft(p, middle, stations, paint)
  local function ring(s)
    local out = {}
    for i, q in ipairs(section) do
      local y = LOW + (q[2] - LOW) * s[3]
      out[i] = p:pt(s[1], y, middle + q[1] * s[2])
      out[2 * #section - i] = p:pt(s[1], y, middle - q[1] * s[2])
    end
    return out
  end
  local before, last
  for n, s in ipairs(stations) do
    local now = ring(s)
    if before then
      for i = 1, #now - 1 do
        local band = i < #section and i or 2 * #section - 1 - i
        p.m:solid(before[i + 1], now[i + 1], now[i], before[i], paint(band, (last[1] + s[1]) / 2), nil, true)
      end
    end
    -- Closed at both ends
    if n == 1 or n == #stations then
      local centre = p:pt(s[1], LOW + (HIGH - LOW) * s[3] * .45, middle)
      for i = 1, #now do
        local a, b = now[i], now[i % #now + 1]
        if n == 1 then a, b = b, a end
        p.m:triangle(centre, a, b, paint(3, s[1]), nil, true)
      end
    end
    before, last = now, s
  end
end

-- The Magnet Train, `x` its western tip
local function train(p, x, middle)
  local function at(i) return x + i end
  local both = {{12, 1}, {-12, -1}}
  -- A plate on both long sides
  local function plate(a, y, b, Y, out, colour)
    for _, side in ipairs(both) do
      local z = middle + side[1]
      p:box(at(a), y, min(z, z + side[2] * out), at(b), Y, max(z, z + side[2] * out), colour)
    end
  end
  p:foot(at(88), middle, 190, 34, .5)
  -- Each nose drops and narrows to a blunt tip
  local nose = {{1, .3, .42}, {2.4, .46, .5}, {5, .63, .6}, {8.5, .77, .7}, {12, .87, .79}, {16, .95, .88}, {20, .99, .96}, {24, 1, 1}}
  local function paint(band, i)
    local n = min(i, 176 - i)
    if band == 1 then return navy end
    if band == 2 then return n < 6 and pale or stone end
    if n < 11 then return band == 3 and white or bright end
    if n < 20.5 then return band < 7 and ink or 0x6a6a84 end
    if band == 3 then return ink end
    if band == 4 then return stone end
    return band == 5 and pale or white
  end
  local west, east = {}, {{126, 1, 1}}
  for i, s in ipairs(nose) do west[i] = {at(s[1]), s[2], s[3]} end
  west[#west + 1] = {at(50), 1, 1}
  for i = #nose, 1, -1 do east[#east + 1] = {176 - nose[i][1], nose[i][2], nose[i][3]} end
  for _, s in ipairs(east) do s[1] = at(s[1]) end
  local function painted(band, i) return paint(band, i - x) end
  loft(p, middle, west, painted)
  loft(p, middle, {{at(54), 1, 1}, {at(122), 1, 1}}, painted)
  loft(p, middle, east, painted)
  -- The bellows between the cars
  for _, i in ipairs({50, 122}) do
    loft(p, middle, {{at(i), .88, .93}, {at(i + 4), .88, .93}}, function() return navy end)
    for k = .6, 3, 1.2 do loft(p, middle, {{at(i + k), .93, .955}, {at(i + k + .5), .93, .955}}, function() return ink end) end
  end
  -- Seams along the roof's edge, windows, doors
  plate(54.5, 13.2, 121.5, 14.2, .35, stone)
  for _, w in ipairs({{57, 87}, {89, 119}}) do
    plate(w[1] - .8, 6.6, w[2] + .8, 13.4, .25, navy)
    for _, side in ipairs(both) do
      local z = middle + side[1] + side[2] * .32
      local a, b, y, m = at(w[1]), at(w[2]), 7.6, p.m
      local function sheet(l, r, lo, hi, colour, light)
        local q = {p:pt(l, hi, z), p:pt(r, hi, z), p:pt(r, lo, z), p:pt(l, lo, z)}
        if side[2] < 0 then q = {q[2], q[1], q[4], q[3]} end
        m:solid(q[1], q[2], q[3], q[4], colour, light, true)
      end
      sheet(a, b, y, 12.7, glass, 1.15)
      sheet(a, b, y, 8.4, 0x3173c5, 1)
      z = z + side[2] * .05
      for k = a + 4, b - 8, 10 do sheet(k, k + 2.2, 8.4, 12.7, 0xbde6ff, 1.15) end
    end
  end
  -- The slanted windows behind the driver's cab
  for _, n in ipairs({{21.5, 30.5}, {145.5, 154.5}}) do
    plate(n[1], 6.8, n[2], 13.2, .2, navy)
    plate((n[1] + n[2]) / 2 - .5, 6.8, (n[1] + n[2]) / 2 + .5, 13.2, .35, stone)
  end
  -- The closed door in the west, with its handle
  plate(31.6, -2.6, 47.4, 14, .3, ink)
  plate(32.4, -2, 46.6, 13.2, .6, pale)
  plate(39.2, -2, 39.8, 13.2, .75, stone)
  plate(43.6, 4.4, 45.6, 6.2, .95, ink)
  -- The open one in the east: a frame round the dark inside, and a step
  plate(127.4, -2.8, 144.6, 14.4, .3, stone)
  plate(128.6, -1.6, 143.4, 13.4, .5, 0x2c2c40)
  plate(129.8, -.6, 142.2, 1.2, .62, 0x5a5a73)
  plate(128, -2.8, 144, -1.4, 2.4, shade)
  -- The nose's lamps
  for _, i in ipairs({4.4, 171.6}) do
    for _, side in ipairs({1, -1}) do p:box(at(i - 1.3), 3.6, middle + side * 7.2 - .8, at(i + 1.3), 6.6, middle + side * 7.2 + .8, ink) end
  end
  -- The magnets' housings along the skirt
  for _, i in ipairs({17, 49, 120, 153}) do
    plate(i - .7, -4.2, i + 7.7, .6, 1, ink)
    plate(i, -3.4, i + 7, 0, 1.3, white)
    plate(i, -3.4, i + 7, -2.2, 1.35, stone)
  end
end

-- A track in its bed, from `z` to `Z`
local function track(p, z, Z, x0, x1)
  for x = x0, x1 - 1, 64 do
    local X = min(x + 64, x1)
    p:box(x, BED - 1, z, X, BED, Z, 0x77777f)
    for _, r in ipairs({z + 8.5, Z - 9.5}) do
      p:box(x, BED + .9, r - .6, X, BED + 1.7, r + 1.6, ink)
      p:box(x, BED + 1.7, r - .3, X, BED + 2.7, r + 1.3, pale)
    end
  end
  for x = x0 + 3, x1 - 6, 12 do p:box(x, BED, z + 4, x + 5, BED + .9, Z - 4, 0x5e5e6b) end
end

local function planter(p, x, z)
  -- A trough of blue flowers, two blocks long, against a wall
  p:foot(x + 8, z + 18, 18, 30, .45)
  p:case(x + 1, 0, z + 2, x + 15, 7, z + 31, .8, 0xb58c39, 0xd6b552)
  p:box(x + 2.4, 7, z + 3.4, x + 13.6, 7.1, z + 29.6, 0x4a5a39)
  local n = 0
  for j = 0, 5 do for i = 0, 2 do
    n = n + 1
    local a, b, h = x + 4 + i * 4 + (j % 2) * .8 - .4, z + 5.6 + j * 4.4, 9.4 + (n * 7 % 5) * .55
    for k = 0, 2 do
      local t = k * 2.09 + n
      local dx, dz = 2.7 * math.sin(t), 2.7 * math.cos(t)
      p.m:solid(p:pt(a, 7, b), p:pt(a + dx, h - .4, b + dz), p:pt(a + dx * 1.2, h - 1.6, b + dz * 1.2), p:pt(a + dx * .3, 7, b + dz * .3), 0x4a8c5a)
      p.m:solid(p:pt(a + dx * .3, 7, b + dz * .3), p:pt(a + dx * 1.2, h - 1.6, b + dz * 1.2), p:pt(a + dx, h - .4, b + dz), p:pt(a, 7, b), 0x3d7a4e)
    end
    if n % 2 == 1 then
      p:case(a - 2, h - .4, b - 2, a + 2, h + .9, b + 2, 1.1, 0x4a84d6, 0x73b5ff)
      p:box(a - .6, h + .9, b - .6, a + .6, h + 1.2, b + .6, 0xf7f7ce)
    end
  end end
end

-- A ticket gate
local function gate(p, x, z)
  p:foot(x + 8, z + 19, 15, 24, .5)
  p:case(x + 1.6, 0, z + 7, x + 14.4, 12.6, z + 30.5, 1.5, 0xa5adb5, white)
  p:case(x + 1, 12.6, z + 6.4, x + 15, 14, z + 31, 1.6, ink, white)
  p:box(x + 4.6, 14, z + 9, x + 11.4, 14.25, z + 13.5, navy)
  p:box(x + 4.6, 14, z + 16, x + 11.4, 14.2, z + 24.5, pale)
  p:box(x + 6, 14.2, z + 17.4, x + 10, 14.4, z + 20, 0x73d68c)
  p:box(x + 4, 3, z + 30.5, x + 12, 10.6, z + 30.7, ink)
  p:box(x + 5, 6.4, z + 30.7, x + 11, 9.6, z + 30.8, pale)
end

-- The red counters on both sides of the gates
local function counter(p, x, X, z, round)
  p:foot((x + X) / 2, z + 8, X - x, 20, .5)
  p:case(x + (round < 0 and 2 or 0), 0, z + 1.6, X - (round > 0 and 2 or 0), 10.6, z + 14.6, 1.6, 0x9c9c94, stone)
  p:box(x + 2.4, 1, z + 14.6, X - 2.4, 2, z + 14.75, ink)
  p:case(x, 10.6, z, X, 13.2, z + 16, 3.4, 0xc55a4a, 0xff7b63)
end

return function(m, g)
  local l = g.def.midLayout
  local w = l.width
  local p = P.at(m, g, 0, 0)
  local x0, x1 = g.x0 * 16, (g.x1 + 1) * 16
  x0, x1 = max(x0, 0), min(x1, w * 16)
  -- Platforms: their own picture on top, a stone face to the track
  for z = 13, 18 do if z < 15 or z > 16 then
    for x = floor(x0 / 16), floor((x1 - 1) / 16) do if l:realAt(x, z) ~= 0 then m:floor(x, z, 1, 1, 0, x, z) end end
  end end
  for x = x0, x1 - 1, 64 do
    local X = min(x + 64, x1)
    p:box(x, BED, 238, X, -.02, 240, 0x94948c)
    p:box(x, -1.8, 239.6, X, -.01, 240.9, 0xd6d6c5)
    p:box(x, BED, 272, X, -.02, 274, 0x94948c)
    -- Grass on both sides of the far track
    p:box(x, -.6, 0, X, -.02, 63, 0x6fa865)
    p:box(x, -.6, 97, X, -.02, 178, 0x6fa865)
    -- The barrier: its lamps from the picture, a white rail on top
    p:box(x, 0, 194, X, 26, 207.4, 0x7394ad)
    p:front(x, X, 0, 26, 207.5, x, 184, X - x, 24, 1.12)
    p:box(x, 26, 193, X, 28.4, 208.6, pale)
    p:box(x, 28.4, 193.4, X, 28.8, 208.2, bright)
  end
  track(p, 240, 272, x0, x1)
  track(p, 63, 97, x0, x1)
  -- The woods behind
  local place, pine = module('instances').place, module('canopy').pine
  for _, z in ipairs({1.6, 3.4, 7.9, 9.8}) do
    for x = floor(x0 / 32) * 2, floor((x1 - 1) / 16), 2 do place(g, pine, x + 1, 0, z, 1.024, 1, .8, x, 2) end
  end
  -- The hall, wherever the map has it
  local function floors(z)
    for x = max(0, g.x0), min(w - 1, g.x1) do
      local mid = l:realAt(x, z)
      if mid ~= 0 then
        local plain = mid ~= 656 and mid ~= 660
        if plain then things.floor(m, g, x, z) end
      end
    end
  end
  local west
  for x = 0, w - 1 do if l:realAt(x, 22) == 656 then west = x break end end
  if west then
    local plain = {x = west + 3, z = 22}
    for z = 19, 27 do for x = max(west, g.x0), min(west + 16, g.x1) do
      local mid = l:realAt(x, z)
      if mid == 641 or mid >= 643 and mid <= 645 or mid >= 712 and mid <= 732 and mid ~= 725 or mid >= 26 and mid <= 28 or mid == 689 then things.floor(m, g, x, z)
      elseif mid ~= 0 and mid ~= 656 and mid ~= 660 then m:floor(x, z, 1, 1, 0, plain.x, plain.z) end
    end end
    local X = west * 16
    p:box(X + 7.6, 0, 304, X + 16, 15, 432, pale)
    p:box(X + 7.2, 15, 304, X + 16.4, 16, 432, bright)
    p:box(X + 256, 0, 304, X + 264.4, 15, 432, pale)
    p:box(X + 255.6, 15, 304, X + 264.8, 16, 432, bright)
    counter(p, X + 16, X + 112, 320, 1)
    counter(p, X + 160, X + 256, 320, -1)
    gate(p, X + 112, 311)
    gate(p, X + 144, 311)
    planter(p, X + 16, 400)
    planter(p, X + 240, 400)
    fixtures.sofa(P.at(m, g, west + 1, 22), nil, nil, nil, true)
    fixtures.sofa(P.at(m, g, west + 15, 22))
    for _, x in ipairs({west + 5, west + 11}) do for _, z in ipairs({22, 25}) do
      if l:realAt(x, z) == 733 then fixtures.plant(P.at(m, g, x, z), g:at(x, z)) end
    end end
  end
  -- The train stands where its picture is
  for x = 0, w - 1 do if l:realAt(x, 15) == 960 then train(p, x * 16, 256) end end
end
end
