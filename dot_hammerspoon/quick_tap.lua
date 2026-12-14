-- Quick tap: fuzzy-find the buttons, links and other controls visible in the
-- focused window and press one without touching the mouse. Text fields are
-- focused instead of pressed.

local index = require("index")
local webchooser = require("webchooser")

local M = {}

local pressRoles = {
  AXButton = true,
  AXLink = true,
  AXCheckBox = true,
  AXRadioButton = true,
  AXPopUpButton = true,
  AXMenuButton = true,
  AXMenuItem = true,
  AXDisclosureTriangle = true,
}

local focusRoles = {
  AXTextField = true,
  AXTextArea = true,
  AXComboBox = true,
}

local leafRoles = {
  AXStaticText = true,
  AXImage = true,
  AXScrollBar = true,
}

-- Browsers only expose web content to accessibility clients that ask for it.
local browserBundleIDs = {
  "^com%.google%.Chrome",
  "^com%.brave%.Browser",
  "^com%.microsoft%.edgemac",
  "^company%.thebrowser%.Browser",
  "^com%.vivaldi%.Vivaldi",
  "^org%.chromium%.Chromium",
  "^org%.mozilla%.firefox",
}

local maxChoices = 200
local sliceSeconds = 0.02
local renderInterval = 0.15
local webAccessibilityDelay = 0.5

local hintFont = "AtkinsonHyperlegibleNext-Bold"
local hintTextSize = 11
local hintPadding = { x = 3, y = 1 }
local hintFill = { hex = "#006DCA", alpha = 0.95 }
local hintStroke = { hex = "#00508F", alpha = 1 }
local hintTextColor = { white = 1, alpha = 1 }

local chooser
local overlay
local overlayBounds
local targets = {}
local results = {}
local scanID = 0
local scanTimer

local now = hs.timer.secondsSinceEpoch

local function nonEmpty(s)
  if type(s) ~= "string" then return nil end
  s = index.trim((s:gsub("%s+", " ")))
  if s ~= "" then return s end
end

local function intersects(a, b)
  return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

local function collectText(element, depth, parts)
  for _, child in ipairs(element:attributeValue("AXChildren") or {}) do
    if #parts >= 8 then return end
    local role = child:attributeValue("AXRole")
    local text
    if role == "AXStaticText" then
      text = nonEmpty(child:attributeValue("AXValue"))
    elseif role == "AXImage" then
      text = nonEmpty(child:attributeValue("AXDescription")) or nonEmpty(child:attributeValue("AXTitle"))
    elseif depth > 0 then
      collectText(child, depth - 1, parts)
    end
    if text then table.insert(parts, text) end
  end
end

local function labelFor(element, role)
  local label = nonEmpty(element:attributeValue("AXTitle")) or nonEmpty(element:attributeValue("AXDescription"))
  if label then return label end
  local titleElement = element:attributeValue("AXTitleUIElement")
  if type(titleElement) == "userdata" then
    label = nonEmpty(titleElement:attributeValue("AXValue")) or nonEmpty(titleElement:attributeValue("AXTitle"))
    if label then return label end
  end
  if focusRoles[role] then return nonEmpty(element:attributeValue("AXPlaceholderValue")) end
  local parts = {}
  collectText(element, 3, parts)
  return nonEmpty(table.concat(parts, " ")) or nonEmpty(element:attributeValue("AXHelp"))
end

local function roleDescription(element, role)
  local description = nonEmpty(element:attributeValue("AXRoleDescription")) or role:gsub("^AX", "")
  return (description:gsub("^%l", string.upper))
end

local function hintFor(order)
  local n, length, span = order - 1, 2, 26 * 26
  while n >= span do
    n = n - span
    length = length + 1
    span = span * 26
  end
  local chars = {}
  for i = length, 1, -1 do
    chars[i] = string.char(97 + n % 26)
    n = n // 26
  end
  return table.concat(chars)
end

local hintTextSizes = {}

local function hintTextDimensions(length)
  if not hintTextSizes[length] then
    local size = hs.drawing.getTextDrawingSize(string.rep("M", length), { font = hintFont, size = hintTextSize })
    hintTextSizes[length] = { w = math.ceil(size.w), h = math.ceil(size.h) }
  end
  return hintTextSizes[length]
end

local function hideOverlay()
  if overlay then overlay:hide() end
end

