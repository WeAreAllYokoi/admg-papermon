-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Johto's own buildings: houses, towers, the lighthouse and others. Measures are pixels of the houses' own pictures: x from the left, y up from the street, d back from the
-- front of the door's cell. `pixel(u, v)` gives a pixel of the picture the map had there, before the floor under the planters was put in.
local H = {}
local navy, steel, pale, tan, grass = 0x4a4a6b, 0x9caec3, 0xcedeef, 0xc6ad6b, 0x398442
local floor, max, min = math.floor, math.max, math.min

-- A four-sided face with a place in the picture for each corner: top left, top right, bottom right, bottom left
local function face(p, a, b, c, d, A, B, C, D, light)
  p.tri(a, b, c, A[1], A[2], B[1], B[2], C[1], C[2], light)
  p.tri(a, c, d, A[1], A[2], C[1], C[2], D[1], D[2], light)
end
local function plain(p, a, b, c, d, colour, light) p.solid(a, b, c, d, colour, light) end

-- A window, set in its frame and lit in the evening. `base` is the row of the picture where the street starts.
local function window(p, x, v, w, h, d, base)
  local y = base - v - h
  p.box(x - 1, y - 1, d - .5, x + w + 1, y + h + 1, d + 1, navy)
  p.front(x, y, d - .6, x + w, y + h, x, v, w, h, 1.24, 14)
  p.box(x - 1, y - 1.8, d - 1.2, x + w + 1, y - .8, d + 1, 0xf7f7ff)
end

-- A chimney standing on the roof: its front from the picture, its top with the opening sunk into it
local function chimney(p, x, w, d, low, high, topRow, frontRow, frontRows)
  local D = d + 15
  p.box(x, low, d, x + w, high - 1, D, steel)
  p.front(x, high - frontRows, d - .05, x + w, high, x, frontRow, w, frontRows, 1.1)
  -- The rim, then the dark flue inside
  p.box(x, high - 1, d, x + w, high + .6, d + 2.5, pale)
  p.box(x, high - 1, D - 2.5, x + w, high + .6, D, pale)
  p.box(x, high - 1, d + 2.5, x + 2.5, high + .6, D - 2.5, pale)
  p.box(x + w - 2.5, high - 1, d + 2.5, x + w, high + .6, D - 2.5, pale)
  p.box(x + 2.5, high - 1, d + 2.5, x + w - 2.5, high - .7, D - 2.5, 0x39395a)
end

-- A pipe with an opening sunk into its top. `x` and `d` are its middle.
local function pipe(p, x, d, low, high, r)
  local yellow, light, dark = 0xb5b563, 0xe6e694, 0x949c52
  p.box(x - r, low, d - r, x + r, high - 3, d + r, yellow)
  p.box(x - r * .4, low, d - r - .1, x + r * .4, high - 3, d - r + .5, dark)
  r = r + .8
  p.box(x - r, high - 3, d - r, x + r, high - .8, d + r, yellow)
  for _, q in ipairs({{-r, -r, r, -r + 1.6}, {-r, r - 1.6, r, r}, {-r, -r + 1.6, -r + 1.6, r - 1.6}, {r - 1.6, -r + 1.6, r, r - 1.6}}) do
    p.box(x + q[1], high - .8, d + q[2], x + q[3], high, d + q[4], light)
  end
  p.box(x - r + 1.6, high - .8, d - r + 1.6, x + r - 1.6, high - .6, d + r - 1.6, 0x424a6b)
end

-- What stands on the ridge of a house with Papermon's plain roof. `flue` has the kind of chimney, its left edge in the picture and how far to
-- the side the same shingles are free of it. {'none', strip = n} is a house without one: the outer n pixels of its back slope are ground in
-- the picture and get tiles instead.
function H.flue(p, b)
  local kind, left, shift, wide = b.flue[1], b.flue[2], b.flue[3], b.flue[1] == 'twin' and 24 or 13
  -- The roof as Papermon lays it, for shingles over the painted chimney
  local top, cut = b.top, b.split
  local height = max(19, b.d * 16 - 1 - cut)
  local depth = min(b.d * 16 - 1, max(34, (cut - top) * 1.3 + 2))
  local ridge, back, cap = height + 12, depth * .61, max(3, floor((cut - top) * .39))
  if kind == 'none' then
    local side = b.flue.strip
    for _, at in ipairs({0, p.w - side}) do p.roof(at == 0 and .5 or at, at == 0 and side or p.w - .5, back, depth, ridge + .1, height + 2.1, at == 0 and 1 or at, 24, side - 1, 8) end
    return
  end
  p.roof(left, left + wide, 1, back, height + 2.1, ridge + .1, left + shift, top + cap, wide, cut - top - cap - 3)
  p.roof(left, left + wide, back, depth, ridge + .1, height + 2.1, left + shift, top, wide, cap)
  local x = left + wide / 2
  if kind == 'twin' then
    p.box(left, ridge - 6, back - 9, left + 24, ridge + 1.4, back + 9, 0x5aadad)
    p.box(left + .8, ridge + 1.4, back - 8.2, left + 23.2, ridge + 2, back + 8.2, 0x84c6de)
    p.box(left + 3, ridge + 2, back - 6, left + 21, ridge + 4, back + 6, 0x5aadad)
    p.box(left + 3.8, ridge + 4, back - 5.2, left + 20.2, ridge + 4.6, back + 5.2, 0x84c6de)
    p.box(x - 4, ridge + 4.6, back - 3, x + 4, ridge + 9, back + 3, 0x949c52)
    p.box(x - 5, ridge + 9, back - 2.6, x + 5, ridge + 14, back + 2.6, 0xb5c573)
    p.box(x - 5, ridge + 14, back - 2.2, x + 5, ridge + 14.4, back + 2.2, 0xdee6a5)
    pipe(p, left + 4, back, ridge + 6, ridge + 19, 3.4)
    pipe(p, left + 20, back, ridge + 6, ridge + 19, 3.4)
  else
    p.box(left, ridge - 6, back - 6, left + wide, ridge + 2, back + 6, 0xd6d6d6)
    p.box(left, ridge + 2, back - 6, left + wide, ridge + 2.5, back + 6, 0xffffff)
    pipe(p, x, back, ridge + 2.5, ridge + 16, 2.6)
  end
end

-- The workshop beside Kurt's house: grey stone under a level roof
function H.workshop(p)
  local E, D = 19, 45
  p.walls(.3, 31, 3, D - 2, E, 0, 48, 32, 15)
  p.box(0, E - 1, 1.4, 31.5, E + 2, D, 0x63637b)
  p.front(0, E - 1, 1.3, 31.5, E + 2, 0, 42, 32, 3, 1.08)
  p.roof(0, 31.5, 1.4, D, E + 2.05, E + 2.05, 0, 13, 32, 28)
  -- Stones from beside the painted chimney, over it
  for x = 0, 8, 8 do p.roof(x, x + 8, 17.5, D, E + 2.2, E + 2.2, 16, 13, 8, 17) end
  p.box(2, E + 2, 23, 14.5, E + 4, 34, 0xd6d6d6)
  p.box(2, E + 4, 23, 14.5, E + 4.5, 34, 0xffffff)
  pipe(p, 8.2, 28.5, E + 4.5, E + 19, 2.6)
end

-- What the picture shows inside a frame, pixel by pixel, as thin upright pieces
local function cutout(p, b, u, v, w, h, y, d, D, keep)
  for j = 0, h - 1 do
    local from, colour
    for i = 0, w do
      local ink = i < w and b.pixel(u + i, v + j) or nil
      if ink and not keep(ink, i, j) then ink = nil end
      if ink ~= colour then
        if colour then p.box(u + from, y + h - j - 1, d, u + i, y + h - j, D, colour) end
        from, colour = i, ink
      end
    end
  end
end

local function rgb(c) return floor(c / 65536) % 256, floor(c / 256) % 256, c % 256 end

