-- Text expander, replacing espanso: typing a trigger anywhere deletes it and
-- types the replacement in its place. Backspace straight after an expansion
-- undoes it, restoring the trigger.

local M = {}

local expansions = {
  [":date"] = function() return os.date("%Y-%m-%d") end,
  ["rwbg"] = "rwblickhan@gmail.com",
  ["rbv"] = "russell.blickhan@vanta.com",
}

local types = hs.eventtap.event.types
local resetKeys = {
  ["return"] = true,
  padenter = true,
  escape = true,
  tab = true,
  left = true,
  right = true,
  up = true,
  down = true,
  home = true,
  ["end"] = true,
  pageup = true,
  pagedown = true,
  forwarddelete = true,
}

local maxLen = 0
for trigger in pairs(expansions) do maxLen = math.max(maxLen, #trigger) end

local buffer = ""
local injecting = false
local lastExpansion

local function inject(deleteCount, text, undo)
  injecting = true
  for _ = 1, deleteCount do hs.eventtap.keyStroke({}, "delete", 0) end
  hs.eventtap.keyStrokes(text)
  hs.timer.doAfter(0.2, function()
    injecting = false
    buffer = ""
    lastExpansion = undo
  end)
end

local function expand(trigger)
  local replacement = expansions[trigger]
  if type(replacement) == "function" then replacement = replacement() end
  inject(utf8.len(trigger), replacement, { trigger = trigger, length = utf8.len(replacement) })
end

local function handle(event)
  if injecting then return false end
  local undo = lastExpansion
  lastExpansion = nil
  if event:getType() ~= types.keyDown then
    buffer = ""
    return false
  end
  local flags = event:getFlags()
  if flags.cmd or flags.ctrl then
    buffer = ""
    return false
  end
  local key = hs.keycodes.map[event:getKeyCode()]
  if key == "delete" and undo and not flags.alt then
    buffer = ""
    hs.timer.doAfter(0, function() inject(undo.length, undo.trigger) end)
    return true
  end
  if key == "delete" then
    buffer = buffer:sub(1, -2)
    return false
  end
  if resetKeys[key] then
    buffer = ""
    return false
  end
  buffer = (buffer .. (event:getCharacters() or "")):sub(-maxLen)
  for trigger in pairs(expansions) do
    if buffer:sub(-#trigger) == trigger then
      buffer = ""
      hs.timer.doAfter(0, function() expand(trigger) end)
      break
    end
  end
  return false
end

local tap = hs.eventtap.new({ types.keyDown, types.leftMouseDown, types.rightMouseDown }, handle)
local appWatcher = hs.application.watcher.new(function(_, eventType)
  if eventType == hs.application.watcher.activated then buffer = "" end
end)
local watchdog

function M.start()
  tap:start()
  appWatcher:start()
  watchdog = hs.timer.doEvery(5, function()
    if not tap:isEnabled() then tap:start() end
  end)
end

M.tap = tap
M.appWatcher = appWatcher

return M
