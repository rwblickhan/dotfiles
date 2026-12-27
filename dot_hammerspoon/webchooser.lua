-- A drop-in subset of hs.chooser rendered in an hs.webview, so it can have
-- rounded corners and a native-looking translucent panel.
--
-- Supported: new(callback, options), choices(table), query(string), placeholderText(string),
-- queryChangedCallback(fn), interceptCallback(fn), completeCallback(fn), show(),
-- hide(), cancel(), isVisible(). An interceptCallback returning true for a
-- selected choice keeps the chooser open and skips the callback. The
-- completeCallback is called with the selected choice when Tab is pressed.
-- Choices use hs.chooser's shape: { text, subText, image, ... }, plus an
-- optional `detail` shown at the end of the row. Without a
-- queryChangedCallback, choices are filtered by the words in the query.
--
-- The selected choice's `answer`, if it has one, is shown after the query.
--
-- options.grid = true lays choices out as a grid of `text` cells (e.g. emoji),
-- grouped under headers by each choice's `section`, with the selected choice's
-- subText and `detail` shown in a footer. options.columns sets the column count.
--
-- options.shortcuts lists keys that, pressed with cmd, call the
-- shortcutCallback(fn) with the key and the selected choice.
--
-- chip(string) shows a chip before the query, or hides it when nil. Pressing
-- Delete with an empty query calls the chipRemovedCallback(fn).
--
-- options.hints lists key hints to show in a bar along the bottom, each
-- { keys = { "⌘", "F" }, label = "…" }. A hint with folderOnly = true is hidden
-- unless the selected choice has `folder` set.
--
-- Dragging the bar at the top moves the panel until it's next shown.

local M = {}
M.__index = M

local width = 720
local rowHeight = 48
local inputHeight = 56
local visibleRows = 9
local margin = 24
local cornerRadius = 14
local handleHeight = 18
local iconSize = 64
local defaultColumns = 10
local cellHeight = 60
local footerHeight = 44