-- A clump of leaves: blades that rise from the middle and bend out, light above and dark below
local function leaves(p, x, y, d, reach, high, seed)
  for n = 0, 7 do
    local turn = (n + (seed * .37) % 1) * math.pi / 4
    local r = reach * (n % 2 == 0 and 1 or .72)
    local top = high * (n % 2 == 0 and .62 or 1)
    local cx, cz = math.cos(turn), math.sin(turn)
    local sx, sz = -cz * 1.5, cx * 1.5
    local root = p.v(x, y - .4, d)
    local bend = r * .55
    local left, right = p.v(x + cx * bend + sx, y + top, d + cz * bend + sz), p.v(x + cx * bend - sx, y + top, d + cz * bend - sz)
    local mid = p.v(x + cx * bend, y + top + .5, d + cz * bend)
    local tip = p.v(x + cx * r, y + top * .55, d + cz * r)
    local a, b = n % 3 == 0 and 0x5ad6a5 or 0x42ce94, n % 2 == 0 and 0x319c7b or 0x39a584
    p.solidTri(root, left, mid, a) p.solidTri(root, mid, right, b)
    p.solidTri(left, tip, mid, a) p.solidTri(mid, tip, right, b)
  end
end

-- A flower that looks up and to the front: four petals round an eye, on a stalk
local function bloom(p, x, y, d, petal, light, eye)
  p.box(x - .4, y - 5, d - .4, x + .4, y, d + .4, 0x319c7b)
  p.box(x - 2.6, y, d - 1.1, x + 2.6, y + 1.5, d + 1.1, petal)
  p.box(x - 1.1, y, d - 2.6, x + 1.1, y + 1.5, d + 2.6, petal)
  p.box(x - 1.8, y + .5, d - 1.8, x + 1.8, y + 1.9, d + 1.8, light)
  p.box(x - .9, y + 1.2, d - .9, x + .9, y + 2.5, d + .9, eye)
end

-- A planter in front of the house: a box with earth in it, and the plants standing in the earth
local function planter(p, b, x, X, base)
  local d, D, orange, brown = -8, 1, 0xf7ad42, 0x7b5a31
  p.box(x + .3, 0, d, X - .3, 1.6, D, 0x946b39)
  p.box(x + .3, 1.6, d, X - .3, 6, d + 1.6, orange)
  p.box(x + .3, 1.6, D - 1.6, X - .3, 6, D, orange)
  p.box(x + .3, 1.6, d + 1.6, x + 1.9, 6, D - 1.6, orange)
  p.box(X - 1.9, 1.6, d + 1.6, X - .3, 6, D - 1.6, orange)
  p.box(x + 1.9, 1.6, d + 1.6, X - 1.9, 4.6, D - 1.6, brown)
  -- What grows in it, as the picture has it: a blue flower in the middle of every eight pixels or so, and an orange one between two of them
  local wide = X - x > 20
  local y = 4.6
  for n, at in ipairs(wide and {5, 11, 16, 21, 27} or {5, 11}) do
    leaves(p, x + at, y, -5.2, 5.2, 4.6, n)
    leaves(p, x + at + (n % 2 == 0 and -1.5 or 1.5), y, -1.6, 4.8, 6.4, n + 3)
  end
  for _, at in ipairs(wide and {7.5, 24.5} or {8}) do bloom(p, x + at, y + 5, -5.4, 0x6b8cd6, 0xa5cef7, 0xf7de39) end
  if wide then
    bloom(p, x + 16, y + 7.6, -3.4, 0xf7ad42, 0xdE8c31, 0xf7e75a)
    bloom(p, x + 12, y + 6.6, -1.4, 0x6b8cd6, 0xa5cef7, 0xf7de39)
    bloom(p, x + 20.5, y + 6.8, -1.2, 0x6b8cd6, 0xa5cef7, 0xf7de39)
  end
end

-- The three small houses. The roof is level in the middle and slopes to both sides; it runs from the gable at the front to the back.
-- `base` is the row where the street starts: 80 with an upper floor, 64 without.
local function cottage(base, planters)
  return function(p, b)
    -- The low house gets a little more wall than its picture has, or its eave would hide the windows
    local E = base == 80 and 34 or 23
    local T, D, F = E + 12, 48, base == 80 and 1 or 2.6
    local v = p.v
    p.bounds(2, 78, 2, D - 2, E)
    -- Walls: the lower floor stands a little behind the upper one
    p.box(2, 0, 4, 78, E, D - 2, 0xefdeb5)
    p.front(2, 0, 3.9, 78, 16, 2, base - 16, 76, 15, 1.1)
    if base == 80 then
      p.box(1, 17, 2.1, 79, E, 5, 0xefdeb5)
      p.front(1, 20, 2, 79, E, 1, 46, 78, 14, 1.1)
      p.box(.6, 16.2, 1.2, 79.4, 20, 5, 0x73a5bd)
      p.box(.4, 15.6, 1.4, 79.6, 16.4, 5, navy)
      window(p, 18, 49, 12, 7, 1.7, base)
      window(p, 50, 49, 12, 7, 1.7, base)
    end
    local f = base == 80 and 2 or 3.9
    -- The gable, with its vent
    face(p, v(24, T - 1, f), v(56, T - 1, f), v(78, E, f), v(2, E, f), {26, 36}, {54, 36}, {72, 45}, {8, 45}, 1.05)
    p.box(33.4, E + 3, f - .7, 46.6, E + 8.6, f + 1, 0x7b7b84)
    p.box(34.4, E + 4, f - .8, 45.6, E + 7.8, f, 0x39395a)
    p.box(33.4, E + 2.2, f - 1.6, 46.6, E + 3.2, f + 1, 0xe7de84)
    -- The lower windows, the pillars beside the door and the door
    window(p, 10, base - 16, 12, 7, 3.6, base)
    window(p, 58, base - 16, 12, 7, 3.6, base)
    for _, x in ipairs({26, 48}) do
      p.box(x, 0, base == 80 and 1.2 or 3, x + 6, base == 80 and 16 or E - 1, 4, 0x84c67b)
      p.box(x - .4, 0, 1, x + 6.4, 1.2, 4, navy)
    end
    p.front(32, 0, 3.4, 48, 16, 32, base - 16, 16, 16, 1.1)
    p.box(32, 0, -.4, 48, .8, 4, steel)
    -- The roof: three faces. The right one is stretched from the clear strip in front of the painted chimney; its stripes run that way.
    face(p, v(0, E, D), v(24, T, D), v(24, T, F), v(0, E, F), {1, 14}, {23, 3}, {23, 33}, {1, 44})
    face(p, v(24, T, D), v(56, T, D), v(56, T, F), v(24, T, F), {24, 1}, {56, 1}, {56, 33}, {24, 33})
    face(p, v(56, T, D), v(80, E, D), v(80, E, F), v(56, T, F), {57, 27}, {79, 38}, {79, 43}, {57, 32})
    -- Its edge along the front and the back, two bands thick
    for _, side in ipairs({{F, -1}, {D, 1}}) do
      local d, out = side[1], side[2]
      for _, band in ipairs({{0, 2.2, grass}, {2.2, 3.8, navy}}) do
        local t, u = band[1], band[2]
        local function strip(x, y, X, Y)
          local a, c, e, g = v(x, y - t, d + out * .3), v(X, Y - t, d + out * .3), v(X, Y - u, d + out * .3), v(x, y - u, d + out * .3)
          if out < 0 then plain(p, a, c, e, g, band[3], 1.05) else plain(p, c, a, g, e, band[3], .8) end
        end
        strip(0, E, 24, T) strip(24, T, 56, T) strip(56, T, 80, E)
      end
    end
    -- And down both sides, with its underside
    for _, x in ipairs({0, 80}) do
      local a, c = x == 0 and D or F, x == 0 and F or D
      plain(p, v(x, E, a), v(x, E, c), v(x, E - 2.6, c), v(x, E - 2.6, a), navy, .9)
    end
    plain(p, v(0, E - 2.6, F), v(80, E - 2.6, F), v(80, E - 2.6, D), v(0, E - 2.6, D), 0x6b6b73, .7)
    chimney(p, 57, 14, 17, E, T + 10, 1, 14, 9)
    for _, q in ipairs(planters) do planter(p, b, q[1], q[2], base) end
  end
