-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
function love.conf(t)
  t.identity = 'papermon-builder'
  t.window, t.modules.window, t.modules.graphics = nil, false, false
  t.modules.audio, t.modules.sound, t.modules.physics, t.modules.joystick = false, false, false, false
end