local html = [[
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<style>
  :root {
    color-scheme: light dark;
    --bg: rgba(246, 246, 246, 0.94);
    --fg: #1d1d1f;
    --sub: rgba(60, 60, 67, 0.6);
    --sep: rgba(0, 0, 0, 0.1);
    --sel: rgba(0, 0, 0, 0.07);
    --border: rgba(0, 0, 0, 0.12);
    --chip-bg: rgba(0, 122, 255, 0.12);
    --chip-fg: #007aff;
  }
  @media (prefers-color-scheme: dark) {
    :root {
      --bg: rgba(36, 36, 38, 0.94);
      --fg: #f5f5f7;
      --sub: rgba(235, 235, 245, 0.55);
      --sep: rgba(255, 255, 255, 0.1);
      --sel: rgba(255, 255, 255, 0.1);
      --border: rgba(255, 255, 255, 0.14);
      --chip-bg: rgba(10, 132, 255, 0.24);
      --chip-fg: #409cff;
    }
  }
  html, body {
    margin: 0;
    background: transparent;
    font: 14px -apple-system, BlinkMacSystemFont, sans-serif;
    color: var(--fg);
    overflow: hidden;
    user-select: none;
    -webkit-user-select: none;
    cursor: default;
  }
  #panel {
    margin: MARGINpx;
    height: calc(100vh - 2 * MARGINpx);
    display: flex;
    flex-direction: column;
    background: var(--bg);
    border-radius: RADIUSpx;
    box-shadow: 0 0 0 0.5px var(--border), 0 12px 32px rgba(0, 0, 0, 0.3);
    overflow: hidden;
  }
  #handle {
    flex: none;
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
  #search {
    flex: none;
    height: INPUTpx;
    padding: 0 18px;
    border-bottom: 1px solid var(--sep);
    display: flex;
    align-items: center;
    gap: 8px;
    box-sizing: border-box;
  }
  #chip {
    flex: none;
    max-width: 40%;
    padding: 3px 8px;
    border-radius: 6px;
    box-sizing: border-box;
    background: var(--chip-bg);
    color: var(--chip-fg);
    font-size: 15px;
    font-weight: 600;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  #chip[hidden] { display: none; }
  #query {
    flex: 1;
    min-width: 0;
    height: 100%;
    padding: 0;
    border: none;
    outline: none;
    background: transparent;
    color: var(--fg);
    font: 20px -apple-system, BlinkMacSystemFont, sans-serif;
  }
  #query::placeholder { color: var(--sub); }
  #answer {
    flex: none;
    max-width: 60%;
    font-size: 20px;
    font-weight: 500;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  #answer[hidden] { display: none; }
  #list { flex: 1; overflow-y: auto; padding: 6px; }
  #list::-webkit-scrollbar { display: none; }
  .row {
    display: flex;
    align-items: center;
    height: ROWpx;
    padding: 0 10px;
    border-radius: 8px;
    box-sizing: border-box;
  }
  .row.selected { background: var(--sel); }
  .row img { width: 32px; height: 32px; margin-right: 12px; flex: none; }
  .text { flex: 1; min-width: 0; }
  .detail { flex: none; margin-left: 12px; font-size: 12px; color: var(--sub); }
  .title, .sub { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .sub { font-size: 12px; color: var(--sub); margin-top: 1px; }
  #list.grid {
    display: grid;
    grid-template-columns: repeat(COLUMNS, 1fr);
    grid-auto-rows: CELLpx;
    align-content: start;
  }
  .section {
    grid-column: 1 / -1;
    align-self: end;
    padding: 0 8px 4px;
    font-size: 12px;
    font-weight: 600;
    color: var(--sub);
  }
  .cell {
    display: flex;
    align-items: center;
    justify-content: center;
    border-radius: 8px;
    font-size: 34px;
    line-height: 1;
  }
  .cell.selected { background: var(--sel); }
  #footer {
    flex: none;
    height: FOOTERpx;
    padding: 0 18px;
    border-top: 1px solid var(--sep);
    display: flex;
    align-items: baseline;
    gap: 10px;
    box-sizing: border-box;
    line-height: FOOTERpx;
    white-space: nowrap;
    overflow: hidden;
  }
  #footer .title { flex: none; max-width: 60%; font-weight: 500; }
  #footer .sub { flex: 1; min-width: 0; margin: 0; }
  #hints {
    flex: none;
    height: FOOTERpx;
    padding: 0 14px;
    border-top: 1px solid var(--sep);
    display: flex;
    align-items: center;
    justify-content: flex-end;
    gap: 10px;
    box-sizing: border-box;
    font-size: 12px;
    color: var(--sub);
    white-space: nowrap;
  }
  .hint { display: flex; align-items: center; gap: 4px; }
  .hint[hidden] { display: none; }
  .hint kbd {
    min-width: 22px;
    height: 22px;
    padding: 0 5px;
    border-radius: 5px;
    box-sizing: border-box;
    background: var(--sel);
    font: inherit;
    line-height: 22px;
    text-align: center;
  }
  .hint span { margin-left: 3px; }
</style>
</head>
<body>
<div id="panel">
  <div id="handle"></div>
  <div id="search">
    <div id="chip" hidden></div>
    <input id="query" autocomplete="off" spellcheck="false">
    <div id="answer" hidden></div>
  </div>
  <div id="list"></div>
  <div id="footer"><span class="title"></span><span class="sub"></span></div>
  <div id="hints"></div>
