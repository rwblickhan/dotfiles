-- Quick calculator, mimicking QuickSoulver: evaluates a line of natural-language
-- math as it's typed (see calculator.lua). Return copies the selected answer,
-- cmd+Return pastes it into the previously focused app, and Tab puts it in the
-- query to keep calculating. "ans" is the last answer used, and using
-- "name = 20" saves a variable. An empty query lists past calculations.
--
-- Exchange rates are from https://www.exchangerate-api.com and
-- https://www.coingecko.com, cached for half a day.

local calculator = require("calculator")
local index = require("index")
local webchooser = require("webchooser")

local M = {}

local logger = hs.logger.new("calculator", "info")

local historyKey = "quickCalculatorHistory"
local variablesKey = "quickCalculatorVariables"
local answerKey = "quickCalculatorAnswer"
local ratesKey = "quickCalculatorRates"
local maxHistory = 50
local ratesLifetime = 12 * 3600
local ratesURL = "https://open.er-api.com/v6/latest/USD"
local cryptoURL = "https://api.coingecko.com/api/v3/simple/price?ids=bitcoin,ethereum&vs_currencies=usd"

local results = {}
local context = { variables = {} }
local chooser

local function loadContext()
  context = { variables = {}, answer = calculator.deserialize(hs.settings.get(answerKey)) }
  for name, data in pairs(hs.settings.get(variablesKey) or {}) do
    context.variables[name] = calculator.deserialize(data)
  end
end

local function historyResults()
  local out = {}
  for _, entry in ipairs(hs.settings.get(historyKey) or {}) do
    table.insert(out, { text = entry.text, subText = entry.expression, copy = entry.text, edit = entry.expression })
  end
  return out
end

local function calculate(query)
  local value, message, bug, variable = calculator.evaluate(query, context)
  if bug then logger.ef("Failed to evaluate %q: %s", query, bug) end
  if not value then return message and { { text = message, subText = query } } or {} end

  local text = calculator.format(value)
  local note = calculator.note(value)
  local out = { {
    text = variable and variable .. " = " .. text or text,
    subText = variable and "Return saves this variable" or note and query .. " · " .. note or query,
    copy = text,
    edit = calculator.editable(value),
    value = value,
    variable = variable,
    expression = query,
  } }
  for _, alternative in ipairs(calculator.alternatives(value)) do
    table.insert(out, {
      text = alternative.text,
      subText = alternative.label,
      copy = alternative.text,
      value = value,
      variable = variable,
      expression = query,
    })
  end
  return out
end

local function refresh(query)
  query = index.trim(query)
  if query == "" then
    results = historyResults()
  elseif query:lower() == "clear" then
    results = { { text = "Clear history and variables", subText = "Quick calculator", clear = true } }
  else
    results = calculate(query)
  end
  local choices = {}
  for i, result in ipairs(results) do
    choices[i] = { text = result.text, subText = result.subText, answer = result.value and result.copy, id = i }
  end
  chooser:choices(choices)
end

local function loadRates()
  local cached = hs.settings.get(ratesKey)
  if cached then
    calculator.setRates(cached.rates or {})
    calculator.setRates(cached.crypto or {})
  end
  return cached or {}
end

local function fetchJSON(url, callback)
  hs.http.asyncGet(url, nil, function(status, body)
    local ok, data = pcall(hs.json.decode, body or "")
    if status ~= 200 or not ok or type(data) ~= "table" then
      logger.wf("Failed to fetch %s: %s", url, status)
      return
    end
    callback(data)
  end)
end

local function saveRates(field, rates)
  local cached = hs.settings.get(ratesKey) or {}
  cached[field] = rates
  cached[field .. "Fetched"] = os.time()
  hs.settings.set(ratesKey, cached)
  calculator.setRates(rates)
  if chooser:isVisible() and index.trim(chooser:query()) ~= "" then refresh(chooser:query()) end
end

local function updateRates()
  local cached = loadRates()
  local now = os.time()
  if now - (cached.ratesFetched or 0) > ratesLifetime then
    fetchJSON(ratesURL, function(data)
      if type(data.rates) == "table" then saveRates("rates", data.rates) end
    end)
  end
  if now - (cached.cryptoFetched or 0) > ratesLifetime then
    fetchJSON(cryptoURL, function(data)
      local rates = {}
      for code, id in pairs({ BTC = "bitcoin", ETH = "ethereum" }) do
        local price = type(data[id]) == "table" and data[id].usd
        if type(price) == "number" and price > 0 then rates[code] = 1 / price end
      end
      if next(rates) then saveRates("crypto", rates) end
    end)
  end
end

local function record(result)
  if not result.value then return end
  local data = calculator.serialize(result.value)
  if data then
    hs.settings.set(answerKey, data)
    if result.variable then
      local variables = hs.settings.get(variablesKey) or {}
      variables[result.variable] = data
      hs.settings.set(variablesKey, variables)
    end
  end
  local history = { { expression = result.expression, text = result.copy } }
  for _, entry in ipairs(hs.settings.get(historyKey) or {}) do
    if #history == maxHistory then break end
    if entry.expression ~= result.expression then table.insert(history, entry) end
  end
  hs.settings.set(historyKey, history)
end

local function paste(text)
  local saved = hs.pasteboard.readAllData()
  hs.pasteboard.setContents(text)
  hs.timer.doAfter(0.1, function()
    hs.eventtap.keyStroke({ "cmd" }, "v", 0)
    hs.timer.doAfter(0.3, function() hs.pasteboard.writeAllData(saved) end)
  end)
end

chooser = webchooser.new(function(choice)
  local result = choice and results[choice.id]
  if not result then return end
  if result.clear then
    for _, key in ipairs({ historyKey, variablesKey, answerKey }) do hs.settings.clear(key) end
    hs.alert.show("Cleared calculator history")
    return
  end
  record(result)
  if hs.eventtap.checkKeyboardModifiers().cmd then
    paste(result.copy)
  else
    hs.pasteboard.setContents(result.copy)
    hs.alert.show("Copied " .. result.copy)
  end
end, {
  hints = {
    { keys = { "⇥" }, label = "Edit" },
    { keys = { "⌘", "↩" }, label = "Paste" },
    { keys = { "↩" }, label = "Copy" },
  },
})
chooser:placeholderText("Calculate, or convert units, currencies, dates and times…")
chooser:queryChangedCallback(refresh)
chooser:interceptCallback(function(choice)
  local result = results[choice.id]
  return not result or not (result.copy or result.clear)
end)
chooser:completeCallback(function(choice)
  local result = results[choice.id]
  if result and (result.edit or result.copy) then chooser:query(result.edit or result.copy) end
end)

function M.show()
  if chooser:isVisible() then
    chooser:cancel()
    return
  end
  loadContext()
  updateRates()
  chooser:query("")
  chooser:show()
end

return M
