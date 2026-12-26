hs.loadSpoon("EmmyLua")
hs.loadSpoon("LeftRightHotkey")
spoon.LeftRightHotkey:start()

local webchooser = require("webchooser")
local quickSwitcher = require("quick_switcher")
local emojiPicker = require("emoji_picker")
local snippetPicker = require("snippet_picker")
local fileFinder = require("file_finder")
local quickTap = require("quick_tap")
local textExpander = require("text_expander")
local hxClipboard = require("hx_clipboard")

hs.alert.show("Config reloaded", hs.screen.mainScreen())

local hotkeyLogger = hs.logger.new("hotkeys", "debug")

local function urlEncode(s)
  return s:gsub("([^%w%-%.%_%~ ])", function(c)
    return string.format("%%%02X", string.byte(c))
  end):gsub(" ", "%%20")
end

local function sendTabToDrafts()
  local script = [[
        tell application "Google Chrome"
            set tabTitle to title of active tab of front window
            set tabURL to URL of active tab of front window
            close active tab of front window
        end tell
        return tabTitle & "|||" & tabURL
    ]]
  local ok, result = hs.osascript.applescript(script)
  if ok then
    local sep = result:find("|||", 1, true)
    local title = result:sub(1, sep - 1)
    local url = result:sub(sep + 3)
    local text = urlEncode("[" .. title .. "](" .. url .. ")")
    hs.urlevent.openURL("drafts://x-callback-url/create?text=" .. text)
    hs.alert.show("Sent to Drafts: " .. title)
    hs.application.launchOrFocus("Google Chrome")
  end
end

local function saveTabToGoodLinks()
  local script = [[
        tell application "Google Chrome"
            set tabTitle to title of active tab of front window
            set tabURL to URL of active tab of front window
            close active tab of front window
        end tell
        return tabTitle & "|||" & tabURL
    ]]
  local ok, result = hs.osascript.applescript(script)
  if ok then
    local sep = result:find("|||", 1, true)
    local title = result:sub(1, sep - 1)
    local url = result:sub(sep + 3)
    hs.urlevent.openURL("goodlinks://x-callback-url/save?quick=1&url=" .. urlEncode(url) .. "&title=" .. urlEncode(title))
    hs.alert.show("Saved to GoodLinks: " .. title)
    hs.application.launchOrFocus("Google Chrome")
  end
end

local function copyTabAsMarkdown()
  local script = [[
        tell application "Google Chrome"
            set tabTitle to title of active tab of front window
            set tabURL to URL of active tab of front window
        end tell
        return tabTitle & "|||" & tabURL
    ]]
  local ok, result = hs.osascript.applescript(script)
  if ok then
    local sep = result:find("|||", 1, true)
    local title = result:sub(1, sep - 1)
    local url = result:sub(sep + 3)
    hs.pasteboard.setContents("[" .. title .. "](" .. url .. ")")
    hs.alert.show("Copied: " .. title)
  end
end

local function selectMenuItem(appName, item)
  local app = hs.application.find(appName)
  if app then app:selectMenuItem(item) end
end

local function clickAppButton(appName, matchFn, notFoundMsg)
  local app = hs.application.get(appName)
  if not app then return end
  local win = app:mainWindow()
  if not win then return end

  local function findButton(element)
    if matchFn(element:attributeValue("AXDescription") or "") then
      return element
    end
    for _, child in ipairs(element:attributeValue("AXChildren") or {}) do
      local found = findButton(child)
      if found then return found end
    end
  end

  local btn = findButton(hs.axuielement.windowElement(win))
  if btn then
    btn:performAction("AXPress")
  else
    hs.alert.show(notFoundMsg)
  end
end

local function openChromeTabInSplitView()
  clickAppButton("Google Chrome",
    function(desc) return desc:lower():find("split view", 1, true) end,
    "Split view button not found"
  )
end

