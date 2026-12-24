-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Papermon's solid shapes for item balls, boulders, signs and the like, one file for each.
local H = require('host')
return function(out, module, tools)
  local Props = module('props')
  for _, o in ipairs(assert(loadstring(H.read(H.data .. '/objects.lua')))()) do
    local ok, problem = xpcall(function()
      local pixels = H.read(H.data .. '/objects/' .. o.name .. '.rgba')
      local sheet = {width = o.w, height = o.h, imageData = love.image.newImageData(o.w, o.h, 'rgba8', pixels),
        quads = {[0] = love.graphics.newQuad(0, 0, o.w, o.h, o.w, o.h)}}
      local batch = Props.batch(nil, 0, 0, {})
      local placed, shadow = Props.place(batch, o.id, sheet, 0, 0, 0, 0, 0, {})
      assert(placed, 'no shape for a picture of ' .. o.w .. ' by ' .. o.h)
      local shape = batch.draws[1][1]
      tools.save(out .. '/objects/' .. o.name .. '.object', tools.blocks({
        {'META', tools.json({key = o.key, width = o.w, height = o.h, shadow = shadow or 0, ship = o.id == 108 or o.id == 151})},
        {'VERT', tools.vertexBytes(shape.vertices)}, {'INDX', tools.indexBytes(shape.indices)}, {'ARTS', pixels}}))
    end, debug.traceback)
    if not ok then print('flat ' .. o.name .. ': ' .. tostring(problem):gsub('%s+', ' ')) end
  end
end
