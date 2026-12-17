-- Edits the selected text, or the clipboard when nothing is selected, in a
-- Helix editor (CodeMirror with codemirror-helix-keybindings) rendered in an
-- hs.webview. :w copies the buffer to the clipboard, :q closes the editor, and
-- :wq or :x does both. Closing after a write also pastes the buffer into the
-- app the editor was opened from. Dragging the bar at the top of the editor
-- moves it around the screen.
--
-- The editor's JavaScript is built by build-hx-editor into hx_editor.js.

local M = {}

local width = 900
local height = 620
local margin = 24
local cornerRadius = 14
local handleHeight = 18
local name = "hxClipboard"
local timeout = 0.5
local pollInterval = 0.02
local pasteDelay = 0.1
local bundlePath = hs.configdir .. "/hx_editor.js"

local html = [[
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<style>
  :root {
    color-scheme: light dark;
    --bg: rgba(246, 246, 246, 0.97);
    --fg: #1d1d1f;
    --sep: rgba(0, 0, 0, 0.1);
    --border: rgba(0, 0, 0, 0.12);
    --mono: ui-monospace, "SF Mono", Menlo, monospace;
  }
  @media (prefers-color-scheme: dark) {
    :root {
      --bg: rgba(36, 36, 38, 0.97);
      --fg: #f5f5f7;
      --sep: rgba(255, 255, 255, 0.1);
      --border: rgba(255, 255, 255, 0.14);
    }
  }
  html, body {
    margin: 0;
    background: transparent;
    font: 14px var(--mono);
    color: var(--fg);
    overflow: hidden;
  }
  #panel {
    margin: MARGINpx;
    height: calc(100vh - 2 * MARGINpx);
    background: var(--bg);
    border-radius: RADIUSpx;
    box-shadow: 0 0 0 0.5px var(--border), 0 12px 32px rgba(0, 0, 0, 0.3);
    overflow: hidden;
  }
  #handle {
    height: HANDLEpx;
    display: flex;
    align-items: center;
    justify-content: center;
    cursor: grab;
  }
  #handle::after {
    content: "";
    width: 36px;
    height: 4px;
    border-radius: 2px;
    background: var(--sep);
  }
  #editor { height: calc(100% - HANDLEpx); }
</style>
</head>
<body>
<div id="panel"><div id="handle"></div><div id="editor"></div></div>
<script>
document.getElementById("handle").addEventListener("mousedown", (event) => {
  if (event.button !== 0) return;
  event.preventDefault();
  webkit.messageHandlers.hxClipboard.postMessage({ type: "drag" });
});
</script>
<script>
]]

local webview
local ready = false
local visible = false
local pendingText
local previousApp
local previousWindow
local opening = false
local written
local timer
local dragTap

local function eval(fn, ...)
  local args = {}
  for i, arg in ipairs({ ... }) do args[i] = hs.json.encode({ arg }):sub(2, -2) end
  webview:evaluateJavaScript(string.format("%s(%s)", fn, table.concat(args, ",")))
end

local function restoreFocus()
  if previousWindow and previousWindow:isVisible() then
    previousWindow:focus()
  elseif previousApp then
    previousApp:activate()
  end
end

local function stopDrag()
  if not dragTap then return end
  dragTap:stop()
  dragTap = nil
end

local function drag()
  stopDrag()
  if not visible or not hs.mouse.getButtons().left then return end
  local start = hs.mouse.absolutePosition()
  local origin = webview:topLeft()
  local types = hs.eventtap.event.types
  dragTap = hs.eventtap.new({ types.leftMouseDragged, types.leftMouseUp }, function(event)
    if event:getType() == types.leftMouseUp then
      stopDrag()
    else
      local position = event:location()
      webview:topLeft({ x = origin.x + position.x - start.x, y = origin.y + position.y - start.y })
    end
    return false
  end):start()
end

local function close()
  if not visible then return end
  visible = false
  stopDrag()
  webview:hide()
  restoreFocus()
  if written then
    hs.pasteboard.setContents(written)
    hs.timer.doAfter(pasteDelay, function() hs.eventtap.keyStroke({ "cmd" }, "v", 0) end)
  end
end

local function handleMessage(message)
  if message.type == "ready" then
    ready = true
    if pendingText then
      eval("setText", pendingText)
      pendingText = nil
    end
  elseif message.type == "write" then
    written = message.text
    hs.pasteboard.setContents(message.text)
  elseif message.type == "copy" then
    hs.pasteboard.setContents(message.text)
  elseif message.type == "read" then
    eval("clipboardRead", message.id, hs.pasteboard.getContents() or "")
  elseif message.type == "drag" then
    drag()
  elseif message.type == "close" then
    close()
  end
end

local function create()
  local file = io.open(bundlePath, "r")
  if not file then return false end
  local bundle = file:read("a")
  file:close()

  local page = html:gsub("MARGIN", tostring(margin)):gsub("RADIUS", tostring(cornerRadius))
    :gsub("HANDLE", tostring(handleHeight))
    .. bundle .. "\n</script>\n</body>\n</html>\n"

  local content = hs.webview.usercontent.new(name)
  content:setCallback(function(message) handleMessage(message.body) end)

  webview = hs.webview.new({ x = 0, y = 0, w = 1, h = 1 }, {}, content)
    :windowStyle({ "borderless" })
    :transparent(true)
    :shadow(false)
    :allowTextEntry(true)
    :level(hs.drawing.windowLevels.floating)
    :behaviorAsLabels({ "canJoinAllSpaces", "transient" })
    :html(page)
  return true
end

local function open(text)
  written = nil
  local frame = (previousWindow and previousWindow:screen() or hs.screen.mainScreen()):frame()
  local w = math.min(width, frame.w - 2 * margin) + 2 * margin
  local h = math.min(height, frame.h - 2 * margin) + 2 * margin
  webview:frame({
    x = frame.x + (frame.w - w) / 2,
    y = frame.y + (frame.h - h) / 2,
    w = w,
    h = h,
  })

  if ready then
    eval("setText", text)
  else
    pendingText = text
  end

  visible = true
  hs.focus()
  webview:show()
end

function M.show()
  if not webview and not create() then
    hs.alert.show("Helix editor isn't built; run build-hx-editor")
    return
  end

  if visible then
    hs.focus()
    webview:hswindow():focus()
    eval("focusEditor")
    return
  end

  if opening then return end
  opening = true
  previousWindow = hs.window.focusedWindow()
  previousApp = hs.application.frontmostApplication()

  local saved = hs.pasteboard.readAllData()
  local started = hs.timer.secondsSinceEpoch()
  timer = hs.timer.waitUntil(function()
    local mods = hs.eventtap.checkKeyboardModifiers()
    return not (mods.ctrl or mods.alt or mods.cmd or mods.shift) or hs.timer.secondsSinceEpoch() > started + timeout
  end, function()
    hs.pasteboard.clearContents()
    local count = hs.pasteboard.changeCount()
    local deadline = hs.timer.secondsSinceEpoch() + timeout
    hs.eventtap.keyStroke({ "cmd" }, "c", 0)
    timer = hs.timer.waitUntil(function()
      return hs.pasteboard.changeCount() ~= count or hs.timer.secondsSinceEpoch() > deadline
    end, function()
      opening = false
      local text
      if hs.pasteboard.changeCount() ~= count then text = hs.pasteboard.getContents() end
      hs.pasteboard.writeAllData(saved)
      if text == nil or text == "" then text = hs.pasteboard.getContents() end
      open(text or "")
    end, pollInterval)
  end, pollInterval)
end

return M