</div>
<script>
  const input = document.getElementById("query");
  const chip = document.getElementById("chip");
  const answer = document.getElementById("answer");
  const list = document.getElementById("list");
  const footer = document.getElementById("footer");
  const grid = GRID;
  const shortcuts = SHORTCUTS;
  const hints = HINTS;
  const hintBar = document.getElementById("hints");
  const icons = {};
  let count = 0;
  let selected = 0;
  let items = [];
  let shown = [];
  let positions = [];
  let rows = [];
  let rowHeaders = [];

  if (grid) list.classList.add("grid");
  else footer.remove();

  if (hints.length === 0) hintBar.remove();
  hintBar.append(...hints.map(hint => {
    const node = document.createElement("div");
    node.className = "hint";
    for (const key of hint.keys) {
      const kbd = document.createElement("kbd");
      kbd.textContent = key;
      node.append(kbd);
    }
    const label = document.createElement("span");
    label.textContent = hint.label;
    node.append(label);
    return node;
  }));

  function updateHints() {
    const folder = count > 0 && shown[selected].folder;
    hints.forEach((hint, i) => { hintBar.children[i].hidden = Boolean(hint.folderOnly && !folder); });
  }

  function post(message) { webkit.messageHandlers.NAME.postMessage(message); }

  function updateAnswer() {
    const text = count > 0 && shown[selected].answer;
    answer.textContent = text || "";
    answer.hidden = !text;
  }

  function select(index) {
    if (count === 0) {
      updateHints();
      updateAnswer();
      return;
    }
    selected = Math.max(0, Math.min(count - 1, index));
    updateHints();
    updateAnswer();
    list.querySelectorAll(".selected").forEach(r => r.classList.remove("selected"));
    const item = items[selected];
    item.classList.add("selected");
    if (grid) {
      const header = rowHeaders[positions[selected].row];
      if (header) header.scrollIntoView({ block: "nearest" });
      footer.children[0].textContent = shown[selected].subText || "";
      footer.children[1].textContent = shown[selected].detail || "";
    }
    item.scrollIntoView({ block: "nearest" });
  }

  function moveRow(delta) {
    if (count === 0) return;
    const { row, col } = positions[selected];
    const target = rows[Math.max(0, Math.min(rows.length - 1, row + delta))];
    select(target[Math.min(col, target.length - 1)]);
  }

  function addPointerHandlers(item, i) {
    item.addEventListener("mousemove", () => { if (selected !== i) select(i); });
    item.addEventListener("click", () => post({ type: "select", index: i + 1 }));
  }

  function renderGrid(choices) {
    const nodes = [];
    items = [];
    positions = [];
    rows = [];
    rowHeaders = [];
    let section;
    let header = null;
    let col = COLUMNS;
    choices.forEach((choice, i) => {
      if (choice.section !== section) {
        section = choice.section;
        col = COLUMNS;
        header = null;
        if (section) {
          header = document.createElement("div");
          header.className = "section";
          header.textContent = section;
          nodes.push(header);
        }
      }
      if (col === COLUMNS) {
        rows.push([]);
        rowHeaders.push(header);
        header = null;
        col = 0;
      }
      positions.push({ row: rows.length - 1, col });
      rows[rows.length - 1].push(i);
      col++;
      const cell = document.createElement("div");
      cell.className = "cell";
      cell.textContent = choice.text;
      addPointerHandlers(cell, i);
      nodes.push(cell);
      items.push(cell);
    });
    list.replaceChildren(...nodes);
  }

  function renderList(choices) {
    items = choices.map((choice, i) => {
      const row = document.createElement("div");
      row.className = "row";
      if (choice.icon) {
        const icon = document.createElement("img");
        icon.src = icons[choice.icon];
        row.append(icon);
      }
      const text = document.createElement("div");
      text.className = "text";
      const title = document.createElement("div");
      title.className = "title";
      title.textContent = choice.text;
      text.append(title);
      if (choice.subText) {
        const sub = document.createElement("div");
        sub.className = "sub";
        sub.textContent = choice.subText;
        text.append(sub);
      }
      row.append(text);
      if (choice.detail) {
        const detail = document.createElement("div");
        detail.className = "detail";
        detail.textContent = choice.detail;
        row.append(detail);
      }
      addPointerHandlers(row, i);
      return row;
    });
    list.replaceChildren(...items);
  }

  window.setChoices = function (choices, newIcons) {
    Object.assign(icons, newIcons);
    shown = choices;
    if (grid) renderGrid(choices);
    else renderList(choices);
    count = choices.length;
    list.scrollTop = 0;
    if (count === 0 && grid) {
      footer.children[0].textContent = "";
      footer.children[1].textContent = "";
    }
    select(0);
  };

  window.setQuery = function (query, placeholder, chipText) {
    chip.textContent = chipText;
    chip.hidden = !chipText;
    input.value = query;
    input.placeholder = placeholder;
    input.focus();
  };

  input.addEventListener("input", () => post({ type: "query", query: input.value }));
  document.addEventListener("keydown", e => {
    const ctrl = e.ctrlKey && !e.metaKey && !e.altKey;
    const page = grid ? Math.max(1, Math.floor(list.clientHeight / CELL) - 1) : VISIBLE;
    if (e.key === "ArrowDown" || (ctrl && e.key === "n")) grid ? moveRow(1) : select(selected + 1);
    else if (e.key === "ArrowUp" || (ctrl && e.key === "p")) grid ? moveRow(-1) : select(selected - 1);
    else if (grid && (e.key === "ArrowRight" || (ctrl && e.key === "f"))) select(selected + 1);
    else if (grid && (e.key === "ArrowLeft" || (ctrl && e.key === "b"))) select(selected - 1);
    else if (e.key === "PageDown") grid ? moveRow(page) : select(selected + VISIBLE);
    else if (e.key === "PageUp") grid ? moveRow(-page) : select(selected - VISIBLE);
    else if (e.key === "Enter") { if (count > 0) post({ type: "select", index: selected + 1 }); }
    else if (e.metaKey && !e.ctrlKey && !e.altKey && !e.shiftKey && shortcuts.includes(e.key)) {
      if (count > 0) post({ type: "shortcut", key: e.key, index: selected + 1 });
    }
    else if (e.key === "Backspace" && !e.repeat && input.value === "" && !chip.hidden) post({ type: "chipRemoved" });
    else if (e.key === "Tab") { if (count > 0) post({ type: "complete", index: selected + 1 }); }
    else if (e.key === "Escape") post({ type: "cancel" });
    else return;
    e.preventDefault();
  });
  document.getElementById("handle").addEventListener("mousedown", e => {
    if (e.button !== 0) return;
    e.preventDefault();
    post({ type: "drag" });
  });
  document.addEventListener("mousedown", e => {
    if (!document.getElementById("panel").contains(e.target)) post({ type: "cancel" });
  });