end
H.house = cottage(80, {{0, 32}, {64, 80}})
H.playersHouse = cottage(80, {{0, 16}, {48, 80}})
H.lowHouse = cottage(64, {{0, 32}, {64, 80}})

-- Professor Elm's lab: a front wing with the door, and a back wing whose upper door opens on a balcony with steps down to the street
function H.lab(p, b)
  local v = p.v
  local E, T, D, back, deck = 34, 39, 56, 24, 17
  p.bounds(1, 95, 2, D - 2, E)
  -- The front wing
  p.box(2, 0, 4, 62, E, D - 2, 0xcedeef)
  p.front(2, 0, 3.9, 62, 16, 2, 64, 60, 15, 1.1)
  p.box(1, 17, 2.1, 63, E, D - 2, 0xefdeb5)
  p.front(1, 20, 2, 63, E, 1, 46, 62, 14, 1.1)
  p.box(.6, 16.2, 1.2, 63.4, 20, 5, 0x73a5bd)
  p.box(.4, 15.6, 1.4, 63.6, 16.4, 5, navy)
  p.front(9, E, 2, 55, T - 1, 9, 43, 46, 4, 1.05)
  window(p, 14, 49, 9, 7, 1.7, 80)
  window(p, 25, 49, 9, 7, 1.7, 80)
  window(p, 44, 49, 9, 7, 1.7, 80)
  -- The sign by the door, on two feet
  p.box(18, 5, 1.2, 30, 14, 3, navy)
  p.front(19, 6, 1.1, 29, 13, 19, 67, 10, 7, 1.2)
  p.box(20, 4, 1.6, 22, 5, 3, navy)
  p.box(26, 4, 1.6, 28, 5, 3, navy)
  p.box(32, 0, 2.6, 47, 16, 4, navy)
  p.front(33, 0, 2.5, 47, 15, 33, 65, 14, 13, 1.12)
  p.box(32, 0, -.4, 47, .8, 4, steel)

  -- The back wing: a closed ground floor, then the wall with the upper door
  p.box(62, 0, back + 1, 94, E, D - 2, 0xcedeef)
  p.front(64, deck, back + .9, 94, E, 64, 30, 30, 16, 1.1)
  p.box(64, E - .6, back + .2, 88, T - 2, back + 1, 0xbdb552)
  p.box(65, deck, back + .1, 79.4, deck + 14.6, back + 1, navy)
  p.front(65.8, deck + .8, back, 78.8, deck + 13.8, 65.5, 33, 13, 12, 1.12)
  p.front(67, deck + 6.6, back - .1, 77.6, deck + 11.6, 67, 34, 10.6, 5, 1.24, 14)
  p.box(65, deck, back - .1, 80, deck + .8, back + 1, navy)

  -- The balcony
  local edge = 13
  p.box(63, deck - 2, edge, 95, deck, back + 1, 0xb59452)
  for i = 0, 2 do p.box(63.2, deck, edge + .2 + i * 4, 94.8, deck + .35, edge + 3.7 + i * 4, i % 2 == 0 and 0xe7de84 or 0xdece73) end
  -- What carries it: the white wall on the right, down to the street
  p.box(86, 0, edge + .3, 94.6, deck - 2, back + 1, 0xcedeef)
  p.front(86, 0, edge + .2, 94, deck - 2, 86, 62, 8, 15, 1.1)
  p.box(80, 0, edge + .6, 86, deck - 2, back + 1, 0x9cadbd)

  -- Seven steps from the balcony to the street
  local count, wide = 7, {63.5, 80}
  for i = 1, count do
    local top, front = deck * (count - i + 1) / (count + 1), edge - 2 * i
    p.box(wide[1], 0, front, wide[2], top - .6, front + 2, 0x7b7b84)
    p.box(wide[1], top - .6, front - .3, wide[2], top, front + 2, 0xdee7f7)
  end
  -- The banister beside them: a post at each end and a rail between
  local foot = edge - 2 * count
  local function rail(x, X, colour, y, Y, d0, d1, thick)
    local a, c, e, g = v(x, Y, d1), v(X, Y, d1), v(X, y, d0), v(x, y, d0)
    plain(p, a, c, e, g, colour, 1.1)
    plain(p, v(x, y, d0), v(X, y, d0), v(X, y - thick, d0), v(x, y - thick, d0), colour, 1)
    plain(p, v(X, y, d0), v(X, Y, d1), v(X, Y - thick, d1), v(X, y - thick, d0), colour, .85)
    plain(p, v(x, Y, d1), v(x, y, d0), v(x, y - thick, d0), v(x, Y - thick, d1), colour, .9)
  end
  p.box(80.6, 0, foot, 84, 8.6, foot + 2.6, tan)
  p.box(80.6, 0, edge - 1.4, 84, deck + 8, edge + 1.2, tan)
  rail(80.9, 83.7, tan, 8.4, deck + 7.4, foot + 1.2, edge, 3)
  -- The green rail round the balcony
  local green, high = 0x5aa55a, deck + 8
  p.box(83.6, high - 2, edge + .2, 94.8, high, edge + 2, green)
  p.box(93, high - 2, edge + 2, 94.8, high, back + 1, green)
  p.box(83.8, deck + 3, edge + .6, 94.6, deck + 4.2, edge + 1.6, green)
  for _, x in ipairs({87, 90.2, 93.2}) do p.box(x, deck, edge + .4, x + 1.4, high - 2, edge + 1.8, green) end
  p.box(93.2, deck, edge + 6, 94.6, high - 2, edge + 7.4, green)

  -- The roof. Shingles come from a clear patch, because the picture has the chimney and the dish painted on them.
  local function shingles(x, X, d, far)
    local span = 16 / .714
    for z = d, far - .01, span do
      local Z = min(far, z + span)
      local rows = 16 * (Z - z) / span
      for a = x, X - .01, 32 do
        local A = min(X, a + 32)
        p.roof(a, A, z, Z, T, T, 48, 18 - rows, A - a, rows)
      end
    end
  end
  shingles(10, 51, 0, back)
  shingles(10, 84, back, D)
  face(p, v(0, E, D), v(10, T, D), v(10, T, 0), v(0, E, 0), {1, 10}, {10, 5}, {10, 38}, {1, 43})
  -- The front wing's right side, up to the back wing's wall
  face(p, v(51, T, back), v(64, E, back), v(64, E, 0), v(51, T, 0), {53, 28}, {61, 32}, {61, 39}, {53, 35})
  face(p, v(84, T, D), v(96, E, D), v(96, E, back), v(84, T, back), {84.5, 9}, {93, 13}, {93, 24}, {84.5, 19})
  local function eave(d, points)
    for _, band in ipairs({{0, 2.2, grass}, {2.2, 3.6, navy}}) do
      for i = 1, #points - 1 do
        local a, c = points[i], points[i + 1]
        plain(p, v(a[1], a[2] - band[1], d), v(c[1], c[2] - band[1], d), v(c[1], c[2] - band[2], d), v(a[1], a[2] - band[2], d), band[3], 1.05)
      end
    end
  end
  eave(-.3, {{0, E}, {10, T}, {51, T}, {64, E}})
  eave(back - .3, {{51, T}, {84, T}, {96, E}})
  for _, s in ipairs({{0, D, 0}, {64, 0, back}, {96, back, D}}) do
    plain(p, v(s[1], E, s[2]), v(s[1], E, s[3]), v(s[1], E - 2.4, s[3]), v(s[1], E - 2.4, s[2]), navy, .9)
  end
  plain(p, v(0, E - 2.4, 0), v(64, E - 2.4, 0), v(64, E - 2.4, D), v(0, E - 2.4, D), 0x6b6b73, .7)
  chimney(p, 17, 14, 28, T - 1, T + 8, 1, 14, 7)
  -- The dish on its foot
  p.box(38, T, 13, 44, T + 1.5, 19, navy)
  cutout(p, b, 34, 16, 14, 14, T + .8, 14.5, 17.5, function(_, i, j) return (i - 6.5) ^ 2 + (j - 6.5) ^ 2 < 47 end)
end