local function collapseChromeTabs()
  clickAppButton("Google Chrome",
    function(desc)
      return desc:sub(1, #"Collapse Tabs") == "Collapse Tabs"
        or desc:sub(1, #"Expand Tabs") == "Expand Tabs"
    end,
    "Expand / collapse tabs button not found"
  )
end

local appHotkeys = {}

local function addAppHotkey(appName, hk)
  appHotkeys[appName] = appHotkeys[appName] or {}
  table.insert(appHotkeys[appName], hk)
  return hk
end

local function bindAppHotkey(appName, mods, key, fn)
  return addAppHotkey(appName, hs.hotkey.new(mods, key, fn))
end

local function bindLeftRightAppHotkey(appName, mods, key, fn)
  return addAppHotkey(appName, spoon.LeftRightHotkey:new(mods, key, fn))
end

local function updateAppHotkeys(frontmostName)
  for appName, hotkeys in pairs(appHotkeys) do
    for _, hk in ipairs(hotkeys) do
      if appName == frontmostName then hk:enable() else hk:disable() end
    end
  end
end

local function focusFacebookMessages()
  local chrome = hs.application.find("Google Chrome")

  local function launchProfile()
    local app = hs.application.open("Google Chrome", 5, true)
    if app then
      app:selectMenuItem({ "Profiles", "Russell (Personal)" })
    end
  end

  if not chrome or not chrome:isRunning() then
    launchProfile()
    return
  end

  if chrome:isFrontmost() then
    local ok, url = hs.osascript.applescript([[
      tell application "Google Chrome"
        if (count of windows) > 0 then
          return URL of active tab of front window
        else
          return ""
        end if
      end tell
    ]])
    if ok and type(url) == "string" and url:find("facebook.com/messages", 1, true) then
      chrome:hide()
      return
    end
  end

  -- The Personal profile always keeps Messenger as its first tab, so find the
  -- window whose first tab is Messenger, switch to that tab, and raise it.
  local ok, found = hs.osascript.applescript([[
    tell application "Google Chrome"
      repeat with w in windows
        if (count of tabs of w) > 0 and (URL of tab 1 of w contains "facebook.com/messages") then
          set active tab index of w to 1
          set index of w to 1
          activate
          return "yes"
        end if
      end repeat
      return "no"
    end tell
  ]])

  if not (ok and found == "yes") then
    launchProfile()
  end
end

local function showOrHide(appName)
  hotkeyLogger.df("showOrHide %s", appName)
  local app = hs.application.find(appName)
  if app ~= nil and app:isFrontmost() then
    app:hide()
  else
    hs.application.open(appName)
  end
end

local function moveFocusedWindowToUnit(unit)
  local win = hs.window.focusedWindow()
  if win then win:moveToUnit(unit) end
end

local function leftHalf() moveFocusedWindowToUnit({ x = 0, y = 0, w = 0.5, h = 1 }) end

local function rightHalf() moveFocusedWindowToUnit({ x = 0.5, y = 0, w = 0.5, h = 1 }) end

local function maximize()
  local win = hs.window.focusedWindow()
  if win then win:maximize() end
end

-- reasonable size (60% of screen, capped at 1025x900px, centered)
-- matches Raycast: https://manual.raycast.com/window-management#commands
local function reasonableSize()
  local win = hs.window.focusedWindow()
  if not win then return end
  local screenFrame = win:screen():frame()
  local w = math.min(screenFrame.w * 0.6, 1025)
  local h = math.min(screenFrame.h * 0.6, 900)
  win:setFrame({
    x = screenFrame.x + (screenFrame.w - w) / 2,
    y = screenFrame.y + (screenFrame.h - h) / 2,
    w = w,
    h = h,
  })
end

local function nextDisplay()
  local win = hs.window.focusedWindow()
  if win then win:moveToScreen(win:screen():next()) end
end

local function previousDisplay()
  local win = hs.window.focusedWindow()
  if win then win:moveToScreen(win:screen():previous()) end
end

local function emptyTrash()
  hs.task.new("/usr/bin/osascript", function(exitCode, _, stdErr)
    if exitCode == 0 then
      hs.alert.show("Trash emptied")
    else
      hs.alert.show("Empty Trash failed: " .. stdErr)
    end
  end, { "-e", 'tell application "Finder" to empty trash' }):start()
end

-- Server mode exits on the first keyboard/mouse/trackpad input, so stray display
-- wakes (incoming calls, notifications, Bluetooth) don't turn it off. The exiting
-- event is swallowed so it can't also trigger a hotkey (e.g. re-toggling server
-- mode) or a stray click.
local t = hs.eventtap.event.types
ServerModeKeyTap = hs.eventtap.new({
  t.keyDown, t.mouseMoved, t.scrollWheel,
  t.leftMouseDown, t.rightMouseDown, t.otherMouseDown,
}, function()
  ServerModeKeyTap:stop()
  hs.caffeinate.set("systemIdle", false)
  hs.alert.show("Server mode off", 6)
  return true
end)

local function toggleServerMode()
  if hs.caffeinate.toggle("systemIdle") then
    hs.alert.show("Server mode on")
    hs.timer.doAfter(1, function()
      hs.task.new("/usr/bin/pmset", nil, { "displaysleepnow" }):start()
      ServerModeKeyTap:start()
    end)
  else
    ServerModeKeyTap:stop()
    hs.alert.show("Server mode off")
  end
end

-- Frecency: count decayed by a 7-day half-life, so an entry used often but
-- not recently still sinks below one used less often but just now.
local frecencyHalfLifeSeconds = 7 * 24 * 3600

-- Search Menu Items chooser, mimicking Raycast's "Search Menu Items" command:
-- fuzzy-find any menu item in the frontmost app and trigger it directly.
local function menuItemShortcut(item)
  local char = item.AXMenuItemCmdChar
  if not char or char == "" then return "" end
  local glyphs = { ["\t"] = "⇥", ["\r"] = "⏎", ["\27"] = "⎋", ["\8"] = "⌫", ["\127"] = "⌦", [" "] = "Space" }
  char = glyphs[char] or char:upper()
  local modSet = {}
  for _, m in ipairs(item.AXMenuItemCmdModifiers or {}) do modSet[m] = true end
  local parts = {}
  if modSet["ctrl"] then table.insert(parts, "⌃") end
  if modSet["alt"] then table.insert(parts, "⌥") end
  if modSet["shift"] then table.insert(parts, "⇧") end
  if modSet["cmd"] then table.insert(parts, "⌘") end
  table.insert(parts, char)
  return table.concat(parts)
end

-- Expanding the "Services" submenu triggers a full system service registry
-- scan and can hang for a long time, so never recurse into it.
local function menuChildren(item)
  if item.AXTitle == "Services" then return nil end
  return item.AXChildren and item.AXChildren[1] or nil
end

local function flattenMenuItems(items, path, out)
  for _, item in ipairs(items or {}) do
    local title = item.AXTitle
    if title and title ~= "" then
      local children = menuChildren(item)
      if children and #children > 0 then
        local newPath = {}
        for _, p in ipairs(path) do table.insert(newPath, p) end
        table.insert(newPath, title)
        flattenMenuItems(children, newPath, out)
      elseif item.AXEnabled then
        local fullPath = {}
        for _, p in ipairs(path) do table.insert(fullPath, p) end
        table.insert(fullPath, title)
        table.insert(out, { title = title, path = path, fullPath = fullPath, shortcut = menuItemShortcut(item) })
      end
    end
  end
end

-- Usage is keyed per-app, since the same item title (e.g. "Close") recurs
-- across many apps' menus and shouldn't share frecency.
local function menuItemUsageKey(app, m)
  return (app:bundleID() or app:name()) .. "\31" .. table.concat(m.fullPath, "\31")
end

local function recordMenuItemUse(key)
  local usage = hs.settings.get("menuItemChooserUsage") or {}
  local entry = usage[key] or { count = 0, lastUsed = 0 }
  entry.count = entry.count + 1
  entry.lastUsed = os.time()
  usage[key] = entry
  hs.settings.set("menuItemChooserUsage", usage)
end

local function buildMenuItemChoices(app)
  local flat = {}
  flattenMenuItems(app:getMenuItems(), {}, flat)
  local icon = app:bundleID() and hs.image.imageFromAppBundle(app:bundleID()) or nil
  local usage = hs.settings.get("menuItemChooserUsage") or {}
  local now = os.time()
  local choices = {}
  for i, m in ipairs(flat) do
    local subText = table.concat(m.path, " → ")
    if m.shortcut ~= "" then
      subText = subText ~= "" and (subText .. "   " .. m.shortcut) or m.shortcut
    end
    local entry = usage[menuItemUsageKey(app, m)]
    local score = 0
    if entry then
      score = entry.count * math.exp(-(now - entry.lastUsed) / frecencyHalfLifeSeconds)
    end
    choices[i] = { text = m.title, subText = subText, image = icon, id = i, score = score }
  end
  table.sort(choices, function(a, b)
    if a.score == b.score then return a.id < b.id end
    return a.score > b.score
  end)
  return choices, flat
end

local menuItemFlat = {}
local menuItemApp = nil

local menuItemChooser = webchooser.new(function(choice)
  if not choice or not menuItemApp then return end
  local m = menuItemFlat[choice.id]
  if m then
    recordMenuItemUse(menuItemUsageKey(menuItemApp, m))
    menuItemApp:selectMenuItem(m.fullPath)
  end
end)

local function showMenuItemChooser()
  local app = hs.application.frontmostApplication()
  if not app then return end
  local choices, flat = buildMenuItemChoices(app)
  if #choices == 0 then
    hs.alert.show("No menu items found")
    return
  end
  menuItemApp = app
  menuItemFlat = flat
  menuItemChooser:choices(choices)
  menuItemChooser:query("")
  menuItemChooser:show()
end

-- Hotkeys

-- Most hotkeys are bound to the right Command key alone, via the
-- LeftRightHotkey Spoon, rather than the full hyper chord
-- (cmd+ctrl+alt+shift). The hyper chord is reserved for right-cmd+=, which
-- karabiner-elements still synthesizes into a real Hyper+= -- it is consumed
-- directly by a third-party app's own global hotkey listener (see the "other
-- hotkeys to set up" comment below), outside Hammerspoon's control.

local rightCmd = { "rCmd" }
local rightOpt = { "rAlt" }

-- These are exposed only via the hs.urlevent scheme below (e.g. for Raycast
-- or Shortcuts to trigger), not bound to a hotkey directly.
local windowCommands = {
  { name = "left-half", fn = leftHalf },
  { name = "right-half", fn = rightHalf },
  { name = "maximize", fn = maximize },
  { name = "reasonable-size", fn = reasonableSize },
  { name = "next-display", fn = nextDisplay },
  { name = "previous-display", fn = previousDisplay },
}

for _, cmd in ipairs(windowCommands) do
  hs.urlevent.bind(cmd.name, function() cmd.fn() end)
end

-- Window management: right-opt+h/l move the focused window to the left/right
-- half of the screen, right-opt+j/k maximize it or resize it to a reasonable
-- size, and right-opt+n/p move it to the next/previous display.
local windowModeCommands = {
  { key = "h", fn = leftHalf },
  { key = "l", fn = rightHalf },
  { key = "j", fn = reasonableSize },
  { key = "k", fn = maximize },
  { key = "n", fn = nextDisplay },
  { key = "p", fn = previousDisplay },
}

for _, cmd in ipairs(windowModeCommands) do
  spoon.LeftRightHotkey:bind(rightOpt, cmd.key, cmd.fn)
end

-- right-opt+e = empty trash
spoon.LeftRightHotkey:bind(rightOpt, "e", emptyTrash)

-- right-opt+r = reload hammerspoon
spoon.LeftRightHotkey:bind(rightOpt, "r", hs.reload)

-- right-opt+s = toggle server mode; turning it on also turns off the display
spoon.LeftRightHotkey:bind(rightOpt, "s", toggleServerMode)

-- App show/hide hotkeys

-- Reserved for Karabiner: rightCmd + hjkl

-- a = AI
spoon.LeftRightHotkey:bind(rightCmd, "a", function() showOrHide("Claude") end)
-- b = browser
spoon.LeftRightHotkey:bind(rightCmd, "b", function() showOrHide("Google Chrome") end)
-- c = calendar
spoon.LeftRightHotkey:bind(rightCmd, "c", function() showOrHide("Fantastical") end)
-- d = draft
spoon.LeftRightHotkey:bind(rightCmd, "d", function() showOrHide("Drafts") end)
-- e = email
spoon.LeftRightHotkey:bind(rightCmd, "e", function() showOrHide("Mimestream") end)
-- g = ghostty
if os.getenv("USER") ~= "rwblickhan" then
  spoon.LeftRightHotkey:bind(rightCmd, "g", function() showOrHide("Ghostty") end)
end
-- m = messenger
spoon.LeftRightHotkey:bind(rightCmd, "m", focusFacebookMessages)
-- n = notes
spoon.LeftRightHotkey:bind(rightCmd, "n", function() showOrHide("md.obsidian") end)
-- p = password manager
spoon.LeftRightHotkey:bind(rightCmd, "p", function() showOrHide("1Password") end)
-- r = rex
spoon.LeftRightHotkey:bind(rightCmd, "r", function() showOrHide("com.superlogical.rex") end)
-- s = slack
spoon.LeftRightHotkey:bind(rightCmd, "s", function() showOrHide("Slack") end)
-- t = todo list
spoon.LeftRightHotkey:bind(rightCmd, "t", function() showOrHide("com.culturedcode.ThingsMac") end)
-- w = walkman (music)
spoon.LeftRightHotkey:bind(rightCmd, "w", function() showOrHide("Music") end)
-- z = zoom
spoon.LeftRightHotkey:bind(rightCmd, "z", function() showOrHide("zoom.us") end)
-- / = files
spoon.LeftRightHotkey:bind(rightCmd, "/", function() showOrHide("Bloom") end)

-- cmd+shift+/ = search menu items
hs.hotkey.bind({ "cmd", "shift" }, "/", showMenuItemChooser)

-- cmd+space = quick switcher (requires disabling Spotlight's shortcut)
hs.hotkey.bind({ "cmd" }, "space", quickSwitcher.show)

-- ctrl+cmd+space = emoji picker (requires disabling the system emoji shortcut)
hs.hotkey.bind({ "ctrl", "cmd" }, "space", emojiPicker.show)

-- opt+space = snippet picker
hs.hotkey.bind({ "alt" }, "space", snippetPicker.show)

-- right-cmd+f = file finder
spoon.LeftRightHotkey:bind(rightCmd, "f", fileFinder.show)

-- right-cmd+space = quick tap: press a button or link in the focused window
spoon.LeftRightHotkey:bind(rightCmd, "space", quickTap.show)

textExpander.start()

-- ctrl+opt+c = edit clipboard in Helix
hs.hotkey.bind({ "ctrl", "alt" }, "c", hxClipboard.show)

-- other hotkeys to set up
-- right-cmd+= (karabiner-synthesized as Hyper+=) - QuickSoulver in Soulver 3
-- command+shift+v - open quick menu in Pastebot
-- ctrl+option+v - paste with last filter in Pastebot
-- cmd+shift+2 - capture history in CleanShot X
-- cmd+shift+4 - capture area in CleanShot X
-- cmd+shift+5 - all-in-one in CleanShot X

-- Drafts-specific hotkeys
bindAppHotkey("Drafts", { "ctrl", "cmd" }, "l", function() selectMenuItem("Drafts", "Link Mode") end)
bindAppHotkey("Drafts", { "ctrl", "cmd" }, "k", function() selectMenuItem("Drafts", "Kebab Case") end)
bindAppHotkey("Drafts", { "ctrl", "cmd" }, "t", function() selectMenuItem("Drafts", "Title Case") end)
bindAppHotkey("Drafts", { "ctrl" }, "o", function() selectMenuItem("Drafts", "Open Link") end)
bindAppHotkey("Drafts", { "ctrl" }, "g", function() selectMenuItem("Drafts", "Send to GoodLinks") end)
bindAppHotkey("Drafts", { "ctrl" }, "t", function() selectMenuItem("Drafts", "Send to Things") end)
bindAppHotkey("Drafts", { "ctrl" }, "c", function() selectMenuItem("Drafts", "Copy and Delete") end)

-- Chrome-specific hotkeys
bindLeftRightAppHotkey("Google Chrome", { "lCmd" }, "d", openChromeTabInSplitView)
bindAppHotkey("Google Chrome", { "cmd", "shift" }, "d", sendTabToDrafts)
bindAppHotkey("Google Chrome", { "cmd", "shift" }, "s", saveTabToGoodLinks)
bindAppHotkey("Google Chrome", { "cmd", "shift" }, "l", copyTabAsMarkdown)
bindAppHotkey("Google Chrome", { "cmd", "shift" }, "h", collapseChromeTabs)

AppHotkeyWatcher = hs.application.watcher.new(function(_, eventType, app)
  if eventType == hs.application.watcher.activated then updateAppHotkeys(app:name()) end
end)
AppHotkeyWatcher:start()
updateAppHotkeys(hs.application.frontmostApplication():name())
