-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Writes built maps: <out>/<map>.field, and the models they repeat as <out>/models/<hash>.model
local ffi, bit = require('ffi'), require('bit')
local H, B = require('host'), require('bake')
local floor = math.floor

-- A file is a list of named blocks: 4 letters, the byte length, the bytes. The whole of it is zlib-compressed.
local function pack(kind, values)
  local a = ffi.new(kind .. '[?]', math.max(1, #values), values)
  return ffi.string(a, #values * ffi.sizeof(kind))
end
local function blocks(list)
  local out = {}
  for _, b in ipairs(list) do out[#out + 1] = b[1] .. pack('uint32_t', {#b[2]}) .. b[2] end
  return love.data.compress('string', 'zlib', table.concat(out), 6)
end
local function save(path, text)
  local f, problem = io.open(path, 'wb')
  local written = f and f:write(text)
  if f then
    local closed, last = f:close()
    written, problem = written and closed, last
  end
  if not written then
    -- A full disk: no map after this one can be written either, so the builder stops
    if f then os.remove(path) end
    H.unwritten = path .. " couldn't be written: " .. tostring(problem or 'the disk may be full')
    error(H.unwritten, 0)
  end
end
local function json(v)
  local t = type(v)
  if t == 'number' then assert(v == v and math.abs(v) < 1e9) return ('%.9g'):format(v) end
  if t == 'boolean' then return tostring(v) end
  if t == 'string' then return '"' .. v:gsub('[\\"]', '\\%0') .. '"' end
  local out = {}
  if v[1] ~= nil or next(v) == nil then
    for _, e in ipairs(v) do out[#out + 1] = json(e) end
    return '[' .. table.concat(out, ',') .. ']'
  end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do out[#out + 1] = json(k) .. ':' .. json(v[k]) end
  return '{' .. table.concat(out, ',') .. '}'
end

local function vertexBytes(vertices)
  local a, n = ffi.new('float[?]', #vertices * 16), 0
  for _, v in ipairs(vertices) do
    for i = 1, 16 do a[n] = v[i] n = n + 1 end
  end
  return ffi.string(a, n * 4)
end
local function indexBytes(indices)
  local a = ffi.new('uint32_t[?]', #indices)
  for i, v in ipairs(indices) do a[i - 1] = v - 1 end
  return ffi.string(a, #indices * 4)
end

local known = {}
local function model(out, build, Mesh)
  if known[build] then return known[build] end
  local shape = Mesh.new({getDimensions = function() return 16, 16 end})
  shape.solids = {}
  build(shape)
  shape:join()
  local v, i = vertexBytes(shape.vertices), indexBytes(shape.indices)
  local name = love.data.encode('string', 'hex', love.data.hash('md5', v .. i))
  -- Another builder may be writing the same model: whichever is first keeps its file, and they're equal
  local file = out .. '/models/' .. name .. '.model'
  local own = file .. '.' .. H.part
  save(own, blocks({{'VERT', v}, {'INDX', i}}))
  if not os.rename(own, file) then os.remove(own) end
  known[build] = {name = name, bounds = Mesh.bounds(shape)}
  return known[build]
end

local function stamps(batch)
  local out = {}
  for _, s in ipairs(batch and batch.list or {}) do
    local c = s[1]
    for _, v in ipairs({c[1], c[2], c[3], c[4], s[2], s[3], s[5], s[6]}) do out[#out + 1] = v end
  end
  return pack('float', out)
end

local function export(out, id, module, view, version)
  local Mesh = module('mesh')
  local g, m
  if H.voxels then g, m = require('hoenn').build(id, module, 28, 30, H.voxels) else g, m = B.build(id, module, 28, 30, view or 1) end
  local W, D = g.x1 - g.x0 + 1, g.z1 - g.z0 + 1
  local list = {}
  local meta = {map = id, x0 = g.x0, z0 = g.z0, x1 = g.x1, z1 = g.z1, originX = g.originX, originZ = g.originZ,
    width = g.layout.width, height = g.layout.height, mapType = g.def.mapType,
    -- A room of a region with a table borrows a FireRed tileset's name for its shapes. Its pictures are its own.
    primary = g.def.midLayout.realPair or g.primary,
    outdoor = not not g.outdoor, cave = not not g.cave, climb = not not g.climb, setBack = g.setBack or nil, whole = not not g.whole,
    office = not not g.officeWall, narrowDeck = not not g.narrowDeck, springs = not not g.springs,
    contactHeight = g.contactHeight or 2, datum = g.datum or 0, streetDepth = g.overlook and g.overlook.depth or g.below or 0,
    textureWidth = g.texture.w, textureHeight = g.texture.h, viewDepth = Mesh.viewDepth(g), raised = g.upperBatch ~= nil,
    lit = g.lights ~= nil, doorFront = g.doorFront or .946}
  list[#list + 1] = {'VERT', vertexBytes(m.vertices)}
  list[#list + 1] = {'INDX', indexBytes(m.indices)}

  -- Runs of triangles with their bounds, glass apart
  local runs = {}
  for _, c in ipairs(g.chunks and g.chunks.list or {{first = 1, count = #m.indices, minX = -1e6, maxX = 1e6, minZ = -1e6, maxZ = 1e6, minY = -1e6, maxY = 1e6}}) do
    for _, v in ipairs({c.first - 1, c.count, c.pass == 'glass' and 1 or 0, c.minX, c.maxX, c.minY, c.maxY, c.minZ, c.maxZ}) do runs[#runs + 1] = v end
  end
  list[#list + 1] = {'RUNS', pack('float', runs)}

  meta.models = {}
  local rows = {}
  for _, build in ipairs(g.instanceOrder or {}) do
    local k, placed = model(out, build, Mesh), g.instances[build]
    meta.models[#meta.models + 1] = {name = k.name, count = #placed, bounds = k.bounds}
    for _, r in ipairs(placed) do for i = 1, 9 do rows[#rows + 1] = r[i] end end
  end
  list[#list + 1] = {'INST', pack('float', rows)}

  -- Which tile goes where on the map's sheet, by tileset pair
  meta.pairs = {}
  local names, cells = {}, {}
  local bySheet = {}
  for ts, b in pairs(g.batches) do names[#names + 1] = ts.pair bySheet[ts.pair] = b end
  table.sort(names)
  for _, name in ipairs(names) do
    local n, slots = 0, {}
    for slot in pairs(bySheet[name].positions or {}) do slots[#slots + 1] = slot end
    table.sort(slots)
    for _, slot in ipairs(slots) do
      local at = bySheet[name].positions[slot]
      for i = 1, #at, 2 do
        cells[#cells + 1], cells[#cells + 2], cells[#cells + 3] = slot, at[i], at[i + 1]
        n = n + 1
      end
    end
    meta.pairs[#meta.pairs + 1] = {name = name, count = n}
  end
  if H.shapes then cells = H.shapes.placements(g, meta, cells) end
  -- Hoenn's sheet holds each tile wherever it was asked for: whole, or only its part under or over characters
  if g.sheet then
    local modes, by = {}, {}
    for _, s in ipairs(g.sheet) do
      if not by[s.pair] then by[s.pair] = {} names[#names + 1] = s.pair end
      table.insert(by[s.pair], s)
    end
    table.sort(names)
    for _, name in ipairs(names) do
      for _, s in ipairs(by[name]) do
        cells[#cells + 1], cells[#cells + 2], cells[#cells + 3] = s.mid, s.u * 16, s.v * 16
        modes[#modes + 1] = s.mode
      end
      meta.pairs[#meta.pairs + 1] = {name = name, count = #by[name]}
    end
    list[#list + 1] = {'MODE', pack('uint8_t', modes)}
    local pixels = {}
    meta.pictures = {}
    for _, p in ipairs(g.pictures) do
      meta.pictures[#meta.pictures + 1] = {p.x, p.y, p.w, p.h}
      pixels[#pixels + 1] = p.data:getString()
    end
    list[#list + 1] = {'PICS', table.concat(pixels)}
  end
  list[#list + 1] = {'TILE', pack('uint16_t', cells)}
  local trim = {}
  for _, p in ipairs(g.trimMesh and g.trimMesh.points or {}) do for i = 1, 6 do trim[#trim + 1] = p[i] end end
  list[#list + 1] = {'TRIM', pack('float', trim)}

  list[#list + 1] = {'CONT', stamps(g.contactBatch)}
  list[#list + 1] = {'RAIS', stamps(g.upperBatch)}
  list[#list + 1] = {'GLOW', stamps(g.lights)}

  if g.water then
    local w = g.water
    meta.water = {x = w.x, z = w.z, X = w.X, Z = w.Z, low = w.low or 0, high = w.high or 0}
    list[#list + 1] = {'SHOR', w.distance.data:getString()}
    local spans = {}
    for _, r in ipairs(w.runs) do spans[#spans + 1], spans[#spans + 2], spans[#spans + 3] = r.x, r.z, r.right end
    list[#list + 1] = {'WRUN', pack('int16_t', spans)}
  end

  -- What a character needs to know of each cell, and how high the ground is along both ways through it
  local flags, heights, doors, ledges, props, seats = {}, {}, {}, {}, {}, {}
  meta.feet = {}
  meta.inFront = g.inFront
  for z = g.z0, g.z1 do
    for x = g.x0, g.x1 do
      local c, k = g:at(x, z), g.key(x, z)
      local b = g.building[k]
      local f = 0
      if not c or c.void then f = 1 end
      if c then
        if c.overhead then f = f + 2 end
        if c.obstacle or b then f = f + 4 end
        if g:blocked(x, z) then f = f + 8 end
        if c.water and c.coll == 0x29 and c.beh == 0x15 then f = f + 16 end
        if c.beh == 0x28 then f = f + 32 end
        if c.serviceEdge then f = f + 64 end
        if c.seat then f = f + 128 end
        if c.beh == 0x28 or c.ledgeSurface then
          for _, v in ipairs({x, z, c.plate or 0, c.ledgeSurface and #c.ledgeSurface or 0}) do ledges[#ledges + 1] = v end
          for _, p in ipairs(c.ledgeSurface or {}) do for i = 1, 3 do ledges[#ledges + 1] = p[i] end end
        end
        -- A thing in a cave can have a door too
        b = b or g.entrances and g.entrances[k]
        if b and c.beh >= 0x60 and c.beh <= 0x6f then
          local p = z + .946
          for _, v in ipairs({x, z, (b.support or 0) + (g.grade and g.grade(p) or 0), b.doorHeight or 1.24}) do doors[#doors + 1] = v end
        end
      end
      flags[#flags + 1] = f
      local prop, ledge = g.propHeights and g.propHeights[k], g.ledgeDepth and g.ledgeDepth[k]
      if prop or ledge then for _, v in ipairs({x, z, prop or -1e6, ledge or 0}) do props[#props + 1] = v end end
      if not (c and c.distant) then
        local row, flat = {}, true
        for i = 0, 31 do
          local u, v = x + (i < 16 and i / 16 or 0), z + (i < 16 and 0 or (i - 16) / 16)
          local y = g:surface(u, v)
          row[i + 1] = y
          if y ~= 0 then flat = false end
        end
        if not flat then
          heights[#heights + 1], heights[#heights + 2] = x, z
          for i = 1, 32 do heights[#heights + 1] = row[i] end
        end
        if g.narrowDeck and g:footOffset(x, z) ~= 0 then meta.feet[#meta.feet + 1] = {x, z, g:footOffset(x, z)} end
      end
    end
  end
  list[#list + 1] = {'CELL', pack('uint8_t', flags)}
  list[#list + 1] = {'HIGH', pack('float', heights)}
  list[#list + 1] = {'DOOR', pack('float', g.doors or doors)}
  list[#list + 1] = {'LEDG', pack('float', ledges)}
  list[#list + 1] = {'PROP', pack('float', props)}
  -- The ground under bridges that one can walk or surf below: a cell and how high it is
  list[#list + 1] = {'UNDR', pack('float', g.unders or {})}
  if g.anchors then
    meta.anchors = {}
    for k, a in pairs(g.anchors) do if type(a) == 'table' and type(a[1]) == 'table' and a[4] then meta.anchors[k] = {a[1], a[2], a[3], a[4]} end end
    if next(meta.anchors) == nil then meta.anchors = nil end
  end
  table.insert(list, 1, {'META', json(meta)})
  local text = blocks(list)
  assert(not H.short, 'not enough memory')
  save(out .. '/' .. id .. (view and '@' .. view or '') .. (version and '~' .. version or '') .. '.field', text)
  return #text, #m.vertices
end

-- Pictures are let go of the first time, and their memory the second
local function clean() collectgarbage() collectgarbage() end

-- With `parts` builders at work, each takes every parts-th map, from its own place on. `only` names the one map to build instead, or is the
-- place to go on from. Lua keeps the memory a big map took, so a builder stops after one, or after many maps, with the place for the next.
local BIG, MANY = 700 * 1024, 40
return function(out, papermon, root, part, parts, only)
  B.graphics()
  H.Tiles.ensureAlt = function() end
  H.root, H.part = root, part
  local _, module = H.papermon(papermon)
  local from = tonumber(only)
  if from then only = nil end
  -- When maps are marked, only those are built: what mods changed, beside a region that's there
  local marked
  for _, raw in pairs(H.raw()) do marked = marked or raw.build end
  if part == 1 and not from and not marked then require('objects')(out, module, {save = save, blocks = blocks, json = json, vertexBytes = vertexBytes, indexBytes = indexBytes}) end
  local ids = {}
  for id in pairs(H.maps()) do if not marked or H.raw()[id].build then ids[#ids + 1] = id end end
  table.sort(ids)
  if only then ids, part, parts = {only}, 1, 1 end
  local since, big = 0, false
  for n = from or part, #ids, parts do
    local id = ids[n]
    H.short = false
    local ok, problem = xpcall(function()
      if H.shapes then module = H.fresh(id, papermon) end
      -- Papermon builds this kind of office to another depth for each of its views, so the other two get a file of their own
      if not H.voxels and module('grid').canonical(H.maps()[id].midLayout.pair) == module('mesh').officePair then
        for view = 2, 3 do export(out, id, module, view) end
      end
      return export(out, id, module)
    end, debug.traceback)
    -- The same map with blocks the game changes while it's played, for the pieces the setup cuts out of it (FieldPieces.cs)
    local raw = H.raw()[id]
    for version, changed in ipairs(ok and raw.versions or {}) do
      local own, pair, blocks = raw.blocks, raw.pair, {}
      for i, block in ipairs(own) do blocks[i] = changed.blocks[i] or block end
      raw.blocks, raw.pair, H.maps()[id].midLayout = blocks, changed.pair or pair, nil
      ok, problem = xpcall(function() return export(out, id, module, nil, version) end, debug.traceback)
      raw.blocks, raw.pair, H.maps()[id].midLayout = own, pair, nil
      if H.unwritten then error(H.unwritten, 0) end
      if not ok and not only then break end
      if not ok then
        -- It was built by itself this time, so another try won't help: the map goes without this version
        print('lost ' .. id .. '~' .. version .. ': ' .. tostring(problem):gsub('%s+', ' '))
        ok = true
      end
      print('version ' .. id .. '~' .. version)
      since, big = since + 1, big or collectgarbage('count') > BIG
      clean()
    end
    if H.unwritten then error(H.unwritten, 0) end
    print((ok and 'built ' or 'failed ') .. id .. (ok and '' or ': ' .. tostring(problem):gsub('%s+', ' ')))
    since, big = since + 1, big or collectgarbage('count') > BIG
    if (big or since >= MANY) and n + parts <= #ids then
      print('next ' .. n + parts)
      return
    end
    io.stdout:flush()
    clean()
  end
end