-- Halls and towers with a roof round every floor. Rows are those of the building's picture, from its top.
--   walls   the floors from the ground up: first and last row of each. `inset` is how far the picture has them in from the eaves.
--   skirts  the roof over each floor but the last: first and last row
--   top     the last roof: its rows, and for a level one the columns and rows of the slab on it; without them it runs up to a point
local function pagoda(o)
  return function(p, b)
    local v, W, D = p.v, o.wide, o.deep
    local y, inset = 0, o.inset
    p.bounds(inset, W - inset, inset, D - inset, 26)
    -- One face of a roof, seen from its side of the house: 0 front, 1 right, 2 back, 3 left
    local function at(side, along, out, h)
      if side == 0 then return v(along * W, h, out) end
      if side == 1 then return v(W - out, h, along * D) end
      if side == 2 then return v(W - along * W, h, D - out) end
      return v(out, h, D - along * D)
    end
    local light = {[0] = 1.1, 1, .85, 1}
    local function roof(low, high, a, z, r0, r1, U0, U1)
      for side = 0, 3 do
        local across = side % 2 == 0 and W or D
        local k0, k1 = a / across, z / across
        local A, B2, C, E = at(side, k1, z, high), at(side, 1 - k1, z, high), at(side, 1 - k0, a, low), at(side, k0, a, low)
        face(p, A, B2, C, E, {U0 + z - a, r0 + .5}, {U1 - z + a, r0 + .5}, {U1, r1 - .5}, {U0, r1 - .5}, light[side])
        -- The eave's edge and its underside
        local e, f = at(side, k0, a, low - 2), at(side, 1 - k0, a, low - 2)
        plain(p, E, C, f, e, navy, light[side])
      end
      plain(p, v(a, low - 2, a), v(W - a, low - 2, a), v(W - a, low - 2, D - a), v(a, low - 2, D - a), 0x4a4252, .7)
    end
    for i, wall in ipairs(o.walls) do
      -- Seen from above, the eaves would hide the walls. They're a little higher than the picture has them and stand further out.
      local high = (wall[2] - wall[1]) * (i == 1 and 1.3 or 1.25)
      local s = i == 1 and 6 or 11
      p.box(s, y, s + .2, W - s, y + high + 3, D - s, o.plaster or 0xd6c6a5)
      p.front(s, y, s, W - s, y + high, inset, wall[1], W - 2 * inset, wall[2] - wall[1], 1.16)
      p.skin(v(W - s + .1, y + high, s), v(W - s + .1, y + high, D - s), v(W - s + .1, y, D - s), v(W - s + .1, y, s), inset, wall[1], W - 2 * inset, wall[2] - wall[1], 1)
      p.skin(v(s - .1, y + high, D - s), v(s - .1, y + high, s), v(s - .1, y, s), v(s - .1, y, D - s), inset, wall[1], W - 2 * inset, wall[2] - wall[1], 1)
      y = y + high
      local skirt = o.skirts[i]
      if skirt then
        local rise = (skirt[2] - skirt[1]) * .55
        roof(y, y + rise, o.eave or 1, 15, skirt[1], skirt[2], 1, W - 1)
        y = y + rise - 2
      end
    end
    -- The doorway stands out from the wall, up to where the door moves
    local base = o.walls[1][2]
    p.box(W / 2 - 10, 0, 1.9, W / 2 + 10, 22, 7, 0xad944a)
    p.front(W / 2 - 10, 0, 1.8, W / 2 + 10, 22, W / 2 - 10, base - 22, 20, 22, 1.16)
    -- Violet City's picture has the caps of two lanterns painted on the wall. The lanterns stand in front of it, so the wall is as beside them.
    for _, q in ipairs(o.patches or {}) do
      local k = (W - 12) / (W - 2 * inset)
      local x = 6 + (q[1] - inset) * k
      p.front(x, 0, 5.9, x + q[3] * k, 11 * 1.3, q[2], base - 11, q[3], 11, 1.16)
    end
    local top = o.top
    if top.slab then
      local rise = o.rise or 13
      local z = top.slab[1]
      roof(y, y + rise, o.eave or 1, z, top[1], top[2], 1, W - 1)
      p.box(z - 1, y + rise - 1, z - 1, W - z + 1, y + rise + 1.4, D - z + 1, navy)
      face(p, v(z, y + rise + 1.5, D - z), v(W - z, y + rise + 1.5, D - z), v(W - z, y + rise + 1.5, z), v(z, y + rise + 1.5, z),
        {top.slab[1], top.slab[2]}, {W - top.slab[1], top.slab[2]}, {W - top.slab[1], top.slab[3]}, {top.slab[1], top.slab[3]}, 1.05)
    else
      local rise, a = o.rise or 46, o.eave or 1
      for side = 0, 3 do
        local across = side % 2 == 0 and W or D
        local tip, C, E = v(W / 2, y + rise, D / 2), at(side, 1 - a / across, a, y), at(side, a / across, a, y)
        p.tri(tip, C, E, W / 2, top[1], W - 1, top[2] - .5, 1, top[2] - .5, light[side])
        plain(p, E, C, at(side, 1 - a / across, a, y - 2), at(side, a / across, a, y - 2), navy, light[side])
      end
      plain(p, v(a, y - 2, a), v(W - a, y - 2, a), v(W - a, y - 2, D - a), v(a, y - 2, D - a), 0x4a4252, .7)
      p.box(W / 2 - 3, y + rise - 5, D / 2 - 3, W / 2 + 3, y + rise + 1, D / 2 + 3, 0x9c7b39)
      p.box(W / 2 - 1.6, y + rise, D / 2 - 1.6, W / 2 + 1.6, y + rise + 20, D / 2 + 1.6, 0xd6b563)
      p.box(W / 2 - 2.4, y + rise + 9, D / 2 - 2.4, W / 2 + 2.4, y + rise + 11, D / 2 + 2.4, 0xefd68c)
    end
  end
end
H.sproutTower = pagoda({wide = 112, deep = 104, inset = 14, walls = {{182, 208}, {151, 160}, {118, 127}}, skirts = {{160, 182}, {128, 150}}, top = {37, 118}})
H.violetHall = pagoda({patches = {{14.5, 39.5, 8.5}, {23, 31, 8.5}, {78.5, 70.5, 8.5}, {87, 63.5, 9}}, wide = 112, deep = 96, inset = 12, walls = {{86, 112}, {54, 64}}, skirts = {{64, 86}}, top = {34, 54, slab = {24, 7, 32}}})
H.shrine = pagoda({wide = 112, deep = 112, inset = 12, plaster = 0x7b7b84, walls = {{86, 112}, {54, 64}}, skirts = {{64, 86}}, top = {34, 54, slab = {24, 7, 32}}})
H.tinTower = pagoda({wide = 112, deep = 112, inset = 14, plaster = 0xb59c63,
  walls = {{390, 416}, {358, 368}, {326, 336}, {294, 304}, {262, 272}, {230, 240}, {198, 208}, {164, 175}, {116, 127}},
  skirts = {{368, 390}, {336, 358}, {304, 326}, {272, 294}, {240, 262}, {208, 230}, {175, 198}, {127, 164}}, top = {40, 116}})
H.burnedTower = pagoda({wide = 112, deep = 100, inset = 12, plaster = 0x6b6b73, walls = {{86, 112}}, skirts = {}, rise = 9, top = {71, 86, slab = {9, 4, 71}}})
H.danceTheatre = pagoda({wide = 112, deep = 176, inset = 14, walls = {{182, 208}, {150, 160}}, skirts = {{160, 182}}, top = {128, 150, slab = {24, 8, 128}}})

