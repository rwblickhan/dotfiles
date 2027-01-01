-- Opens 1Password after every screen unlock, so it can be unlocked up front
-- rather than the first time something needs a password.

local M = {}

local bundleID = "com.1password.1password"
local unlockDelay = 1

local function cancelOpen()
  if M.timer then M.timer:stop() end
  M.timer = nil
end

local function scheduleOpen()
  cancelOpen()
  M.timer = hs.timer.doAfter(unlockDelay, function()
    M.timer = nil
    hs.application.launchOrFocusByBundleID(bundleID)
  end)
end

function M.start()
  M.watcher = hs.caffeinate.watcher.new(function(event)
    if event == hs.caffeinate.watcher.screensDidUnlock then
      scheduleOpen()
    elseif event == hs.caffeinate.watcher.screensDidLock then
      cancelOpen()
    end
  end):start()
end

return M