</script>
</body>
</html>
]]

local icons = setmetatable({}, { __mode = "k" })
local nextIconID = 0

local function iconFor(image)
  if not image then return nil end
  if icons[image] == nil then
    local resized = image:setSize({ w = iconSize, h = iconSize }, true)
    local url = resized and resized:encodeAsURLString(false, "PNG")
    if url then
      nextIconID = nextIconID + 1
      icons[image] = { id = tostring(nextIconID), url = url }
    else
      icons[image] = false
    end
  end
  return icons[image] or nil
end

local nextID = 0

function M.new(callback, options)
  options = options or {}
  nextID = nextID + 1
  local self = setmetatable({
    callback = callback,
    grid = options.grid or false,
    hasHints = options.hints ~= nil,
    allChoices = {},
    currentChoices = {},
    currentQuery = "",
    placeholder = "",
    chipText = "",
    sentIcons = {},
    visible = false,
  }, M)

  local name = "webchooser" .. nextID
  local page = html
    :gsub("MARGIN", tostring(margin))
    :gsub("RADIUS", tostring(cornerRadius))
    :gsub("HANDLE", tostring(handleHeight))
    :gsub("INPUT", tostring(inputHeight))
    :gsub("ROW", tostring(rowHeight))
    :gsub("VISIBLE", tostring(visibleRows))
    :gsub("GRID", tostring(options.grid or false))
    :gsub("SHORTCUTS", options.shortcuts and hs.json.encode(options.shortcuts) or "[]")
    :gsub("HINTS", options.hints and hs.json.encode(options.hints) or "[]")
    :gsub("COLUMNS", tostring(options.columns or defaultColumns))
    :gsub("CELL", tostring(cellHeight))
    :gsub("FOOTER", tostring(footerHeight))
    :gsub("NAME", name)

  local content = hs.webview.usercontent.new(name)
  content:setCallback(function(message) self:handleMessage(message.body) end)

  self.webview = hs.webview.new({ x = 0, y = 0, w = 1, h = 1 }, {}, content)
    :windowStyle({ "borderless" })
    :transparent(true)
    :shadow(false)
    :allowTextEntry(true)
    :level(hs.drawing.windowLevels.modalPanel)
    :behaviorAsLabels({ "canJoinAllSpaces", "transient" })
    :windowCallback(function(action, _, hasFocus)
      if action == "focusChange" and not hasFocus and self.visible then self:cancel() end
    end)
    :html(page)

  return self
end

function M:eval(fn, ...)
  local args = {}
  for i, arg in ipairs({ ... }) do args[i] = hs.json.encode({ arg }):sub(2, -2) end
  self.webview:evaluateJavaScript(string.format("%s(%s)", fn, table.concat(args, ",")))
end

local function matches(text, words)
  text = text:lower()
  for _, word in ipairs(words) do
    if not text:find(word, 1, true) then return false end
  end
  return true
end

function M:queryChanged()
  if self.queryCallback then
    self.queryCallback(self.currentQuery)
    return
  end
  local words = {}
  for word in self.currentQuery:lower():gmatch("%S+") do table.insert(words, word) end
  local filtered = {}
  for _, choice in ipairs(self.allChoices) do
    if matches(choice.text or "", words) then table.insert(filtered, choice) end
  end
  self:render(filtered)
end

function M:stopDrag()
  if not self.dragTap then return end
  self.dragTap:stop()
  self.dragTap = nil