-- Olivine's lighthouse: an eight-sided house, a round tower and the lamp room. Pixels of its picture, from the top of the building.
function H.lighthouse(p, b)
  local v, W = p.v, 80
  local cx, cz = W / 2, 44
  p.bounds(2, W - 2, 2, 78, 30)
  -- A ring of faces between two radii, with the picture's columns running round the half one sees
  local function ring(y, Y, r, R, n, u, wide, row, last, turn, light)
    for i = 0, n - 1 do
      local a, c = (i + (turn or 0)) * 2 * math.pi / n, (i + 1 + (turn or 0)) * 2 * math.pi / n
      local function pt(q, radius, h) return v(cx + math.sin(q) * radius, h, cz - math.cos(q) * radius) end
      local function col(q) return u + wide / 2 + math.sin(q) * (wide / 2 - .6) end
      local l = (light or 1) * (.9 + .2 * math.max(0, math.cos((a + c) / 2)))
      if row then
        face(p, pt(a, R, Y), pt(c, R, Y), pt(c, r, y), pt(a, r, y), {col(a), row}, {col(c), row}, {col(c), last}, {col(a), last}, l)
      else plain(p, pt(a, R, Y), pt(c, R, Y), pt(c, r, y), pt(a, r, y), light and 0xf7f7ff or 0xdee7f7, l) end
    end
  end
  local e = .5
  ring(0, 30, 41, 41, 8, 0, W, 162, 191, e)
  ring(30, 33, 43, 43, 8, 0, W, nil, nil, e, .8)
  ring(33, 36, 43, 22, 8, 0, W, nil, nil, e, 1)
  p.box(cx - 15, 0, 1.8, cx + 15, 27, 5, 0x7b7b8c)
  p.front(cx - 15, 0, 1.7, cx + 15, 27, 25, 165, 30, 27, 1.1)
  -- The tower, with its blue bands and little windows
  ring(33, 104, 21, 19, 20, 19, 42, 62, 138, 0)
  -- The gallery, the lamp room's glass and the caps
  ring(104, 109, 19, 31, 20, 8, 64, 50, 56, 0)
  ring(109, 113, 31, 31, 20, 8, 64, nil, nil, 0, .95)
  ring(113, 113.2, 31, 25, 20, 8, 64, nil, nil, 0, 1)
  ring(113, 125, 25, 25, 20, 12, 56, 39, 50, 0, 1.15)
  ring(125, 128, 29, 29, 20, 8, 64, nil, nil, 0, .95)
  ring(128, 134, 29, 15, 20, 8, 64, nil, nil, 0, 1.02)
  ring(134, 140, 15, 13, 16, 8, 64, nil, nil, 0, .9)
  ring(140, 144, 13, 6, 16, 8, 64, nil, nil, 0, 1.02)
  ring(144, 150, 5, 5.5, 12, 8, 64, 5, 9, 0, 1.1)
  p.box(cx - 5, 143, cz - 5, cx + 5, 152, cz + 5, 0xd6b54a)
end

-- Goldenrod's houses stand so close that the map hides parts of most of them. Each is put together from one of its kind that's whole:
-- its blocks, row by row. The build keeps a copy of it on every map from where such a house can be seen.
H.pictures = {
  {name = 'goldenHouse', map = 'JO_GOLDENROD_CITY', rows = {{661, 662, 662, 663}, {669, 670, 670, 671}, {677, 678, 655, 679}, {672, 673, 675, 676}}},
  {name = 'goldenBlock', map = 'JO_GOLDENROD_CITY', rows = {{641, 642, 642, 645, 646}, {648, 649, 649, 653, 654}, {656, 657, 658, 659, 660}, {664, 665, 666, 667, 668}, {664, 665, 666, 667, 668}, {672, 673, 674, 675, 676}}},
}
-- Runs along a wall: the picture's two ends, with its middle as often as needed between them
local function runs(p, W, whole, step, draw)
  local side = whole / 2
  draw(0, side, 0)
  local x = side
  while x < W - side - .1 do
    local w = min(step, W - side - x)
    draw(x, x + w, side - step / 2)
    x = x + w
  end
  draw(W - side, W, side)
end
-- `depth` in plans.lua keeps a building clear of the one behind it. One with a door has its own picture.
local function goldenHouse(wide, floors, own)
  return function(p, b, row)
    local v, W, D = p.v, wide * 16, row.depth or 39
    local uo, vo = 0, 0
    if not own then uo, vo = b.picture('goldenHouse') end
    local E = 17 + 16 * ((floors or 1) - 1)
    local T = E + 10
    p.bounds(1, W - 1, 2, D - 1, E)
    p.box(1, 0, 2, W - 1, E, D - 1, 0xe7e7e7)
    for i = 0, (floors or 1) - 1 do
      runs(p, W, 64, 32, function(x, X, u) p.front(x, i * 16, 1.9, X, i * 16 + 17, uo + u, vo + 46, X - x, 17, 1.12) end)
    end
    face(p, v(11, T - .5, 1.9), v(W - 11, T - .5, 1.9), v(W - 1, E, 1.9), v(1, E, 1.9), {uo + 14, vo + 41}, {uo + 50, vo + 41}, {uo + 50, vo + 45}, {uo + 14, vo + 45}, 1)
    face(p, v(0, E, D), v(11, T, D), v(11, T, 0), v(0, E, 0), {uo + 1, vo + 14}, {uo + 10, vo + 10}, {uo + 10, vo + 40}, {uo + 1, vo + 44}, 1.05)
    face(p, v(11, T, D), v(W - 11, T, D), v(W - 11, T, 0), v(11, T, 0), {uo + 12, vo + 9}, {uo + 51, vo + 9}, {uo + 51, vo + 39}, {uo + 12, vo + 39}, 1.05)
    face(p, v(W - 11, T, D), v(W, E, D), v(W, E, 0), v(W - 11, T, 0), {uo + 53, vo + 10}, {uo + 62, vo + 14}, {uo + 62, vo + 44}, {uo + 53, vo + 40}, 1)
    for _, q in ipairs({{0, E, 11, T}, {11, T, W - 11, T}, {W - 11, T, W, E}}) do
      plain(p, v(q[1], q[2], -.1), v(q[3], q[4], -.1), v(q[3], q[4] - 1.6, -.1), v(q[1], q[2] - 1.6, -.1), 0xb56b39, 1)
      plain(p, v(q[1], q[2] - 1.6, -.1), v(q[3], q[4] - 1.6, -.1), v(q[3], q[4] - 2.8, -.1), v(q[1], q[2] - 2.8, -.1), navy, 1)
    end
    for _, s in ipairs({{0, D, 0}, {W, 0, D}}) do plain(p, v(s[1], E, s[2]), v(s[1], E, s[3]), v(s[1], E - 2.6, s[3]), v(s[1], E - 2.6, s[2]), navy, .9) end
  end
end
local function goldenBlock(wide, floors)
  return function(p, b, row)
    local v, W, D = p.v, wide * 16, row.depth or 39
    local uo, vo = b.picture('goldenBlock')
    local H1 = floors * 16 + 5
    p.bounds(1, W - 1, 1, D - 1, H1)
    p.box(1, 0, 1, W - 1, H1, D - 1, 0xdedee7)
    for i = 0, floors - 1 do
      local y = i == 0 and 0 or 5 + i * 16
      local row, high = i == 0 and 75 or 59, i == 0 and 21 or 16
      runs(p, W, 80, 24, function(x, X, u) p.front(x, y, .9, X, y + high, uo + u, vo + row, X - x, high, 1.12) end)
      p.skin(v(W - .9, y + high, 1), v(W - .9, y + high, D - 1), v(W - .9, y, D - 1), v(W - .9, y, 1), uo + 14, vo + row, 40, high, 1)
      p.skin(v(.9, y + high, D - 1), v(.9, y + high, 1), v(.9, y, 1), v(.9, y, D - 1), uo + 14, vo + row, 40, high, 1)
    end
    -- The roof: a rim round a sunk floor, from its own picture
    p.box(0, H1, 0, W, H1 + 1, D, 0xe7bd6b)
    p.box(5, H1 + 1, 4, W - 5, H1 + 1.4, D - 4, 0x84949c)
    face(p, v(5, H1 + 1.5, D - 4), v(W - 5, H1 + 1.5, D - 4), v(W - 5, H1 + 1.5, 4), v(5, H1 + 1.5, 4), {uo + 7, vo + 7}, {uo + 46, vo + 7}, {uo + 46, vo + 33}, {uo + 7, vo + 33}, 1.05)
    for _, q in ipairs({{0, 0, W, 5}, {0, D - 5, W, D}, {0, 5, 5, D - 5}, {W - 5, 5, W, D - 5}}) do p.box(q[1], H1 + 1, q[2], q[3], H1 + 5, q[4], 0xfff7d6) end
    if wide == 5 then
      local x, d = W - 32, D - 28
      p.box(x, H1 + 1, d, x + 20, H1 + 13, d + 16, 0xf7e7b5)
      p.front(x, H1 + 1.4, d - .1, x + 20, H1 + 12, uo + 48, vo + 17, 20, 11, 1.1)
      face(p, v(x, H1 + 13.1, d + 16), v(x + 20, H1 + 13.1, d + 16), v(x + 20, H1 + 13.1, d), v(x, H1 + 13.1, d), {uo + 49, vo + 3}, {uo + 67, vo + 3}, {uo + 67, vo + 16}, {uo + 49, vo + 16}, 1.1)
    end
  end
