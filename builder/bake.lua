-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Builds whole maps with Papermon's own builders and no graphics card, and hands back what a renderer needs.
local H = require('host')
local B = {}
local function noop() end

-- love.graphics without a window: images and canvases are sizes, meshes and batches keep what they're given.
local function sized(w, h, extra)
  local t = extra or {}
  t.w, t.h = w, h
  t.getDimensions = function() return w, h end
  t.getWidth, t.getHeight = function() return w end, function() return h end
  t.setFilter, t.setWrap, t.release = noop, noop, noop
  return t
end
local G = {}
function B.graphics()
  for _, k in ipairs({'setCanvas', 'clear', 'setShader', 'setDepthMode', 'setBlendMode', 'setColor', 'setColorMask', 'setScissor',
    'origin', 'push', 'pop', 'draw', 'setPointSize', 'setMeshCullMode', 'scale', 'translate', 'rectangle'}) do G[k] = noop end
  G.getRendererInfo = function() return 'OpenGL', '', '', '' end
  G.getSupported = function() return {instancing = true, glsl3 = true} end
  G.getCanvasFormats = function() return {r8 = true, rg8 = true, r16f = true, depth24 = true, rgba16f = true} end
  G.newCanvas = function(w, h) return sized(w, h, {canvas = true}) end
  G.newImage = function(data) return sized(data:getWidth(), data:getHeight(), {data = data.clone and data:clone() or data}) end
  G.newQuad = function(x, y, w, h) return {x = x, y = y, w = w, h = h, getViewport = function() return x, y, w, h end} end
  G.newSpriteBatch = function(image)
    local b, colour = {image = image, list = {}}, {1, 1, 1, 1}
    function b:setColor(r, g, bl, a) colour = {r, g, bl, a} end
    function b:add(...) self.list[#self.list + 1] = {colour, ...} end
    function b:setTexture(t) self.image = t end
    b.release = noop
    return b
  end
  G.newMesh = function(format, vertices) return {format = format, points = type(vertices) == 'table' and vertices or nil, release = noop} end
  G.isActive = function() return true end
  G.drawInstanced = noop
  G.newShader = function() return {send = noop, release = noop} end
  love.graphics = G
end

-- One origin for every map joined to another, so the wind and random variation run on across an edge.
local origins
local function origin(id)
  local maps = H.maps()
  if not origins then
    origins = {}
    -- Every map of the game keeps the place it had before mods changed a size or a connection
    local first, raw, added = {}, H.raw(), {}
    local ids = {}
    for k, m in pairs(maps) do
      local was = raw[k].first
      first[k] = was and {connections = was.connections, midLayout = was} or m
      local list = raw[k].added and added or ids
      list[#list + 1] = k
    end
    table.sort(ids, function(a, b)
      -- The region's first town leads, so its own origin is zero as in the original
      local x, y = a == H.root, b == H.root
      if x ~= y then return x end
      return a < b
    end)
    for _, k in ipairs(ids) do
      if not origins[k] then
        origins[k] = {0, 0}
        for _, e in ipairs(H.Map.computeWorld(first, k, 1000)) do origins[e.id] = origins[e.id] or {e.ox, e.oy} end
      end
    end
    -- A mod's own map takes its place from one it's connected to
    table.sort(added)
    for _, k in ipairs(added) do
      local world = origins[k] and {} or H.Map.computeWorld(maps, k, 1000)
      local x, y = 0, 0
      for _, e in ipairs(world) do
        if origins[e.id] then x, y = origins[e.id][1] - e.ox, origins[e.id][2] - e.oy break end
      end
      origins[k] = origins[k] or {x, y}
      for _, e in ipairs(world) do origins[e.id] = origins[e.id] or {x + e.ox, y + e.oy} end
    end
  end
  return origins[id]
end

B.origin = origin

function B.build(id, module, padX, padZ, level)
  local maps, def = H.maps(), H.maps()[id]
  H.Map.enter(id)
  local Grid, Mesh, Terrain, Water, Idle = module('grid'), module('mesh'), module('terrain'), module('water'), module('idle')
  if H.shapes then H.shapes.cells(Grid) end
  local l = def.midLayout
  local cx, cz = math.floor(l.width / 2), math.floor(l.height / 2)
  local rx, rz = cx + 1 + padX, cz + 1 + padZ
  local outdoor = def.mapType <= 3
  local wide = outdoor and 8 or nil
  local fringe
  if outdoor then
    fringe = H.Map.computeWorld(maps, id, 4, rx + 8 - math.min(cx, l.width - 1 - cx), rz + 8 - math.min(cz, l.height - 1 - cz))
    module('gates').extend(fringe, maps, id, def)
  end
  local g = Grid.new(def, cx, cz, rx, rz, nil, false, fringe, false, maps, nil, wide)
  assert(g, 'no grid for ' .. id)
  local indoors = def.mapType == 8 and not Grid.coastal(def) or def.mapType == 9
  g.officeDepth = indoors and module('camera').officeDepth(Grid.canonical(l.pair), level) or nil
  local o = origin(id)
  g.originX, g.originZ = o[1], o[2]
  local m = Mesh.new(g.texture, g.x0, g.z0)
  Terrain.draw(m, g)
  g:prepareContact()
  if m.hasGlass or #m.indices > 768 then m:partition(g, 8) end
  Water.prepare(g)
  g.still = Idle.room(g, m)
  if H.shapes then H.shapes.perches(m, g, Mesh) end
  return g, m
end
return B