local function renderOverlay(scored)
  if not overlay or not overlayBounds then return end
  if #scored == 0 then
    overlay:hide()
    return
  end
  local elements = {}
  for _, s in ipairs(scored) do
    local target = s.target
    local textSize = hintTextDimensions(#target.hint)
    local w, h = textSize.w + 2 * hintPadding.x, textSize.h + 2 * hintPadding.y
    local frame = {
      x = math.max(0, math.min(target.frame.x - overlayBounds.x, overlayBounds.w - w)),
      y = math.max(0, math.min(target.frame.y - overlayBounds.y, overlayBounds.h - h)),
      w = w,
      h = h,
    }
    elements[#elements + 1] = {
      type = "rectangle",
      action = "strokeAndFill",
      fillColor = hintFill,
      strokeColor = hintStroke,
      strokeWidth = 1,
      roundedRectRadii = { xRadius = 3, yRadius = 3 },
      frame = frame,
    }
    elements[#elements + 1] = {
      type = "text",
      text = target.hint:upper(),
      textFont = hintFont,
      textSize = hintTextSize,
      textColor = hintTextColor,
      textAlignment = "center",
      frame = { x = frame.x, y = frame.y + hintPadding.y, w = w, h = textSize.h },
    }
  end
  overlay:replaceElements(elements)
  overlay:show()
end

local function refresh(query)
  query = index.trim(query or chooser:query())
  local hintQuery = query:lower()
  local scored = {}
  for _, target in ipairs(targets) do
    local rank = index.rank(query, target.text, target.hint, 0)
      or (target.hint:sub(1, #hintQuery) == hintQuery and -math.huge)
    if rank then table.insert(scored, { target = target, rank = rank }) end
  end
  table.sort(scored, function(a, b)
    if a.rank == b.rank then return a.target.order < b.target.order end
    return a.rank > b.rank
  end)
  results = {}
  local choices = {}
  for i = 1, math.min(#scored, maxChoices) do
    local target = scored[i].target
    results[i] = target
    choices[i] = { text = target.text, subText = target.hint:upper() .. " · " .. target.subText, id = i }
  end
  chooser:choices(choices)
  renderOverlay(scored)
end

local function visit(element, bounds, stack)
  local role = element:attributeValue("AXRole")
  if not role then return end
  local frame = element:attributeValue("AXFrame")
  local hasArea = frame and frame.w > 1 and frame.h > 1
  local visible = hasArea and intersects(frame, bounds)
  if hasArea and not visible then return end

  if visible and (pressRoles[role] or focusRoles[role]) and element:attributeValue("AXEnabled") ~= false then
    local text = labelFor(element, role)
    if text then
      table.insert(targets, {
        element = element,
        role = role,
        text = text,
        subText = roleDescription(element, role),
        frame = frame,
        order = #targets + 1,
        hint = hintFor(#targets + 1),
      })
    end
  end

  if leafRoles[role] then return end
  local children = element:attributeValue("AXChildren") or {}
  for i = #children, 1, -1 do stack[#stack + 1] = children[i] end
end

local function stopScan()
  scanID = scanID + 1
  if scanTimer then
    scanTimer:stop()
    scanTimer = nil
  end
end

local function startScan(window, bounds, delay)
  stopScan()
  local id = scanID
  local stack = { window }
  local rendered = 0
  local lastRender = now()

  local function step()
    if id ~= scanID then return end
    local deadline = now() + sliceSeconds
    while #stack > 0 and now() < deadline do
      local element = table.remove(stack)
      visit(element, bounds, stack)
    end
    local done = #stack == 0
    if #targets > rendered and (done or now() - lastRender >= renderInterval) then
      rendered = #targets
      lastRender = now()
      refresh()
    end
    scanTimer = not done and hs.timer.doAfter(0.001, step) or nil
  end

  scanTimer = hs.timer.doAfter(delay, step)
end

local function isBrowser(app)
  local bundleID = app:bundleID() or ""
  for _, pattern in ipairs(browserBundleIDs) do
    if bundleID:match(pattern) then return true end
  end
  return false
end

local function enableWebAccessibility(app, appElement)
  local attribute = isBrowser(app) and "AXEnhancedUserInterface" or "AXManualAccessibility"
  if appElement:attributeValue(attribute) == true then return false end
  return appElement:setAttributeValue(attribute, true) and true or false
end

local function click(frame)
  local original = hs.mouse.absolutePosition()
  hs.eventtap.leftClick({ x = frame.x + frame.w / 2, y = frame.y + frame.h / 2 })
  hs.mouse.absolutePosition(original)
end

local function activate(target)
  local element = target.element
  local frame = element:attributeValue("AXFrame") or target.frame
  if focusRoles[target.role] then
    if not element:setAttributeValue("AXFocused", true) then click(frame) end
  elseif not element:performAction("AXPress") then
    click(frame)
  end
end

chooser = webchooser.new(function(choice)
  stopScan()
  hideOverlay()
  local target = choice and results[choice.id]
  targets, results = {}, {}
  if target then hs.timer.doAfter(0.05, function() activate(target) end) end
end)
chooser:queryChangedCallback(refresh)

function M.show()
  if chooser:isVisible() then
    chooser:cancel()
    return
  end
  local app = hs.application.frontmostApplication()
  if not app then return end
  local appElement = hs.axuielement.applicationElement(app)
  local window = appElement and (appElement:attributeValue("AXFocusedWindow") or appElement:attributeValue("AXMainWindow"))
  local bounds = window and window:attributeValue("AXFrame")
  if not bounds then
    hs.alert.show("No window to tap in")
    return
  end
  local justEnabled = enableWebAccessibility(app, appElement)
  targets, results = {}, {}
  overlayBounds = bounds
  if not overlay then
    overlay = hs.canvas.new(bounds)
      :level(hs.canvas.windowLevels.floating)
      :behaviorAsLabels({ "canJoinAllSpaces", "transient" })
      :clickActivating(false)
  end
  overlay:frame(bounds)
  chooser:placeholderText("Tap a button or link in " .. app:name() .. "…")
  chooser:query("")
  chooser:show()
  startScan(window, bounds, justEnabled and webAccessibilityDelay or 0)
end

return M
