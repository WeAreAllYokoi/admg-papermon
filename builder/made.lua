-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

-- Things in Hoenn that get a shape of their own: Papermon's low grassy banks for the ledges, the six-sided boxes of
-- Trainer Hill's mazes, the coils of Mauville's gym, the stones for hopping on a bike, the rock over Jagged Pass's cave,
-- the signs beside the gyms, the vines on a tree with a secret base in it, the submarine in the Seafloor Cavern, the
-- Battle Frontier's flags over the sea, the Cycling Road's stairs and the sides of the ground. Each but the last has a `plan`, which asks for the pictures it needs, and a `make`, once the sheet is laid out.
local abs, floor, min, max, sqrt, pi = math.abs, math.floor, math.min, math.max, math.sqrt, math.pi
local M = {}

-- A flat shape of three or four corners that faces `way`. Each corner is {x, y, z, u, v}, in blocks.
local function sheet(m, corners, way, kind, box)
  local a, b, c = corners[1], corners[2], corners[3]
  local ex, ey, ez, fx, fy, fz = b[1] - a[1], b[2] - a[2], b[3] - a[3], c[1] - a[1], c[2] - a[2], c[3] - a[3]
  local out = (fy * ez - fz * ey) * way[1] + (fz * ex - fx * ez) * way[2] + (fx * ey - fy * ex) * way[3]
  local function tri(p, q, r)
    if out < 0 then q, r = r, q end
    m:tri(p, q, r, p[4], p[5], q[4], q[5], r[4], r[5], 1, nil, kind, box)
  end
  tri(a, b, c)
  if corners[4] then tri(a, c, corners[4]) end
end

local function whole(s) return {s.u, s.v, s.u + 1, s.v + 1} end

-- The ledges -------------------------------------------------------------------------------------------------------------------------

local EAST, WEST, SOUTH, SOUTHEAST, SOUTHWEST = 0x38, 0x39, 0x3B, 0x3E, 0x3F
local DROPS = {[EAST] = true, [WEST] = true, [SOUTH] = true, [SOUTHEAST] = true, [SOUTHWEST] = true}
-- The block with a straight run of each kind of rock: {first ledge, last ledge, the block}
local ROCK = {
  general = {{0x000, 0x1FF, 0x087}},
  general__fallarbor = {{0x21B, 0x22F, 0x21C}, {0x32C, 0x343, 0x339}},
  general__lavaridge = {{0x2E8, 0x2FD, 0x2EA}},
}
local FACE = 28

-- Which ledge a cell has, and what its rock and grass look like. `height` is the ground's height at a pixel.
function M.planLedges(g, Art, height, slot)
  local kinds, list = {}, {}
  local function at(x, z) return g.cells[g.key(x, z)] end
  local function rockOf(c)
    if c.mid >= 0x200 then
      for _, r in ipairs(ROCK[c.pair] or {}) do if c.mid >= r[1] and c.mid <= r[2] then return r[3] end end
    end
    return ROCK.general[1][3]
  end
  local function pixels(c, mid) local ts = g.sources[c.pair] return ts, ts and Art.tile(ts, mid) end
  for z = g.z0, g.z1 do for x = g.x0, g.x1 do
    local c = at(x, z)
    if c and not c.void and DROPS[c.beh] and c.pair:sub(1, 9) == 'general__' then kinds[g.key(x, z)] = c.beh end
  end end
  -- Where a run turns down from its own end, the block has no jump of its own
  local bends = {}
  for z = g.z0, g.z1 do for x = g.x0, g.x1 do
    local c, below = at(x, z), kinds[g.key(x, z + 1)]
    if c and not c.void and below and not kinds[g.key(x, z)] and c.pair:sub(1, 9) == 'general__' then
      local west, east = kinds[g.key(x - 1, z)], kinds[g.key(x + 1, z)]
      local bend = (west == SOUTH or west == SOUTHEAST) and (below == WEST or below == SOUTHWEST) and 'west'
        or (east == SOUTH or east == SOUTHWEST) and (below == EAST or below == SOUTHEAST) and 'east'
      if bend then
        -- Only when it's painted there
        local ts, rock = pixels(c, rockOf(at(x, z + 1)))
        local _, own = pixels(c, c.mid)
        local inks, n = {}, 0
        for j = 9, 14 do for i = 0, 15 do inks[Art.pixel(ts, rock, i, j)] = true end end
        for j = 0, 15 do for i = 0, 15 do if inks[Art.pixel(ts, own, i, j)] then n = n + 1 end end end
        if n >= 24 then bends[g.key(x, z)] = bend end
      end
    end
  end end
  for k, bend in pairs(bends) do kinds[k] = bend end
  -- The height of the ground beside a ledge. At the foot of a cliff's slope it's the foot's, which is as high as the ledge's own ground.
  -- Coloured rock's ledges are left: Jagged Pass has runs of them that go on past the cliff, which would be of two heights.
  local function ground(x, z, i, j)
    local n = at(x + i, z + j)
    local there = n and height((x + i) * 16 + 8, (z + j) * 16 + 8)
    if there and j < 0 and at(x, z).mid < 0x200 and n.kind == 'cliff' and n.coll == 7 then
      local own = height(x * 16 + 8, z * 16 + 8)
      if own and there > own and there - own < .54 then return own end
    end
    return there
  end
  -- An inside corner whose high ground has two heights, or is more than half a block up, keeps the voxel mod's shape, and so does a step beside it
  local rough = {}
  -- Whether a ledge is part of a run to the south that no other ledge turns off
  local first = {}
  for k, v in pairs(kinds) do first[k] = v end
  local function straight(x, z)
    if first[g.key(x, z)] ~= SOUTH then return false end
    for _, way in ipairs({-1, 1}) do
      local i = x
      while first[g.key(i, z)] == SOUTH do i = i + way end
      if first[g.key(i, z)] then return false end
    end
    return true
  end
  for z = g.z0, g.z1 do for x = g.x0, g.x1 do
    local k = g.key(x, z)
    local side = bends[k] == 'east' and 1 or bends[k] == 'west' and -1
    if side then
      local function level(i, j) return ground(x, z, i, j) end
      local beside, under = level(-side, 0), DROPS[first[g.key(x - side, z - 1)]]
      local high, above = under and beside or level(-side, -1), under and beside or level(0, -1)
      if not (high and beside and above and abs(high - beside) < .03 and abs(high - above) < .03 and high - (level(side, 1) or high) < .54) then