end

function M:drag()
  self:stopDrag()
  if not self.visible or not hs.mouse.getButtons().left then return end
  local start = hs.mouse.absolutePosition()
  local origin = self.webview:topLeft()
  local types = hs.eventtap.event.types
  self.dragTap = hs.eventtap.new({ types.leftMouseDragged, types.leftMouseUp }, function(event)
    if event:getType() == types.leftMouseUp then
      self:stopDrag()
    else
      local position = event:location()
      self.webview:topLeft({ x = origin.x + position.x - start.x, y = origin.y + position.y - start.y })
    end
    return false
  end):start()
end

function M:handleMessage(message)
  if message.type == "query" then
    self.currentQuery = message.query
    self:queryChanged()
  elseif message.type == "select" then
    local choice = self.currentChoices[message.index]
    if choice and self.intercept and self.intercept(choice) then return end
    self:hide()
    self:restoreFocus()
    if choice then self.callback(choice) end
  elseif message.type == "complete" then
    local choice = self.currentChoices[message.index]
    if choice and self.completion then self.completion(choice) end
  elseif message.type == "shortcut" then
    local choice = self.currentChoices[message.index]
    if choice and self.shortcut then self.shortcut(message.key, choice) end
  elseif message.type == "chipRemoved" then
    if self.chipRemoved then self.chipRemoved() end
  elseif message.type == "drag" then
    self:drag()
  elseif message.type == "cancel" then
    self:cancel()
  end
end

function M:choices(choices)
  self.allChoices = choices
  if self.queryCallback then
    self:render(choices)
  else
    self:queryChanged()
  end
  return self
end

function M:render(choices)
  self.currentChoices = choices
  local rendered, newIcons = {}, {}
  for i, choice in ipairs(choices) do
    local icon = iconFor(choice.image)
    if icon and not self.sentIcons[icon.id] then
      self.sentIcons[icon.id] = true
      newIcons[icon.id] = icon.url
    end
    rendered[i] = {
      text = choice.text,
      subText = choice.subText,
      detail = choice.detail,
      answer = choice.answer,
      section = choice.section,
      folder = choice.folder,
      icon = icon and icon.id,
    }
  end
  self:eval("setChoices", rendered, newIcons)
end

function M:query(query)
  if query == nil then return self.currentQuery end
  self.currentQuery = query
  self:eval("setQuery", query, self.placeholder, self.chipText)
  self:queryChanged()
  return self
end

function M:placeholderText(text)
  self.placeholder = text
  return self
end

function M:chip(text)
  self.chipText = text or ""
  return self
end

function M:chipRemovedCallback(fn)
  self.chipRemoved = fn
  return self
end

function M:queryChangedCallback(fn)
  self.queryCallback = fn
  return self
end

function M:interceptCallback(fn)
  self.intercept = fn
  return self
end

function M:completeCallback(fn)
  self.completion = fn
  return self
end

function M:shortcutCallback(fn)
  self.shortcut = fn
  return self
end

function M:isVisible()
  return self.visible
end

function M:show()
  local previousWindow = hs.window.focusedWindow()
  local frame = (previousWindow and previousWindow:screen() or hs.screen.mainScreen()):frame()
  local w = width + 2 * margin
  local h = handleHeight + inputHeight + 12 + rowHeight * visibleRows + 2 * margin
  if self.grid then h = h + footerHeight end
  if self.hasHints then h = h + footerHeight end
  self.webview:frame({
    x = frame.x + (frame.w - w) / 2,
    y = frame.y + frame.h * 0.18 - margin,
    w = w,
    h = h,
  })
  local previousApp = hs.application.frontmostApplication()
  if previousApp and previousApp:bundleID() ~= hs.processInfo.bundleID then
    self.previousApp = previousApp
    self.previousWindow = previousWindow
  end
  self.visible = true
  hs.focus()
  self.webview:show()
  self:eval("setQuery", self.currentQuery, self.placeholder, self.chipText)
  return self
end

function M:hide()
  if not self.visible then return self end
  self.visible = false
  self:stopDrag()
  self.webview:hide()
  return self
end

function M:cancel()
  if not self.visible then return self end
  self:hide()
  self:restoreFocus()
  self.callback(nil)
  return self
end

function M:restoreFocus()
  if self.previousWindow and self.previousWindow:isVisible() then
    self.previousWindow:focus()
  elseif self.previousApp then
    self.previousApp:activate()
  end
end

return M