end
H.goldenDoor = goldenHouse(4, 1, true)
-- Cherrygrove's pink houses: a level roof that slopes down at its left end, and at its right end too on the wide one with the chimney
local function cherryHouse(wide)
  local whole = wide == 5
  return function(p, b)
    local v, W, D, E, T = p.v, wide * 16, 39, 17, 30
    local l, r = 24, whole and 57 or W - .5
    p.bounds(1, W - 1, 2, D - 1, E)
    p.box(1, 0, 2, W - 1, E, D - 1, 0xefe3c3)
    p.front(1, 0, 1.9, W - 1, E, 1, 46, W - 2, 17, 1.12)
    -- The gable over it, and the same at the back
    face(p, v(l, T, 1.9), v(r, T, 1.9), v(W - 1, E, 1.9), v(1, E, 1.9), {l, 34}, {r, 34}, {W - 1, 46}, {1, 46}, 1.08)
    plain(p, v(r, T, D - 1), v(l, T, D - 1), v(1, E, D - 1), v(W - 1, E, D - 1), 0xbdb252, .9)
    if not whole then plain(p, v(W - 1, T, 2), v(W - 1, T, D - 1), v(W - 1, E, D - 1), v(W - 1, E, 2), 0xefe3c3, .95) end
    window(p, 12, 49, 11, 7, 1.9, 63)
    if whole then window(p, 57, 49, 11, 7, 1.9, 63) end
    -- The roof
    face(p, v(-.5, E - .3, D + 1), v(l, T + .6, D + 1), v(l, T + .6, 0), v(-.5, E - .3, 0), {1, 17}, {23, 6.5}, {23, 30.5}, {1, 43}, 1.05)
    face(p, v(l, T + .6, D + 1), v(r, T + .6, D + 1), v(r, T + .6, 0), v(l, T + .6, 0), {24, 6}, {55, 6}, {55, 31}, {24, 31}, 1.05)
    local ends = {{-.5, E - .3, l, T + .6}, {l, T + .6, r, T + .6}}
    if whole then
      local x = r
      while x < W do
        for _, q in ipairs({{2.6, 0xe6737b}, {1.3, 0xb5524a}}) do
          local X = min(W + .5, x + q[1])
          local function high(at) return T + .6 - (at - r) / (W + .5 - r) * (T + .9 - E) end
          if X > x then plain(p, v(x, high(x), D + 1), v(X, high(X), D + 1), v(X, high(X), 0), v(x, high(x), 0), q[2], 1) end
          x = X
        end
      end
      ends[3] = {r, T + .6, W + .5, E - .3}
      chimney(p, 57.5, 14, 14, E + 2, T + 9, 3, 17, 5)
    else
      plain(p, v(W, T + .6, 0), v(W, T + .6, D + 1), v(W, T - 1.6, D + 1), v(W, T - 1.6, 0), 0xb5524a, .95)
      plain(p, v(r, T + .65, D + 1), v(W, T + .65, D + 1), v(W, T + .65, 0), v(r, T + .65, 0), 0xb5524a, 1)
    end
    for _, q in ipairs(ends) do
      plain(p, v(q[1], q[2], -.1), v(q[3], q[4], -.1), v(q[3], q[4] - 1.8, -.1), v(q[1], q[2] - 1.8, -.1), 0xc65a52, 1)
      plain(p, v(q[1], q[2] - 1.8, -.1), v(q[3], q[4] - 1.8, -.1), v(q[3], q[4] - 3, -.1), v(q[1], q[2] - 3, -.1), navy, 1)
    end
    plain(p, v(-.5, E - .3, D + 1), v(-.5, E - .3, 0), v(-.5, E - 2.4, 0), v(-.5, E - 2.4, D + 1), navy, .9)
    if whole then plain(p, v(W + .5, E - .3, 0), v(W + .5, E - .3, D + 1), v(W + .5, E - 2.4, D + 1), v(W + .5, E - 2.4, 0), navy, .9) end
  end
end
H.cherryHouse, H.cherryHouseWide = cherryHouse(4), cherryHouse(5)
for wide = 4, 6 do
  for floors = 1, 5 do H['goldenBlock' .. wide .. floors] = goldenBlock(wide, floors) end
  H['goldenHouse' .. wide .. '1'], H['goldenHouse' .. wide .. '2'] = goldenHouse(wide, 1), goldenHouse(wide, 2)
end

-- A dish on a roof that faces the street and the sky. `x` and `d` are its middle, `r` its radius.
local function dish(p, x, y, d, r)
  local v, n = p.v, 20
  local tilt = 1.02
  local s, c = math.sin(tilt), math.cos(tilt)
  -- A point `out` from the axis, `along` it from the middle of the bowl
  local cy = y + r * .92 + 3
  local function pt(turn, out, along)
    local side, up = math.sin(turn) * out, math.cos(turn) * out
    return v(x + side, cy + up * c + along * s, d + up * s - along * c)
  end
  -- The foot: a block with two arms that hold the bowl
  p.box(x - r * .9, y, d - r * .3, x + r * .9, y + 3.4, d + r * .55, 0x5a5a73)
  p.box(x - r * .84, y + 3.4, d - r * .24, x + r * .84, y + 4.2, d + r * .5, 0x8494a5)
  for _, side in ipairs({-1, 1}) do
    local a = x + side * r * .62
    p.box(a - 1.6, y + 4, d - 1, a + 1.6, cy - r * .5, d + r * .42, 0x73848c)
  end
  local rings = {{.16, -.42}, {.5, -.34}, {.8, -.17}, {1, .06}}
  local inner = {0x8c9cad, 0x9cadbd, 0xc6ced6}
  for i = 0, n - 1 do
    local a, b = i * 2 * math.pi / n, (i + 1) * 2 * math.pi / n
    -- The upper half of the bowl lies in its own shade
    local low = .5 - .5 * math.cos((a + b) / 2)
    for k = 1, 3 do
      local q, w = rings[k], rings[k + 1]
      local colour = low > .62 and (k > 1 and 0xffffff or 0xdee7ef) or low > .4 and 0xced6de or inner[k]
      p.solid(pt(a, w[1] * r, w[2] * r), pt(b, w[1] * r, w[2] * r), pt(b, q[1] * r, q[2] * r), pt(a, q[1] * r, q[2] * r), colour, 1)
      -- Its back
      p.solid(pt(b, w[1] * r, w[2] * r - .8), pt(a, w[1] * r, w[2] * r - .8), pt(a, q[1] * r, q[2] * r - .8), pt(b, q[1] * r, q[2] * r - .8), 0xb5c6d6, .95)
    end
    local o = pt(0, 0, -.44 * r)
    p.solid(o, pt(a, .16 * r, -.42 * r), pt(b, .16 * r, -.42 * r), o, 0x8494a5, 1)
    -- The rim
    p.solid(pt(a, r * 1.05, .1 * r), pt(b, r * 1.05, .1 * r), pt(b, r, .06 * r), pt(a, r, .06 * r), 0xf7f7ff, 1.1)
    p.solid(pt(b, r * 1.05, .1 * r), pt(a, r * 1.05, .1 * r), pt(a, r, .06 * r - 1), pt(b, r, .06 * r - 1), 0x949cad, 1)
  end
  -- The receiver in the middle
  local profile = {{.035, -.43}, {.05, -.1}, {.17, .0}, {.19, .1}, {.09, .26}, {0, .32}}
  for i = 0, 7 do
    local a, b = i * math.pi / 4, (i + 1) * math.pi / 4
    for k = 1, #profile - 1 do
      local q, w = profile[k], profile[k + 1]
      local colour = k < 3 and 0x5a637b or k == 5 and 0xf7f7ff or 0x9cadbd
      p.solid(pt(b, w[1] * r, w[2] * r), pt(a, w[1] * r, w[2] * r), pt(a, q[1] * r, q[2] * r), pt(b, q[1] * r, q[2] * r), colour, 1)
    end
  end