rough[k] = -1
        for _, d in ipairs({{side, 0}, {-side, 0}, {0, 1}}) do
          -- A level ledge beside it only keeps the old shape too when a whole step is between them
          local beside = level(d[1], d[2])
          rough[g.key(x + d[1], z + d[2])] = beside and abs(beside - (level(0, 0) or beside)) < .54 and .03 or -1
        end
      end
    end
  end end
  for z = g.z0, g.z1 do for x = g.x0, g.x1 do
    local c, kind = at(x, z), kinds[g.key(x, z)]
    if kind then
      local function level(i, j) return ground(x, z, i, j) end
      local side = (kind == EAST or kind == SOUTHEAST or kind == 'east') and 1 or (kind == WEST or kind == SOUTHWEST or kind == 'west') and -1 or 0
      local down = kind ~= EAST and kind ~= WEST
      -- Right under another ledge, the ground a turn is cut into is that one's foot, which is as high as the ground beside the turn
      local under = bends[g.key(x, z)] and DROPS[first[g.key(x - side, z - 1)]]
      local high, low = level(-side, down and not under and -1 or 0), level(side, down and 1 or 0)
      -- Where the ground is up to half a block lower on the other side, or a block along a straight run, the bank's rock goes down to it
      if high and low and high - low > -.03 and high - low < (rough[g.key(x, z)] or straight(x, z) and 1.04 or .54) then
        -- The ground it's cut into, which is the block around it that has the colours of its high side
        local ts, own = pixels(c, c.mid)
        local want, size = {}, 0
        for j = 0, down and 6 or 15 do for i = side == -1 and 9 or 0, side == 1 and 6 or 15 do
          local v = Art.pixel(ts, own, i, j)
          want[v], size = (want[v] or 0) + 1, size + 1
        end end
        local best, score = 0x001, nil
        local function try(mid)
          local _, t = pixels(c, mid)
          if not t then return end
          local has, extra = {}, 0
          for j = 0, 15 do for i = 0, 15 do
            local v = Art.pixel(ts, t, i, j)
            has[v] = true
            if not want[v] then extra = extra + 1 end
          end end
          local same = 0
          for v, n in pairs(want) do if has[v] then same = same + n end end
          local s = same / size - extra / 256
          if not score or s > score + .001 then best, score = mid, s end
        end
        try(0x001)
        for j = -2, 2 do for i = -2, 2 do
          local n = at(x + i, z + j)
          if n and not n.void and n.pair == c.pair and not kinds[g.key(x + i, z + j)] and n.coll == 0 and n.kind ~= 'grass' and n.kind ~= 'water' then try(n.mid) end
        end end
        list[#list + 1] = {x = x, z = z, y = high, drop = high - low > .03 and high - low or 0, mid = c.mid, kind = kind, floor = slot(c.pair, best, 0), rock = slot(c.pair, rockOf(kind == c.beh and c or at(x, z + 1)), 0), score = score}
      else
        kinds[g.key(x, z)] = false
      end
    end
  end end
  -- Every ledge's own block: the grass painted on it is the ground's, whichever way it faces
  local blocks = {}
  for k in pairs(first) do local c = g.cells[k] blocks[c.pair .. c.mid] = true end
  return {kinds = kinds, list = list, height = height, blocks = blocks}
end

-- Keep variation in the imported texels, as Papermon does
local function grain(x, z) return (math.sin(x * 37.19 + z * 79.43) * 16807.31) % 1 end

-- Papermon's bank (landforms.lua): a grassy incline from the ground to the edge, and a low face of rock below it
function M.makeLedges(g, m, plan)
  local kinds = plan.kinds
  local function ledge(x, z) return kinds[g.key(x, z)] and true or false end
  local function solid(x, z)
    local n = g.cells[g.key(x, z)]
    return n and not ledge(x, z) and n.kind == 'cliff' or false
  end
  for _, l in ipairs(plan.list) do
    local x, z, kind = l.x, l.z, l.kind
    local mirror, drop = kind == 'east', l.drop
    local turf, rock = whole(l.floor), {l.rock.u, l.rock.v + 9 / 16, l.rock.u + 1, l.rock.v + 15 / 16}
    local function put(p, u, v) return {mirror and 2 * x + 1 - p[1] or p[1], p[2] + l.y, p[3], u, v} end
    local function grass(...)
      local corners, first = {}, #m.vertices + 1
      for n, p in ipairs({...}) do
        local q = put(p)
        q[4], q[5] = l.floor.u + max(0, min(1, q[1] - x)), l.floor.v + max(0, min(1, q[3] - z))
        corners[n] = q
      end
      sheet(m, corners, {0, 1, 0}, 5, turf)
      -- The slope is shaded across, not in facets
      for n = first, #m.vertices do
        local v = m.vertices[n]
        for k, p in ipairs({...}) do
          local q = corners[k]
          if abs(q[1] - v[1]) + abs(q[2] - v[2]) + abs(q[3] - v[3]) < 1e-6 then v[6], v[7], v[8] = (mirror and -1 or 1) * (p[4] or 0), p[5] or 1, p[6] or 0 end
        end
      end
    end
    local function stone(way, ...)
      local corners = {}
      for n, p in ipairs({...}) do corners[n] = put(p[1], l.rock.u + max(0, min(1, p[2])), l.rock.v + p[3] / 16) end
      sheet(m, corners, {mirror and -way[1] or way[1], way[2], way[3]}, FACE, rock)
    end
    -- A face from its edge to its foot. A tall one has more courses, so that its pixels keep their size.
    local function course(way, a, b, c, d, ua, ub, uc, ud)
      if drop == 0 then
        if d then stone(way, {a, ua, 9}, {b, ub, 9}, {c, uc, 15}) stone(way, {a, ua, 9}, {c, uc, 15}, {d, ud, 15})
        else stone(way, {a, ua, 9}, {b, ub, 9}, {c, uc, 15}) end
        return
      end
      if not d then d, ud = c, uc end
      local n = drop < .54 and 2 or 3
      local function between(p, q, s) return {p[1] + (q[1] - p[1]) * s, p[2] + (q[2] - p[2]) * s, p[3] + (q[3] - p[3]) * s} end
      for k = 1, n do
        local s, e = (k - 1) / n, k / n
        local top, bottom = k == 1 and 9 or 10, k == n and 15 or 14
        local left, right, low, under = between(a, d, s), between(b, c, s), between(b, c, e), between(a, d, e)
        local ul, ur, vr, vl = ua + (ud - ua) * s, ub + (uc - ub) * s, ub + (uc - ub) * e, ua + (ud - ua) * e
        stone(way, {left, ul, top}, {right, ur, top}, {low, vr, bottom})
        if k < n or d ~= c then stone(way, {left, ul, top}, {low, vr, bottom}, {under, vl, bottom}) end
      end
    end
    local function profile(i, j, a, b, open, flush)
      local p, q = {x + i, 0, z + j}, {x + a, -drop, z + b}
      local noise = grain((mirror and x + 1 - a or x + a) + g.originX, z + b + g.originZ)
      local across = b == j
      local run = (open or across) and .5 or (11 + floor(noise * 3)) / 16
      local h = open and 1 / 16 or across and (flush and 0 or 3 / 16) or (noise < .35 and 4 or 5) / 16
      local k = {x + i + (a - i) * run, h, z + j + (b - j) * run}
      local dx, dz = k[1] - p[1], k[3] - p[3]
      local span, tilt = sqrt(dx * dx + dz * dz), h * .35
      local len = sqrt(span * span + tilt * tilt)
      k[4], k[5], k[6] = -dx * tilt / (span * len), span / len, -dz * tilt / (span * len)
      return p, k, q
    end
    local function contact(px, pz) g:contact(mirror and 2 * x + 1 - px or px, pz, .5, .36, .25, l.y - drop > .024 and l.y - drop or nil) end
    -- Where the ground beside its foot isn't as high as the foot, the side of the higher one shows
    do
      for _, e in ipairs({{0, 1, 0, 1, 1, 1}, {-1, 0, 0, 0, 0, 1}, {1, 0, 1, 0, 1, 1}}) do
        local i, j = mirror and -e[1] or e[1], e[2]
        if not ledge(x + i, z + j) then
          local function top(s)
            local px, pz = x + e[3] + (e[5] - e[3]) * s, z + e[4] + (e[6] - e[4]) * s
            if mirror then px = 2 * x + 1 - px end
            return min(0, max(-1 - drop, plan.height((px + i * .06) * 16, (pz + j * .06) * 16) - l.y))
          end
          local a, b = top(.1), top(.9)
          -- The side it falls to, or a corner's other side: not the one with the higher ground
          local foot = kind == 'west' and (j == 1 or e[1] == -1) or kind == 'east' and (j == 1 or e[1] == -1) or kind == SOUTH and j == 1
            or kind == WEST and e[1] == -1 or kind == EAST and e[1] == 1 or kind == SOUTHWEST and (j == 1 or e[1] == -1) or kind == SOUTHEAST and (j == 1 or e[1] == 1)
          if foot and max(abs(a + drop), abs(b + drop)) > .03 then
            local way = a + b + 2 * drop > 0 and -1 or 1
            stone({way * e[1], 0, way * j}, {{x + e[3], a, z + e[4]}, 0, 9}, {{x + e[5], b, z + e[6]}, 1, 9}, {{x + e[5], -drop, z + e[6]}, 1, 9 + min(6, abs(b + drop) * 16)},
              {{x + e[3], -drop, z + e[4]}, 0, 9 + min(6, abs(a + drop) * 16)})
          end
        end
      end
    end
    if kind == 'west' or kind == 'east' then
      local nw, westRim, corner = profile(0, 0, 0, 1)
      local se, southRim = profile(1, 1, 0, 1)
      grass(nw, {x + 1, 0, z}, se)
      grass(nw, se, southRim)
      grass(nw, southRim, westRim)
      local width = min(1, sqrt((southRim[1] - x) ^ 2 + (westRim[3] - z - 1) ^ 2))
      course({-1, 1, 1}, westRim, southRim, corner, nil, 0, width, width / 2)
      contact(x, z + 1)
    else
      local heel, rim, foot, openStart
      local sideways = kind == EAST or kind == WEST
      local LIP, TOE = 1 / 16, 6 / 16
      local function cap(p, k, q, dx, dz)
        local corner = {q[1], -drop, q[3]}
        if drop > 0 then
          -- The side of the step beside its end: the bank's own over lower ground, or the higher ground's over the bank
          local px, pz = (p[1] + corner[1]) / 2 - dx * .5, (p[3] + corner[3]) / 2 - dz * .5
          local across = max(abs(corner[1] - p[1]), abs(corner[3] - p[3]))
          if plan.height(px * 16, pz * 16) > l.y - drop / 2 then
            stone({dx, 0, dz}, {p, 0, 9}, {corner, across, 9 + drop * 8}, {{corner[1], 0, corner[3]}, across, 9})
          else
            stone({-dx, 0, -dz}, {p, 0, 9}, {corner, across, 9 + drop * 8}, {{p[1], -drop, p[3]}, 0, 9 + drop * 8})
          end
        end
        k[1], k[3] = k[1] + dx * LIP, k[3] + dz * LIP
        q[1], q[3] = q[1] + dx * TOE, q[3] + dz * TOE
        grass(p, k, corner)
        grass(corner, k, q)
      end
      local function section(i, j, a, b, open, flush, ends)
        local p, k, q = profile(i, j, a, b, open, flush)
        if drop > 0 and ends and not open then
          -- What it ends against goes down only to the higher ground
          local across = max(abs(q[1] - p[1]), abs(q[3] - p[3]))
          stone(ends, {p, 0, 9}, {q, across, 9 + drop * 8}, {{q[1], 0, q[3]}, across, 9})
        end
        if heel then
          local length = sqrt((q[1] - foot[1]) ^ 2 + (q[3] - foot[3]) ^ 2)
          local from = floor((1 - length) * 16 * grain(x + a + g.originX + 31, z + b + g.originZ)) / 16
          local to = from + length
          local nx, nz = (foot[3] - q[3]) / length, (q[1] - foot[1]) / length
          if openStart then cap(heel, rim, foot, nz, -nx) end
          if open then cap(p, k, q, -nz, nx) end
          grass(heel, p, k)
          grass(heel, k, rim)
          local first = #m.vertices + 1
          local way = {nx, .7, nz}
          local tl, tr = from + (openStart and LIP or 0), to - (open and LIP or 0)
          local bl, br = from + (openStart and TOE or 0), to - (open and TOE or 0)
          if open or drop > 0 then course(way, rim, k, q, foot, tl, tr, br, bl)
          else
            stone(way, {rim, tl, 9}, {k, tr, 9}, {foot, bl, 15})
            stone(way, {k, tr, 9}, {q, br, 15}, {foot, bl, 15})
          end
          -- Both triangles are lit as one face, though the edge's height changes a little
          local tilt = sideways and .53 or .8
          for n = first, #m.vertices do
            local v = m.vertices[n]
            v[6], v[7], v[8] = nx * tilt, sqrt(1 - tilt * tilt), nz * tilt
          end
          contact((foot[1] + q[1]) / 2, (foot[3] + q[3]) / 2)
        end
        heel, rim, foot, openStart = p, k, q, open
      end
      local above, below = solid(x, z - 1), solid(x, z + 1)
      local west, east = ledge(x - 1, z) or solid(x - 1, z), ledge(x + 1, z) or solid(x + 1, z)
      local north, south = above or ledge(x, z - 1), below or ledge(x, z + 1)
      local function floorTile() grass({x, -drop, z}, {x + 1, -drop, z}, {x + 1, -drop, z + 1}, {x, -drop, z + 1}) end
      if kind == SOUTHWEST then
        floorTile()
        section(1, 0, 0, 0, not north, above, not ledge(x, z - 1) and {0, 0, 1})
        section(1, 0, 0, .625)
        section(1, 0, .125, .875)
        section(1, 0, .375, 1)
        section(1, 0, 1, 1, not east, nil, not ledge(x + 1, z) and {-1, 0, 0})
      elseif kind == SOUTHEAST then
        floorTile()
        section(0, 0, 0, 1, not west, nil, not ledge(x - 1, z) and {1, 0, 0})
        section(0, 0, .625, 1)
        section(0, 0, .875, .875)
        section(0, 0, 1, .625)
        section(0, 0, 1, 0, not north, above, not ledge(x, z - 1) and {0, 0, 1})
      elseif kind == WEST then
        section(1, 0, 0, 0, not north, above, not ledge(x, z - 1) and {0, 0, 1})
        section(1, .5, 0, .5)
        section(1, 1, 0, 1, not south, below)
      elseif kind == EAST then
        section(0, 1, 1, 1, not south, below)
        section(0, .5, 1, .5)
        section(0, 0, 1, 0, not north, above, not ledge(x, z - 1) and {0, 0, 1})
      else
        section(0, 0, 0, 1, not west, nil, not ledge(x - 1, z) and {1, 0, 0})
        section(.5, 0, .5, 1)
        section(1, 0, 1, 1, not east, nil, not ledge(x + 1, z) and {-1, 0, 0})
        for i = 0, 1 do
          if solid(x + 2 * i - 1, z) then
            local p, k, q = profile(i, 0, i, 1)
            local function side(r) return {r, r[3] - z, 15 - r[2] * 16} end
            stone({2 * i - 1, 0, 0}, side(p), side(k), side(q))
          end
        end
      end
    end
  end
end

-- Trainer Hill's boxes ---------------------------------------------------------------------------------------------------------------

-- In each column of the picture, the first row of the box's top and the last of its front. The tip is in the block above, whose rows
-- are the first sixteen. The front is as many pixels high as there are rows from a corner of the lid straight down to the floor.
local LID = {[0] = 17, 16, 15, 15, 14, 14, 13, 13, 13, 14, 14, 15, 15, 16, 17}
local FOOT = {[0] = 24, 26, 27, 27, 28, 28, 29, 29, 29, 28, 28, 27, 27, 26, 24}
local BOX, TIP, HIGH = 0x22C, 0x235, 8

function M.planBoxes(cells, pair, slot)
  return {cells = cells, box = slot(pair, BOX, 0), tip = slot(pair, TIP, 0)}
end

function M.makeBoxes(g, m, plan)
  for _, c in ipairs(plan.cells) do
    local x, z = c[1], c[2]
    local function front(i) return FOOT[i] - 15 end
    local function wall(i, from, to, left)
      local s, u = plan.box, (left and i or i - 1) + .5
      local top, bottom = FOOT[left and i or i - 1] - HIGH + 1 - 16, FOOT[left and i or i - 1] + 1 - 16
      local X, U = x + i / 16, s.u + u / 16
      sheet(m, {{X, HIGH / 16, z + from / 16, U, s.v + top / 16}, {X, HIGH / 16, z + to / 16, U, s.v + top / 16}, {X, 0, z + to / 16, U, s.v + bottom / 16},
        {X, 0, z + from / 16, U, s.v + bottom / 16}}, {left and -1 or 1, 0, 0}, 0, whole(s))
    end
    for i = 0, 14 do
      local X, X1 = x + i / 16, x + (i + 1) / 16
      local lip = FOOT[i] - HIGH + 1
      local function lid(s, from, to, first)
        if to <= from then return end
        local z1, z2, v1, v2, u = z + (from - HIGH) / 16, z + (to - HIGH) / 16, s.v + (from - first) / 16, s.v + (to - first) / 16, s.u + i / 16
        sheet(m, {{X, HIGH / 16, z1, u, v1}, {X1, HIGH / 16, z1, u + 1 / 16, v1}, {X1, HIGH / 16, z2, u + 1 / 16, v2}, {X, HIGH / 16, z2, u, v2}}, {0, 1, 0}, 0, whole(s))
      end
      lid(plan.tip, LID[i], min(16, lip), 0)
      lid(plan.box, max(16, LID[i]), lip, 16)
      local s, Z = plan.box, z + front(i) / 16
      local u, v1, v2 = s.u + i / 16, s.v + (lip - 16) / 16, s.v + (FOOT[i] - 15) / 16
      sheet(m, {{X, HIGH / 16, Z, u, v1}, {X1, HIGH / 16, Z, u + 1 / 16, v1}, {X1, 0, Z, u + 1 / 16, v2}, {X, 0, Z, u, v2}}, {0, 0, 1}, 0, whole(s))
      if i == 0 then wall(0, LID[0] - HIGH, front(0), true)
      elseif front(i) > front(i - 1) then wall(i, front(i - 1), front(i), true)
      elseif front(i) < front(i - 1) then wall(i, front(i), front(i - 1), false) end
      if i == 14 then wall(15, LID[14] - HIGH, front(14), false) end
    end
    g:contact(x + .47, z + .6, .95, .9, .5)
  end
end

-- The gym's coils --------------------------------------------------------------------------------------------------------------------

-- How far a coil reaches from its middle in each row of its picture, down to the foot's last. The pin is drawn from above, and stands two
-- rows higher.
local FIRST, PIN, REACH = 1, 4, {1.4, 1.5, 1.6, 1.8, 4, 5, 6, 6.5, 7, 7, 7, 6, 5, 4, 4.5, 5, 4, 5, 4, 5, 4.5, 6, 7, 8, 8, 8, 8}
local TOPS, FEET, STEPS, TALL, BOLTS = 0x210, 0x218, 16, .9, {[0x240] = true, [0x241] = true}
-- The blocks with a coil's foot, and all that have some of a coil: those get plain floor
M.COIL_FEET = {[0x218] = true, [0x219] = true, [0x23E] = true, [0x23F] = true, [0x240] = true, [0x241] = true, [0x242] = true, [0x243] = true, [0x246] = true,
  [0x247] = true, [0x24E] = true}
M.COIL_FLOOR = {[0x210] = 0x20A, [0x211] = 0x20A, [0x236] = 0x20A, [0x237] = 0x20A, [0x250] = 0x20A, [0x251] = 0x20A}
for mid in pairs(M.COIL_FEET) do M.COIL_FLOOR[mid] = 0x20A end

-- The coil's picture without its outline, which is only drawn round what's seen from the front: the colour beside it goes on there
local OUTLINE, RIM = 0x424A6B, 0x7B849C

function M.planCoils(cells, pair, slot, ts, Art, pictures)
  for _, c in ipairs(cells) do c.slot = slot(pair, c.mid, 0) end
  local data = love.image.newImageData(16, #REACH)
  local top, foot = Art.tile(ts, TOPS), Art.tile(ts, FEET)
  for k = 1, #REACH do
    local row = max(PIN, FIRST + k - 1)
    local function own(i)
      if abs(i - 7.5) > REACH[k] - .5 then return end
      local v = Art.pixel(ts, row < 16 and top or foot, i, row % 16)
      if v ~= OUTLINE and not (v == RIM and abs(i - 7.5) > 2) then return v end
    end
    for i = 0, 15 do
      local ink = own(i)
      for d = 1, ink and 0 or 15 do
        ink = own(i < 8 and i + d or i - d)
        if ink then break end
      end
      -- The foot ends in a dark edge
      if k == #REACH then ink = RIM end
      ink = ink or 0xFFFFFF
      data:setPixel(i, k - 1, floor(ink / 65536) % 256 / 255, floor(ink / 256) % 256 / 255, ink % 256 / 255, 1)
    end
  end
  local picture = {data = data, w = 16, h = #REACH}
  pictures[#pictures + 1] = picture
  return {cells = cells, picture = picture}
end

function M.makeCoils(g, m, plan, Art)
  for _, c in ipairs(plan.cells) do
    local x, z = c.x + .5, c.z + .5
    local function edge(k)
      -- Between two rows the outline runs from one to the other
      return ((REACH[k] or REACH[k - 1]) + (REACH[k - 1] or REACH[k])) / 32
    end
    for k = 1, #REACH do
      local s = {u = plan.picture.x / 16, v = plan.picture.y / 16}
      local v1, v2 = s.v + (k - 1) / 16, s.v + k / 16
      local y1, y2 = (#REACH - k + 1) / 16 * TALL, (#REACH - k) / 16 * TALL
      local r1, r2, reach = edge(k), edge(k + 1), (REACH[k] - .5) / 16
      for n = 0, STEPS - 1 do
        local a, b = 2 * pi * n / STEPS, 2 * pi * (n + 1) / STEPS
        local sa, ca, sb, cb = math.sin(a), math.cos(a), math.sin(b), math.cos(b)
        local ua, ub = s.u + .5 + reach * sa, s.u + .5 + reach * sb
        sheet(m, {{x + r1 * sa, y1, z + r1 * ca, ua, v1}, {x + r1 * sb, y1, z + r1 * cb, ub, v1}, {x + r2 * sb, y2, z + r2 * cb, ub, v2}, {x + r2 * sa, y2, z + r2 * ca, ua, v2}},
          {sa + sb, .01, ca + cb}, 0, {s.u, s.v, s.u + 1, s.v + #REACH / 16})
      end
    end
    g:contact(x, z + .1, .95, .9, .5)
    -- Lightning painted across it stands just in front
    local ts = g.sources[c.slot.pair]
    for at = 0, BOLTS[c.mid] and 255 or -1 do
      local i, j = at % 16, floor(at / 16)
      local X, Y, Z, u, v = c.x + i / 16, (#REACH - (j + 16 - FIRST)) / 16 * TALL, z + 8.2 / 16, c.slot.u + i / 16, c.slot.v + j / 16
      if Y > 0 and Art.pixel(ts, Art.tile(ts, c.mid), i, j) ~= Art.pixel(ts, Art.tile(ts, FEET), i, j) then
        sheet(m, {{X, Y, Z, u, v}, {X + 1 / 16, Y, Z, u + 1 / 16, v}, {X + 1 / 16, Y - TALL / 16, Z, u + 1 / 16, v + 1 / 16}, {X, Y - TALL / 16, Z, u, v + 1 / 16}}, {0, 0, 1}, 0, whole(c.slot))
      end
    end
  end
end

-- The round stones for hopping on a bike -------------------------------------------------------------------------------------------------

-- A stone is painted across two blocks, its middle on the line between them. `floor` has the block each would be without it, and `at` where
-- it stands: on the block's own ground, or at the foot of the ledge or cliff painted behind it.
local STONES = {
  general__lavaridge = {picture = {0x300, 0x2FF}, floor = {[0x2FE] = 0x2EA, [0x2FF] = 0x271, [0x300] = 0x271, [0x301] = 0x2EA, [0x302] = 0x274, [0x303] = 0x271},
    at = {[0x2FE] = 'foot', [0x300] = 'ground', [0x301] = 'foot', [0x302] = 'foot', [0x303] = 'ground'}},
  general__lilycove = {picture = {0x31F, 0x327}, floor = {[0x317] = 0x087, [0x31F] = 0x001, [0x323] = 0x087, [0x327] = 0x001},
    at = {[0x317] = 'foot', [0x31F] = 'ground', [0x323] = 'foot'}},
}
local WIDE, TALL_STONE, AROUND, UP = 6 / 16, 5 / 16, 12, 4
M.STONE_HIGH = TALL_STONE

function M.stoneFloor(pair) return STONES[pair] and STONES[pair].floor end

function M.isStone(pair, mid) return STONES[pair] and STONES[pair].at[mid] ~= nil end

-- `list` has {x, z, pair, mid}, with the blocks as the map has them
function M.planStones(g, Art, height, list, tiles, pictures)
  local made, by = {}, {}
  for _, s in ipairs(list) do
    local kind, ts = STONES[s.pair], tiles(s.pair)
    if not made[s.pair] then
      local data = love.image.newImageData(12, 11)
      for j = 0, 10 do
        local tile = Art.tile(ts, kind.picture[j < 8 and 1 or 2])
        for i = 0, 11 do
          -- Only the stone: beside it goes the nearest of its own colours
          local reach = math.sqrt(max(0, 1 - ((j - 4.7) / 5.6) ^ 2)) * 5.6
          local across = max(-reach, min(reach, i - 5.5))
          local ink = Art.pixel(ts, tile, floor(7.5 + across + .5), (j + 8) % 16)
          data:setPixel(i, j, floor(ink / 65536) % 256 / 255, floor(ink / 256) % 256 / 255, ink % 256 / 255, 1)
        end
      end
      made[s.pair] = {data = data, w = 12, h = 11}
      pictures[#pictures + 1] = made[s.pair]
    end
    local own, next = height(s.x * 16 + 8, s.z * 16 + 8), height(s.x * 16 + 8, s.z * 16 + 20)
    local foot = kind.at[s.mid] == 'foot'
    local stone = {x = s.x + .5, z = s.z + (not foot and abs(own - next) > .03 and .62 or foot and 1.06 or .94), y = foot and next or own, picture = made[s.pair]}
    by[#by + 1] = stone
  end
  return by
end

function M.makeStones(g, m, stones)
  for _, s in ipairs(stones) do
    local u, v = s.picture.x / 16, s.picture.y / 16
    local box = {u, v, u + 12 / 16, v + 11 / 16}
    local function at(ring, n)
      local up, turn = pi / 2 * ring / UP, 2 * pi * n / AROUND
      local a, b, c = math.cos(up) * math.sin(turn), math.sin(up), math.cos(up) * math.cos(turn)
      -- The picture has it seen from above and in front
      return {s.x + a * WIDE, s.y + b * TALL_STONE, s.z + c * WIDE, u + (6 + a * 5.4) / 16, v + max(.1, min(10.9, 5.9 + (c - b) * .707 * 5.4)) / 16}, {a, b + .01, c}
    end
    for ring = 0, UP - 1 do for n = 0, AROUND - 1 do
      local a, way = at(ring, n)
      local b, other = at(ring, n + 1)
      local c, d = at(ring + 1, n + 1), at(ring + 1, n)
      for k = 1, 3 do way[k] = way[k] + other[k] end
      way[2] = way[2] + .2
      sheet(m, ring == UP - 1 and {a, b, c} or {a, b, c, d}, way, 0, box)
    end end
    g:contact(s.x, s.z + .06, .9, .8, .5, s.y > .024 and s.y or nil)
  end
end

-- The rock over a cave's mouth ---------------------------------------------------------------------------------------------------------

-- It's painted three blocks wide and two deep, on top of the cliff that has the mouth
local MOUND, MOUTH, SHUT = {{0x268, 0x269, 0x26A}, {0x278, nil, 0x27A}}, 0x256, 0x274
local ACROSS, BACK, SIDES, RINGS = 1.44, 1, 24, 7
local TALLEST = 1.5

-- The block in its middle, which has the top of the mouth or, while the cave is shut, more rock. Nothing when it isn't one.
function M.mound(at)
  local middle = at(1, 1)
  if middle ~= MOUTH and middle ~= SHUT then return nil end
  for j = 1, 2 do for i = 1, 3 do if MOUND[j][i] and at(i - 1, j - 1) ~= MOUND[j][i] then return nil end end end
  return middle, middle == MOUTH
end

-- `list` has {x, z, pair, middle}, with the place of its block at the north-west
function M.planMounds(Art, height, list, tiles, pictures)
  for _, s in ipairs(list) do
    local ts, data = tiles(s.pair), love.image.newImageData(48, 32)
    local function pixel(i, j) return Art.pixel(ts, Art.tile(ts, MOUND[floor(j / 16) + 1][floor(i / 16) + 1] or s.middle), i % 16, j % 16) end
    for j = 0, 31 do for i = 0, 47 do
      local ink = pixel(i, j)
      -- The mouth reaches up into the picture, but it's in the cliff: there the rock beside it goes on
      if ink % 256 >= floor(ink / 65536) % 256 then ink = pixel(i < 24 and i - 10 or i + 10, j) end
      data:setPixel(i, j, floor(ink / 65536) % 256 / 255, floor(ink / 256) % 256 / 255, ink % 256 / 255, 1)
    end end
    s.picture = {data = data, w = 48, h = 32}
    pictures[#pictures + 1] = s.picture
    s.y = height(s.x * 16 + 24, s.z * 16 + 28)
  end
  return list
end

function M.makeMounds(g, m, mounds)
  for _, s in ipairs(mounds) do
    local u, v = s.picture.x / 16, s.picture.y / 16
    local box = {u, v, u + 3, v + 2}
    -- Half a flattened ball. Its front ends straight above the cliff's edge, and its picture has it seen from above and in front.
    local function at(ring, n)
      local up, turn = pi / 2 * ring / RINGS, 2 * pi * n / SIDES
      local a, b, c = math.cos(up) * math.sin(turn), math.sin(up), math.cos(up) * math.cos(turn)
      local x, y, z = a * ACROSS, b * TALLEST, c * BACK
      local down = 1 + z - y * .55
      return {s.x + 1.5 + x, s.y + y, s.z + .98 + z, u + max(.06, min(2.94, 1.5 + x)), v + max(.12, min(1.94, down + .06))}, {a / ACROSS, b / TALLEST + .02, c / BACK}
    end
    for ring = 0, RINGS - 1 do for n = 0, SIDES - 1 do
      local a, way = at(ring, n)
      local b, other = at(ring, n + 1)
      local c, d = at(ring + 1, n + 1), at(ring + 1, n)
      for k = 1, 3 do way[k] = way[k] + other[k] end
      way[2] = way[2] + .2
      sheet(m, ring == RINGS - 1 and {a, b, c} or {a, b, c, d}, way, 0, box)
    end end
  end
end

-- The signs beside the gyms ------------------------------------------------------------------------------------------------------------

-- One is painted on two blocks, one above the other: the upper, the lower and the ground they stand on. The signs of Rustboro,
-- Lavaridge and Fortree have blocks of their own, which the voxel mod shows whole.
local SIGNS = {{0x130, 0x131, 0x001}, {0x208, 0x210, 0x124, 'general__dewford'}}
-- The row of the upper block where it starts, and what it measures in pixels: the board, and the foot below it
local HEAD, BOARD, LIFT = 9, 18, 4

-- The ground under a sign whose upper block is `mid`, or nothing when it isn't one
function M.gymSign(pair, mid, below)
  for _, s in ipairs(SIGNS) do
    if mid == s[1] and below == s[2] and (s[4] or pair) == pair and pair:sub(1, 9) == 'general__' then return s[3] end
  end
end

-- `list` has {x, z, pair, mid, below}, with the place of the upper block
function M.planSigns(Art, height, list, tiles, pictures)
  local made = {}
  for _, s in ipairs(list) do
    local at = s.pair .. s.mid
    if not made[at] then
      local ts, data = tiles(s.pair), love.image.newImageData(16, 23)
      local top, low = Art.tile(ts, s.mid), Art.tile(ts, s.below)
      local edge = Art.pixel(ts, top, 1, 13)
      for j = 0, 22 do for i = 0, 15 do
        local ink = j < 16 - HEAD and Art.pixel(ts, top, i, j + HEAD) or Art.pixel(ts, low, i, j - 16 + HEAD)
        -- The board's round corners get its edge's colour
        if j == 0 and (i < 3 or i > 13) or (j == 1 or j == BOARD - 1) and (i < 2 or i > 14) then ink = edge end
        data:setPixel(i, j, floor(ink / 65536) % 256 / 255, floor(ink / 256) % 256 / 255, ink % 256 / 255, 1)
      end end
      made[at] = {data = data, w = 16, h = 23}
      pictures[#pictures + 1] = made[at]
    end
    s.picture, s.y = made[at], height(s.x * 16 + 8, s.z * 16 + 24)
  end
  return list
end

function M.makeSigns(g, m, signs)
  for _, s in ipairs(signs) do
    local u, v = s.picture.x / 16, s.picture.y / 16
    -- A box in pixels from the lower block's north-west, with the part of the picture its front has, and one pixel for
    -- the rest
    local function box(x1, y1, z1, x2, y2, z2, front, rest)
      local function corner(x, y, z, a, b) return {s.x + x / 16, s.y + y / 16, s.z + 1 + z / 16, u + a / 16, v + b / 16} end
      local r, part = {u + rest[1] / 16, v + rest[2] / 16, u + (rest[1] + 1) / 16, v + (rest[2] + 1) / 16}, {u + front[1] / 16, v + front[2] / 16, u + front[3] / 16, v + front[4] / 16}
      local a, b = rest[1] + .5, rest[2] + .5
      sheet(m, {corner(x1, y2, z2, front[1], front[2]), corner(x2, y2, z2, front[3], front[2]), corner(x2, y1, z2, front[3], front[4]), corner(x1, y1, z2, front[1], front[4])}, {0, 0, 1}, 0, part)
      sheet(m, {corner(x1, y2, z1, a, b), corner(x2, y2, z1, a, b), corner(x2, y2, z2, a, b), corner(x1, y2, z2, a, b)}, {0, 1, 0}, 0, r)
      sheet(m, {corner(x1, y2, z1, a, b), corner(x1, y2, z2, a, b), corner(x1, y1, z2, a, b), corner(x1, y1, z1, a, b)}, {-1, 0, 0}, 0, r)
      sheet(m, {corner(x2, y2, z1, a, b), corner(x2, y2, z2, a, b), corner(x2, y1, z2, a, b), corner(x2, y1, z1, a, b)}, {1, 0, 0}, 0, r)
      sheet(m, {corner(x1, y2, z1, a, b), corner(x2, y2, z1, a, b), corner(x2, y1, z1, a, b), corner(x1, y1, z1, a, b)}, {0, 0, -1}, 0, r)
    end
    box(1, LIFT, 6, 16, LIFT + BOARD, 9, {1, 0, 16, BOARD}, {1, 4})
    box(5, 1, 6.5, 12, LIFT, 8.5, {5, BOARD, 12, BOARD + 3}, {5, BOARD + 1})
    box(2, 0, 5, 15, 2, 10, {3, BOARD + 2, 14, BOARD + 3}, {4, BOARD + 2})
    g:contact(s.x + .53, s.z + 1.5, 1.1, .6, .5, s.y > .024 and s.y or nil)
  end
end

-- The Battle Frontier's flags over the sea ----------------------------------------------------------------------------------------------

-- The upper left of a flag's four blocks, and the water they're drawn on
M.FLAG, M.SEA = 0x3C6, 0x170

-- `list` has {x, z, pair}, with the place of that block. A flag's foot is on the wall south of its blocks.
function M.planFlags(Art, height, list, tiles, pictures)
  local made = {}
  for _, s in ipairs(list) do
    if not made[s.pair] then
      local ts, data, inks = tiles(s.pair), love.image.newImageData(32, 32), {}
      local sea = Art.tile(ts, M.SEA)
      for j = 0, 31 do for i = 0, 31 do
        local ink = Art.pixel(ts, Art.tile(ts, M.FLAG + floor(j / 16) * 8 + floor(i / 16)), i % 16, j % 16)
        if ink ~= Art.pixel(ts, sea, i % 16, j % 16) then
          inks[j * 32 + i] = true
          data:setPixel(i, j, floor(ink / 65536) % 256 / 255, floor(ink / 256) % 256 / 255, ink % 256 / 255, 1)
        end
      end end
      made[s.pair] = {data = data, w = 32, h = 32, inks = inks}
      pictures[#pictures + 1] = made[s.pair]
    end
    s.picture, s.y = made[s.pair], height(s.x * 16 + 8, s.z * 16 + 40)
  end
  return list
end

function M.makeFlags(m, flags)
  for _, s in ipairs(flags) do
    local u, v, inks = s.picture.x / 16, s.picture.y / 16, s.picture.inks
    local front, back = s.z + 2, s.z + 2 - 2 / 16
    local box = {u, v, u + 2, v + 2}
    for _, face in ipairs({{front, 1}, {back, -1}}) do
      local z = face[1]
      sheet(m, {{s.x, s.y + 2, z, u, v}, {s.x + 2, s.y + 2, z, u + 2, v}, {s.x + 2, s.y, z, u + 2, v + 2}, {s.x, s.y, z, u, v + 2}}, {0, 0, face[2]}, 0, box)
    end
    -- Its edges, each in its own pixel's colour
    for at = 0, 32 * 32 - 1 do if inks[at] then
      local i, j = at % 32, floor(at / 32)
      local a, b = u + (i + .5) / 16, v + (j + .5) / 16
      local x1, x2, y1, y2 = s.x + i / 16, s.x + (i + 1) / 16, s.y + 2 - j / 16, s.y + 2 - (j + 1) / 16
      local ink = {u + i / 16, v + j / 16, u + (i + 1) / 16, v + (j + 1) / 16}
      local function edge(xa, ya, xb, yb, way)
        sheet(m, {{xa, ya, back, a, b}, {xb, yb, back, a, b}, {xb, yb, front, a, b}, {xa, ya, front, a, b}}, way, 0, ink)
      end
      if i == 0 or not inks[at - 1] then edge(x1, y1, x1, y2, {-1, 0, 0}) end
      if i == 31 or not inks[at + 1] then edge(x2, y1, x2, y2, {1, 0, 0}) end
      if not inks[at - 32] then edge(x1, y1, x2, y1, {0, 1, 0}) end
      if not inks[at + 32] then edge(x1, y2, x2, y2, {0, -1, 0}) end
    end end
  end
end

-- The vines on a tree that a player has made a secret base in ---------------------------------------------------------------------------

-- The tree's two lower blocks. Each half can have a base of its own: here's the block with its vine, and the one without.
local VINES = {[0x036] = 0x026, [0x037] = 0x027}

function M.isVine(pair, mid) return VINES[mid] and pair:sub(1, 9) == 'general__' end

-- `list` has {x, z, pair, mid}, with the block's place. The picture is what the vine changes on it.
function M.planVines(Art, height, list, tiles, pictures)
  local made = {}
  for _, s in ipairs(list) do
    local at = s.pair .. s.mid
    if not made[at] then
      local ts, data = tiles(s.pair), love.image.newImageData(16, 16)
      local bare, grown = Art.tile(ts, VINES[s.mid]), Art.tile(ts, s.mid)
      for j = 0, 15 do for i = 0, 15 do
        local ink = Art.pixel(ts, grown, i, j)
        if ink ~= Art.pixel(ts, bare, i, j) then data:setPixel(i, j, floor(ink / 65536) % 256 / 255, floor(ink / 256) % 256 / 255, ink % 256 / 255, 1) end
      end end
      made[at] = {data = data, w = 16, h = 16}
      pictures[#pictures + 1] = made[at]
    end
    s.picture, s.y = made[at], height(s.x * 16 + 8, s.z * 16 + 8)
  end
  return list
end

function M.makeVines(m, vines)
  for _, s in ipairs(vines) do
    local u, v = s.picture.x / 16, s.picture.y / 16
    -- Down the front of the tree, which leans back
    local high, low, front, back = s.y + 1.6, s.y + .42, s.z + 1.74, s.z + 1.64
    sheet(m, {{s.x, high, back, u, v}, {s.x + 1, high, back, u + 1, v}, {s.x + 1, low, front, u + 1, v + 1}, {s.x, low, front, u, v + 1}}, {0, .2, 1}, 0,
      {u, v, u + 1, v + 1})
  end
end

-- The submarine in the Seafloor Cavern ------------------------------------------------------------------------------------------------

-- Its picture is on two rows of four blocks. The row below them has its shadow painted on, and here it casts one itself.
local SUB = {pair = 'general__underwater', {0x2E4, 0x2E5, 0x2E6, 0x2E7}, {0x2E0, 0x2E1, 0x2E2, 0x2E3}, floor = 0x228}
-- How far its middle is from its front in pixels, and how high its keel is over the floor
local BEAM, KEEL = 9, .5

-- Whether a block is the first of its picture
function M.isSub(pair, mid) return pair == SUB.pair and mid == SUB[1][1] end

-- What's under it, on three rows of blocks
M.SUB_FLOOR = SUB.floor

function M.planSub(Art, height, list, tiles, pictures)
  for _, s in ipairs(list) do
    local ts, ink = tiles(SUB.pair), {}
    for j, row in ipairs(SUB) do for i, mid in ipairs(row) do
      local t = Art.tile(ts, mid)
      for y = 0, 15 do for x = 0, 15 do ink[((j - 1) * 16 + y) * 64 + (i - 1) * 16 + x] = Art.pixel(ts, t, x, y) end end
    end end
    -- The water round it has the colours of the floor's block and of the cliff behind. What they reach from the edges isn't the
    -- submarine, and of the rest only the largest piece is.
    local around = {}
    for _, mid in ipairs({SUB.floor, 0x21E, 0x21C, 0x21A}) do
      local t = Art.tile(ts, mid)
      for y = 0, 15 do for x = 0, 15 do around[Art.pixel(ts, t, x, y)] = true end end
    end
    local seen = {}
    local function fill(from, inside)
      local stack, found = {from}, {}
      seen[from] = true
      while #stack > 0 do
        local at = table.remove(stack)
        found[#found + 1] = at
        local x, y = at % 64, floor(at / 64)
        for _, d in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
          local u, v = x + d[1], y + d[2]
          local to = v * 64 + u
          if u >= 0 and u < 64 and v >= 0 and v < 32 and not seen[to] and inside(to) then
            seen[to] = true
            stack[#stack + 1] = to
          end
        end
      end
      return found
    end
    local function water(at) return around[ink[at]] end
    for at = 0, 64 * 32 - 1 do
      local x, y = at % 64, floor(at / 64)
      if (x == 0 or x == 63 or y == 0 or y == 31) and not seen[at] and water(at) then fill(at, water) end
    end
    local hull = {}
    for at = 0, 64 * 32 - 1 do
      if not seen[at] then
        local piece = fill(at, function() return true end)
        if #piece > #hull then hull = piece end
      end
    end
    local data = love.image.newImageData(64, 32)
    s.solid = {}
    for _, at in ipairs(hull) do
      local c = ink[at]
      s.solid[at] = true
      data:setPixel(at % 64, floor(at / 64), floor(c / 65536) % 256 / 255, floor(c / 256) % 256 / 255, c % 256 / 255, 1)
    end
    s.picture, s.y = {data = data, w = 64, h = 32}, height(s.x * 16 + 32, s.z * 16 + 24)
    pictures[#pictures + 1] = s.picture
  end
  return list
end

function M.makeSubs(g, m, subs)
  for _, s in ipairs(subs) do
    -- The further a pixel is from the picture's edge, the thicker it is there: the hull is round and the fins are thin
    local thick = {}
    for at in pairs(s.solid) do
      local x, y, far = at % 64, floor(at / 64), BEAM
      for v = max(-1, y - BEAM), min(32, y + BEAM) do for u = max(-1, x - BEAM), min(64, x + BEAM) do
        if u < 0 or u > 63 or v < 0 or v > 31 or not s.solid[v * 64 + u] then far = min(far, sqrt((u - x) ^ 2 + (v - y) ^ 2)) end
      end end
      thick[at] = max(1, floor(sqrt(far * (2 * BEAM - far)) + .5))
    end
    local function deep(x, y) return x >= 0 and x < 64 and y >= 0 and thick[y * 64 + x] or 0 end
    local u, v, middle = s.picture.x / 16, s.picture.y / 16, s.z + 1.45
    for y = 0, 31 do for x = 0, 63 do
      local d = deep(x, y)
      if d > 0 then
        local a, b = u + (x + .5) / 16, v + (y + .5) / 16
        local box = {u + x / 16, v + y / 16, u + (x + 1) / 16, v + (y + 1) / 16}
        local x1, x2, y1, y2 = s.x + x / 16, s.x + (x + 1) / 16, s.y + KEEL + (32 - y) / 16, s.y + KEEL + (31 - y) / 16
        local function quad(way, ...)
          local corners = {}
          for n, p in ipairs({...}) do corners[n] = {p[1], p[2], p[3], a, b} end
          sheet(m, corners, way, 0, box)
        end
        for side = -1, 1, 2 do
          local z = middle + side * d / 16
          quad({0, 0, side}, {x1, y1, z}, {x2, y1, z}, {x2, y2, z}, {x1, y2, z})
          -- Its edges, where the pixel beside it is less deep
          for _, n in ipairs({{-1, 0, x1, x1}, {1, 0, x2, x2}, {0, -1, y1}, {0, 1, y2}}) do
            local e = deep(x + n[1], y + n[2])
            if e < d then
              local near = middle + side * e / 16
              if n[2] == 0 then quad({n[1], 0, 0}, {n[3], y1, near}, {n[3], y1, z}, {n[3], y2, z}, {n[3], y2, near})
              else quad({0, -n[2], 0}, {x1, n[3], near}, {x2, n[3], near}, {x2, n[3], z}, {x1, n[3], z}) end
            end
          end
        end
      end
    end end
  end
end

-- The stairs from the Cycling Road down to the ground ----------------------------------------------------------------------------------

-- The block that is all steps, the one with the railing, and how many steps a block has. Then three pixels of the railing:
-- its blue, its pale side and the grey under it
local FLIGHT, RAILING, TREADS = {'general__mauville', 0x2D4}, 0x36A, 8
local BLUE, PALE, GREY = {5, 6}, {2, 6}, {0, 6}

-- `cellAt` gives a map's cell, `height` the ground's height at a pixel. Also gives the cells the stairs are on.
function M.planFlights(cellAt, height, slot, x0, x1, z0, z1)
  local list, on = {}, {}
  local function is(x, z) local c = cellAt(x, z) return c and c.pair == FLIGHT[1] and c.mid == FLIGHT[2] end
  for z = z0, z1 do for x = x0, x1 do
    if is(x, z) and not is(x - 1, z) and not is(x, z - 1) then
      local wide, deep = 1, 1
      while is(x + wide, z) do wide = wide + 1 end
      while is(x, z + deep) do deep = deep + 1 end
      local high, low = height(x * 16 + 8, z * 16 - 8), height(x * 16 + 8, (z + deep) * 16 + 8)
      if high - low > .5 then
        list[#list + 1] = {x = x, z = z, wide = wide, deep = deep, high = high, low = low, steps = slot(FLIGHT[1], FLIGHT[2], 0), railing = slot(FLIGHT[1], RAILING, 0)}
        for j = 0, deep - 1 do for i = 0, wide - 1 do on[(x + i) .. ':' .. (z + j)] = true end end
      end
    end
  end end
  return list, on
end

function M.makeFlights(m, flights)
  for _, f in ipairs(flights) do
    local n = f.deep * TREADS
    local rise, run = (f.high - f.low) / n, 1 / TREADS
    local function plain(pixel) return f.railing.u + (pixel[1] + .5) / 16, f.railing.v + (pixel[2] + .5) / 16 end
    local function quad(way, pixel, ...)
      local u, v = plain(pixel)
      local corners = {}
      for k, p in ipairs({...}) do corners[k] = {p[1], p[2], p[3], u, v} end
      sheet(m, corners, way, 0, {u - .5 / 16, v - .5 / 16, u + .5 / 16, v + .5 / 16})
    end
    for k = 0, n - 1 do
      local y, z, row = f.high - (k + 1) * rise, f.z + k * run, k % TREADS * 2
      for i = 0, f.wide - 1 do
        local x, u, v = f.x + i, f.steps.u, f.steps.v
        -- The riser gets the dark row of the picture and the tread the light one
        local function strip(way, a, b, c, d, r)
          sheet(m, {{a[1], a[2], a[3], u, v + r / 16}, {b[1], b[2], b[3], u + 1, v + r / 16}, {c[1], c[2], c[3], u + 1, v + (r + 1) / 16}, {d[1], d[2], d[3], u, v + (r + 1) / 16}}, way, 0,
            {u, v + r / 16, u + 1, v + (r + 1) / 16})
        end
        strip({0, 0, 1}, {x, y + rise, z}, {x + 1, y + rise, z}, {x + 1, y, z}, {x, y, z}, row + 1)
        strip({0, 1, 0}, {x, y, z}, {x + 1, y, z}, {x + 1, y, z + run}, {x, y, z + run}, row)
      end
      for _, side in ipairs({{f.x, -1}, {f.x + f.wide, 1}}) do
        quad({side[2], 0, 0}, GREY, {side[1], y, z}, {side[1], y, z + run}, {side[1], f.low, z + run}, {side[1], f.low, z})
      end
    end
    -- A railing on each side: two rails that go down with the steps, and a post every half block
    local slope = (f.high - f.low) / f.deep
    for _, side in ipairs({{f.x - 1 / 16, f.x + 1 / 16}, {f.x + f.wide - 1 / 16, f.x + f.wide + 1 / 16}}) do
      local a, b = side[1], side[2]
      local function rail(up, thick, pixel)
        local y1, y2, zz = f.high + up / 16, f.low + up / 16, f.z + f.deep
        local t = thick / 16
        quad({0, 1, .3}, pixel, {a, y1, f.z}, {b, y1, f.z}, {b, y2, zz}, {a, y2, zz})
        quad({-1, 0, 0}, pixel, {a, y1, f.z}, {a, y2, zz}, {a, y2 - t, zz}, {a, y1 - t, f.z})
        quad({1, 0, 0}, pixel, {b, y1, f.z}, {b, y2, zz}, {b, y2 - t, zz}, {b, y1 - t, f.z})
        quad({0, 0, 1}, pixel, {a, y2, zz}, {b, y2, zz}, {b, y2 - t, zz}, {a, y2 - t, zz})
      end
      rail(11, 2, BLUE)
      rail(6, 1, PALE)
      for k = 0, f.deep * 2 do
        local z = min(f.z + k / 2, f.z + f.deep - 1 / 16)
        local y = f.high - (z - f.z) * slope
        quad({0, 0, 1}, PALE, {a, y + 9 / 16, z + 1 / 16}, {b, y + 9 / 16, z + 1 / 16}, {b, max(f.low, y - 2 / 16), z + 1 / 16}, {a, max(f.low, y - 2 / 16), z + 1 / 16})
        quad({-1, 0, 0}, PALE, {a, y + 9 / 16, z}, {a, y + 9 / 16, z + 1 / 16}, {a, max(f.low, y - 2 / 16), z + 1 / 16}, {a, max(f.low, y - 2 / 16), z})
        quad({1, 0, 0}, PALE, {b, y + 9 / 16, z}, {b, y + 9 / 16, z + 1 / 16}, {b, max(f.low, y - 2 / 16), z + 1 / 16}, {b, max(f.low, y - 2 / 16), z})
      end
    end
  end
end

-- The sides of the ground --------------------------------------------------------------------------------------------------------------

-- Where the ground drops from a block to the next, the voxel mod often leaves out the side, and one sees through to nothing.
-- `add(x, z, way, top, low, ...)` gets each such side in pixels, a quarter of a block wide: `way` is 'south', 'east' or 'west'. After them
-- come the higher block's place and the lower one's.
local QUARTER, STEEP = 4, 6
function M.sides(faces, skip, add)
  -- The lowest face that points up is the ground: over it can be a lamp, a flag or a bridge
  local floors, walls = {}, {}
  -- The maps around this one are in it too, west and north of 0
  local function key(x, z) return (x + 1024) * 8192 + z + 1024 end
  for _, f in ipairs(faces) do
    local a, b, c, d = f[2], f[3], f[4], f[5] or f[4]
    local lx, hx, ly, hy, lz, hz = 1e9, -1e9, 1e9, -1e9, 1e9, -1e9
    for _, q in ipairs({a, b, c, d}) do lx, hx, ly, hy, lz, hz = min(lx, q[1]), max(hx, q[1]), min(ly, q[2]), max(hy, q[2]), min(lz, q[3]), max(hz, q[3]) end
    local ex, ey, ez, gx, gy, gz = b[1] - a[1], b[2] - a[2], b[3] - a[3], c[1] - a[1], c[2] - a[2], c[3] - a[3]
    local nx, ny, nz = ey * gz - ez * gy, ez * gx - ex * gz, ex * gy - ey * gx
    local len = sqrt(nx * nx + ny * ny + nz * nz)
    if len > 1e-6 then
      if abs(ny) > .3 * len then
        for i = floor(lx / QUARTER), math.ceil(hx / QUARTER) - 1 do for k = floor(lz / QUARTER), math.ceil(hz / QUARTER) - 1 do
          local px, pz = (i + .5) * QUARTER, (k + .5) * QUARTER
          if px >= lx and px <= hx and pz >= lz and pz <= hz then
            local y = max(ly, min(hy, a[2] - (nx * (px - a[1]) + nz * (pz - a[3])) / ny))
            local at = key(i, k)
            floors[at] = min(floors[at] or y, y)
          end
        end end
      end
      if abs(ny) < .8 * len then walls[#walls + 1] = {lx, hx, ly, hy, lz, hz, abs(nx) > .5 * len, abs(nz) > .5 * len} end
    end
  end
  -- Which walls stand near each quarter
  local near = {}
  for n, w in ipairs(walls) do
    for i = floor((w[1] - 3) / QUARTER), floor((w[2] + 3) / QUARTER) do for k = floor((w[5] - 3) / QUARTER), floor((w[6] + 3) / QUARTER) do
      local at = key(i, k)
      near[at] = near[at] or {}
      near[at][#near[at] + 1] = n
    end end
  end
  for at, y in pairs(floors) do
    local i, k = floor(at / 8192) - 1024, at % 8192 - 1024
    for _, way in ipairs({{'south', 0, 1}, {'east', 1, 0}, {'west', -1, 0}}) do
      local u, v = i + way[2], k + way[3]
      -- Only where two blocks meet
      local edge = floor(i / 4) ~= floor(u / 4) or floor(k / 4) ~= floor(v / 4)
      local low = edge and floors[key(u, v)]
      if low and y - low > STEEP and not skip(floor(i / 4), floor(k / 4), floor(u / 4), floor(v / 4)) then
        local covered, foot = 0, y
        -- One that runs along this edge, past the middle of the quarter
        local south = way[1] == 'south'
        local middle = ((south and i or k) + .5) * QUARTER
        for _, list in ipairs({near[at] or {}, near[key(u, v)] or {}}) do for _, n in ipairs(list) do
          local w = walls[n]
          if w[south and 8 or 7] and w[south and 1 or 5] <= middle and w[south and 2 or 6] >= middle then
            covered, foot = max(covered, min(y, w[4]) - max(low, w[3])), min(foot, w[3])
          end
        end end
        -- Or one that ends above the lower ground
        if covered >= (y - low) * .3 then y = foot end
        if y - low > STEEP then
          if way[1] == 'south' then add(i * QUARTER, (k + 1) * QUARTER, 'south', y, low, floor(i / 4), floor(k / 4), floor(u / 4), floor(v / 4))
          else add((way[1] == 'east' and i + 1 or i) * QUARTER, k * QUARTER, way[1], y, low, floor(i / 4), floor(k / 4), floor(u / 4), floor(v / 4)) end
        end
      end
    end
  end
end

return M