end

-- Goldenrod's Radio Tower and its wing, storey by storey. `west` and `east` say which corners of its lower storeys are cut off. The wing
-- stands against the tower, so there's none where they meet and the storeys run through.
local function radio(wide, storeys, west, east, open)
  local W, D, cut, F = wide * 16, 56, 8, 6
  return function(p, b)
    local v, high = p.v, storeys * 16 + 8
    local foot = b.d * 16 - 10
    p.bounds(1, W - 1, F, D + F, high)
    -- Corners from the west end of the front, round to the back
    local function outline(grow, low)
      local l, r = low and west or not low and true, low and east or not low and true
      local x0, x1, d0, d1 = -grow, W + grow, F - grow, F + D
      if not west then x0 = 0 end
      -- The neighbour stands right beside the lower storeys
      if low then x1 = W end
      local out = {}
      if l and west then out[1], out[2] = {x0, d0 + cut}, {x0 + cut, d0} else out[1], out[2] = {x0, d0}, {x0 + .01, d0} end
      if r then out[3], out[4] = {x1 - cut, d0}, {x1, d0 + cut} else out[3], out[4] = {x1 - .01, d0}, {x1, d0} end
      out[5], out[6] = {x1, d1}, {x0, d1}
      return out
    end
    local function prism(loop, y, Y, colour, cap)
      for i = 1, #loop do
        local a, c = loop[i], loop[i % #loop + 1]
        p.solid(v(a[1], Y, a[2]), v(c[1], Y, c[2]), v(c[1], y, c[2]), v(a[1], y, a[2]), colour, 1)
      end
      local m = v((loop[1][1] + loop[4][1]) / 2, Y, F + D / 2)
      for i = 1, #loop do
        local a, c = loop[i], loop[i % #loop + 1]
        p.solid(m, v(c[1], Y, c[2]), v(a[1], Y, a[2]), m, cap or colour, 1)
      end
    end
    for k = 0, storeys - 1 do
      -- `row` is where the storey's windows begin in the picture
      local y, low = k * 16 + (k == 0 and 0 or 5), k < 3
      local Y = k * 16 + 17
      local wall, row = outline(0, low), foot - Y
      for i = 1, #wall do
        local a, c = wall[i], wall[i % #wall + 1]
        local A, C = v(a[1], Y, a[2]), v(c[1], Y, c[2])
        local E, G = v(c[1], y, c[2]), v(a[1], y, a[2])
        local tall = Y - y
        if i == 2 then p.front(a[1], y, F, c[1], Y, a[1], row, c[1] - a[1], tall, 1.12)
        elseif i == 1 or i == 3 then face(p, A, C, E, G, {a[1], row}, {c[1], row}, {c[1], row + tall}, {a[1], row + tall}, 1.08)
        elseif i == 4 or i == 6 then
          for n = 0, 2 do
            local t, T = n / 3, (n + 1) / 3
            local d, e = a[2] + (c[2] - a[2]) * t, a[2] + (c[2] - a[2]) * T
            face(p, v(a[1], Y, d), v(a[1], Y, e), v(a[1], y, e), v(a[1], y, d), {8, foot - 28}, {23, foot - 28}, {23, foot - 18}, {8, foot - 18}, 1)
          end
        else p.solid(A, C, E, G, 0x8494a5, 1) end
      end
      prism(outline(1.6, low), Y, Y + 4, 0x5a5a73, 0x9cadc6)
      prism(outline(2.1, low), Y + 4, Y + 5, 0xb5c6de, 0xadbdd6)
    end
    -- The roof: ribs inside a pale rim
    local top = storeys * 16 + 6
    local rim = outline(1.4, storeys == 3)
    prism(rim, top, top + 1.4, 0xced6e7, 0xc6d6ef)
    local inside = outline(-2.4, storeys == 3)
    prism(inside, top + 1.4, top + 1.8, 0x7b8494, 0xadbdce)
    for x = 11, W - 8, 8 do p.box(x, top + 1.8, F + 5, x + 2.6, top + 2.5, F + D - 5, 0xcedeef) end
    open(p, v, top + 1.8, F, foot)
  end
end
H.radioTower = radio(5, 10, true, false, function(p, v, y, F, foot)
  dish(p, 40, y, F + 34, 18)
  dish(p, 64, y, F + 9, 6.6)
  -- The porch: a sign over the glass door, on two pillars
  local base = foot + 10
  p.box(33, 16, 0, 79, 34, F + 1, 0x73849c)
  p.front(33, 17, -.1, 79, 34, 33, base - 34, 46, 17, 1.12)
  p.box(32, 33.4, -.6, 80, 35, F + 1, 0xced6e7)
  p.box(32, 16, -.5, 80, 17.4, F + 1, navy)
  p.box(39, 0, .8, 48, 16, F + 1, 0xdedee7)
  p.front(39, 0, .7, 48, 16, 39.5, base - 16, 8.5, 16, 1.12)
  p.box(64, 0, .8, 73, 16, F + 1, 0xdedee7)
  p.front(64, 0, .7, 73, 16, 64, base - 16, 8.5, 16, 1.12)
  p.front(48, 0, 3.4, 64, 15, 48, base - 15.5, 16, 14, 1.12)
  p.box(47, 0, -.6, 65, .6, 4, steel)
end)
H.radioWing = radio(3, 3, false, true, function(p, v, y, F) dish(p, 23, y, F + 31, 18) end)

-- Trainer Hill: a green tower with cut corners on a grey plinth. The map ends before its top does, so the roof is made up.
function H.trainerHill(p, b)
  local v = p.v
  -- It stands on the cliff, whose last two rows of ground lie in front of its cells
  local L, R, F, D, H1 = 0, 272, -23, 118, 150
  local foot, base = 158, 8
  p.bounds(L, R, F, D, H1)
  -- The plinth, wider than the walls
  local function prism(loop, y, Y, colour, cap)
    local mx, md = 0, 0
    for _, q in ipairs(loop) do mx, md = mx + q[1] / #loop, md + q[2] / #loop end
    for i = 1, #loop do
      local a, c = loop[i], loop[i % #loop + 1]
      plain(p, v(a[1], Y, a[2]), v(c[1], Y, c[2]), v(c[1], y, c[2]), v(a[1], y, a[2]), colour, 1)
      plain(p, v(mx, Y, md), v(c[1], Y, c[2]), v(a[1], Y, a[2]), v(mx, Y, md), cap or colour, 1)
    end
  end
  local function round(out, y, Y, colour, cap)
    prism({{L - out, F + 16 - out * .4}, {L + 16 - out * .4, F - out}, {R - 16 + out * .4, F - out}, {R + out, F + 16 - out * .4}, {R + out, D}, {L - out, D}}, y, Y, colour, cap)
  end
  round(6, 0, 1.6, navy)
  round(5.6, 1.6, base - 1.4, 0x8494a5)
  round(6, base - 1.4, base, 0xb5c6ce, 0xc6d6de)
  -- The front, then the corners, then the sides in stripes like the corner's
  p.front(L + 16, base, F, R - 16, H1, 16, foot - H1, 240, H1 - base, 1.1)
  face(p, v(L, H1, F + 16), v(L + 16, H1, F), v(L + 16, base, F), v(L, base, F + 16), {.5, 0}, {15.5, 8}, {15.5, 150}, {.5, 142}, 1.1)
  face(p, v(R - 16, H1, F), v(R, H1, F + 16), v(R, base, F + 16), v(R - 16, base, F), {256.5, 8}, {271.5, 0}, {271.5, 142}, {256.5, 150}, 1.05)
  for d = F + 16, D - 1, 24 do
    local e = min(D, d + 24)
    local w = e - d
    face(p, v(R, H1, d), v(R, H1, e), v(R, base, e), v(R, base, d), {16, 8}, {16 + w * 2 / 3, 8}, {16 + w * 2 / 3, 136}, {16, 136}, .95)
    face(p, v(L, H1, e), v(L, H1, d), v(L, base, d), v(L, base, e), {16, 8}, {16 + w * 2 / 3, 8}, {16 + w * 2 / 3, 136}, {16, 136}, 1)
  end
  plain(p, v(R, H1, D), v(L, H1, D), v(L, base, D), v(R, base, D), 0x319c84, .8)
  -- The roof: a grey parapet round a sunk floor
  round(1.6, H1, H1 + 3, 0x8494a5, 0xb5c6ce)
  round(-7, H1 + 3, H1 + 3.2, 0x5a6b7b, 0x73848c)
  round(-9, H1 + 3.2, H1 + 3.4, 0x218c73, 0x319c84)
  p.box(94, H1 + 3.2, 60, 144, H1 + 15, 96, 0xb5c6ce)
  p.box(92, H1 + 15, 58, 146, H1 + 17, 98, 0x8494a5)
end

-- The wooden watchtowers: a cabin on four legs, its front from the picture
function H.watchtower(p, b)
  local v, W, D, legs, floor2, eaves, ridge = p.v, p.w, 36, 30, 33, 48, 60
  local wood, dark = 0x8c6b42, 0x4a3921
  p.bounds(4, W - 10, 2, D, eaves)
  for _, x in ipairs({5, W - 15}) do for _, d in ipairs({3, D - 6}) do p.box(x, 0, d, x + 4, legs, d + 4, wood) end end
  -- Crossed braces between the legs, in front and at the sides
  local function brace(a, c)
    p.solid({a[1], a[2] + .12, a[3]}, {c[1], c[2] + .12, c[3]}, {c[1], c[2] - .06, c[3]}, {a[1], a[2] - .06, a[3]}, wood, 1)
  end
  brace(v(8, 8, 2.9), v(W - 13, 26, 2.9)) brace(v(8, 26, 2.8), v(W - 13, 8, 2.8))
  brace(v(W - 10.9, 8, 4), v(W - 10.9, 26, D - 4)) brace(v(W - 10.8, 26, 4), v(W - 10.8, 8, D - 4))
  p.box(3, legs, 1, W - 10, floor2, D - 1, dark)
  p.box(4, floor2, 2, W - 11, eaves, D - 2, wood)
  p.front(4, floor2, 1.9, W - 11, eaves, 3, 23, 33, 14, 1.1)
  -- The roof: two slopes with the ridge along the front
  local mid = D / 2
  local edge = 0x39395a
  local function slope(d, e, light)
    p.skin(v(0, ridge, mid), v(W - 9, ridge, mid), v(W - 9, eaves - 2, d), v(0, eaves - 2, d), 1, 6, W - 10, 15, light)
    p.solid(v(0, eaves - 2, d), v(W - 9, eaves - 2, d), v(W - 9, eaves - 4, e), v(0, eaves - 4, e), edge, 1)
  end
  slope(-2, -1.6, 1.08)
  slope(D + 2, D + 1.6, .9)
  for _, x in ipairs({.2, W - 9.2}) do p.tri(v(x, ridge - .4, mid), v(x, eaves - 3, -1.5), v(x, eaves - 3, D + 1.5), 18, 10, 10, 18, 26, 18, .8) end
end

-- Trainer Hill's halls: a round white wall, a glass dome in a white ring and two coloured wings. The colour is read from the picture.
function H.dome(p, b)
  local v, cx, cd, pi = p.v, 40, 44, math.pi
  local white, grey, side = 0xf7f7ff, 0xb5bdd6, b.pixel(14, 74)
  p.bounds(8, 72, 8, 78, 34)
  -- The picture shows the building from the south and above, so each point of it has its place there
  local function spot(x, y, d) return {max(.5, min(79.5, x)), max(.5, min(93.5, 94 - y - d * .8))} end
  local function at(r, y, t) return cx + r * math.sin(t), y, cd - r * math.cos(t) end
  local function patch(r1, y1, r2, y2, t1, t2, light)
    local A, B, C, D = {at(r2, y2, t1)}, {at(r2, y2, t2)}, {at(r1, y1, t2)}, {at(r1, y1, t1)}
    face(p, v(unpack(A)), v(unpack(B)), v(unpack(C)), v(unpack(D)), spot(unpack(A)), spot(unpack(B)), spot(unpack(C)), spot(unpack(D)), light)
  end
  local n = 32
  local function ring(r1, y1, r2, y2, colour, light)
    for i = 0, n - 1 do
      local t1, t2 = i * 2 * pi / n, (i + 1) * 2 * pi / n
      if colour then
        p.solid(v(at(r2, y2, t1)), v(at(r2, y2, t2)), v(at(r1, y1, t2)), v(at(r1, y1, t1)), colour, (light or 1) * (.92 + .1 * math.cos(t1)))
      else patch(r1, y1, r2, y2, t1, t2, (light or 1) * (.97 + .08 * math.cos(t1))) end
    end
  end
  -- The wall under the dome, then the pale ring it rests on
  ring(28, 0, 28, 3, navy) ring(28, 3, 28, 14, grey) ring(28, 14, 33, 15.5, 0x7b849c)
  ring(33, 15.5, 33, 20) ring(33, 20, 31, 24)
  for k = 0, 6 do
    local e, f = k * pi / 16, (k + 1) * pi / 16
    ring(31 * math.cos(e), 24 + 22 * math.sin(e), 31 * math.cos(f), 24 + 22 * math.sin(f), nil, 1.08)
  end
  -- The frame's crown with the vent in it
  local rim, top = 31 * math.cos(7 * pi / 16), 24 + 22 * math.sin(7 * pi / 16)
  ring(rim + 4.6, top - 2.4, rim + 4.6, top + .6, grey) ring(rim + 4.6, top + .6, rim, top + 1.8, white, 1.08) ring(rim, top + 1.8, rim, top + .4, 0x5a5a73)
  ring(rim, top + .4, .01, top + 1, 0x84848c)
  -- Four fins that lean on the wall
  local fin = {{28, 23}, {34, 20.5}, {38.5, 13}, {40.5, 1}}
  for _, q in ipairs({{.52, 1.12}, {1.36, 2.02}}) do
    for _, way in ipairs({1, -1}) do
      for i = 0, 3 do
        local t1, t2 = q[1] + (q[2] - q[1]) * i / 4, q[1] + (q[2] - q[1]) * (i + 1) / 4
        if way < 0 then t1, t2 = -t2, -t1 end
        for k = 1, #fin - 1 do patch(fin[k + 1][1], fin[k + 1][2], fin[k][1], fin[k][2], t1, t2, 1.06) end
      end
      for j, t in ipairs(q) do
        for k = 1, #fin - 1 do
          local A, B = {v(at(fin[k][1], fin[k][2], t * way))}, {v(at(fin[k + 1][1], fin[k + 1][2], t * way))}
          local C, D = {v(at(fin[k + 1][1], 0, t * way))}, {v(at(fin[k][1], 0, t * way))}
          if (j == 1) == (way > 0) then p.solid(B[1], A[1], D[1], C[1], side, 1) else p.solid(A[1], B[1], C[1], D[1], side, 1) end
        end
      end
    end
  end
  -- The porch: a white hood over the door
  p.box(25, 0, 3, 55, 17, 18, navy)
  p.front(25, 0, 2.9, 55, 16.4, 25, 77.4, 30, 16.4, 1.12)
  p.box(23, 16.4, .8, 57, 26, 18, white)
  p.front(23, 16.4, .7, 57, 26, 23, 66.5, 34, 9.6, 1.1)
end
return H
