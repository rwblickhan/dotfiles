-- Natural-language calculator engine, modelled on Soulver: arithmetic,
-- percentages, unit and currency conversions, dates, time zones, variables and
-- simple finance. evaluate(text, context) returns a value, or nil and an error
-- message (which is nil too if the text just isn't a calculation yet).
--
-- Values are quantities { n, units = { { u, e }, ... } }, percentages
-- { n, percent = true } or dates { date = timestamp, hasTime, zone }. A
-- quantity of a known substance has its density entry as `substance`, or false
-- if it mixes several.

local units = require("calculator_units")
local dates = require("calculator_dates")
local densities = require("calculator_densities")

local M = {}

M.setRates = units.setRates

local evaluate

local function fail(message, unknown)
  error({ message = message, unknown = unknown }, 0)
end

-- Quantities

local function scalar(n) return { n = n, units = {} } end
local function quantity(n, unit, e) return { n = n, units = { { u = unit, e = e or 1 } } } end
local function isScalar(v) return not v.date and #v.units == 0 end

local function signature(dims, sign)
  local keys = {}
  for d, e in pairs(dims) do table.insert(keys, string.format("%s%g", d, e * (sign or 1))) end
  table.sort(keys)
  return table.concat(keys, " ")
end

local function unitsSignature(list, sign) return signature(units.dimsOf(list), sign) end

local function sameUnits(a, b)
  if #a ~= #b then return false end
  for i, part in ipairs(a) do
    if part.u ~= b[i].u or part.e ~= b[i].e then return false end
  end
  return true
end

local function unitFactor(list)
  local factor = 1
  for _, part in ipairs(list) do
    if not part.u.factor then fail("No exchange rate for " .. part.u.id) end
    factor = factor * part.u.factor ^ part.e
  end
  return factor
end

local function superscript(e)
  if e == 1 then return "" end
  if e == 2 then return "²" end
  if e == 3 then return "³" end
  return string.format("^%g", e)
end

local function unitsText(list)
  local top, bottom = {}, {}
  for _, part in ipairs(list) do
    if part.e > 0 then
      table.insert(top, part.u.sym .. superscript(part.e))
    else
      local name = list[1].u.currency and part.u.long and part.u.long[1] or part.u.sym
      table.insert(bottom, name .. superscript(-part.e))
    end
  end
  local text = table.concat(top, "·")
  if #bottom > 0 then text = text .. "/" .. table.concat(bottom, "/") end
  return text
end

local function offsetUnit(list)
  return #list == 1 and list[1].e == 1 and list[1].u.offset and list[1].u or nil
end

local massSignature, volumeSignature = signature({ M = 1 }), signature({ L = 3 })

local function convertUnits(v, list)
  if v.date then fail("Can’t convert a date to " .. unitsText(list)) end
  if isScalar(v) then return { n = v.n, units = list } end
  if sameUnits(v.units, list) then return { n = v.n, units = list } end
  local from, to = offsetUnit(v.units), offsetUnit(list)
  if from and to then
    return { n = (v.n * from.factor + from.offset - to.offset) / to.factor, units = list }
  end
  local target = unitsSignature(list)
  if unitsSignature(v.units) == target then
    return { n = v.n * unitFactor(v.units) / unitFactor(list), units = list }
  end
  if unitsSignature(v.units, -1) == target then
    return { n = 1 / (v.n * unitFactor(v.units)) / unitFactor(list), units = list }
  end
  local source = unitsSignature(v.units)
  if source == massSignature and target == volumeSignature or source == volumeSignature and target == massSignature then
    if v.substance then
      local density = source == massSignature and 1 / v.substance.factor or v.substance.factor
      return { n = v.n * unitFactor(v.units) * density / unitFactor(list), units = list }
    end
    fail(string.format("Converting %s to %s needs one known ingredient", unitsText(v.units), unitsText(list)))
  end
  fail(string.format("Can’t convert %s to %s", unitsText(v.units), unitsText(list)))
end

local function convert(v, list)
  local out = convertUnits(v, list)
  out.substance = v.substance
  return out
end

local function mixSubstances(a, b)
  if a.substance == nil then return b.substance end
  if b.substance == nil or a.substance == b.substance then return a.substance end
  return false
end

local function expandParts(list, sign)
  local out = {}
  for _, part in ipairs(list) do
    if part.u.parts then
      for _, p in ipairs(part.u.parts) do table.insert(out, { u = p.u, e = p.e * part.e * sign }) end
    else
      table.insert(out, { u = part.u, e = part.e * sign })
    end
  end
  return out
end

local wattHours = { W = "Wh", kW = "kWh", MW = "MWh", GW = "GWh" }
local simplified = {}
for _, id in ipairs({ "J", "W", "N", "V", "A", "Ω" }) do simplified[signature(units.byId[id].dims)] = units.byId[id] end

local function simplify(v)
  if #v.units < 2 then return v end
  local unit = simplified[unitsSignature(v.units)]
  if not unit then return v end
  if #v.units == 2 then
    for i, part in ipairs(v.units) do
      local other = v.units[3 - i]
      if wattHours[part.u.id] and part.e == 1 and other.u.id == "h" and other.e == 1 then
        unit = units.byId[wattHours[part.u.id]]
      end
    end
  end
  return convert(v, { { u = unit, e = 1 } })
end

local function multiply(a, b, sign)
  if a.date or b.date then fail("Can’t multiply dates") end
  local n = sign < 0 and a.n / b.n or a.n * b.n
  if isScalar(b) then return { n = n, units = a.units, percent = a.percent and b.percent, substance = a.substance } end
  local merged = expandParts(a.units, 1)
  if isScalar(a) and sign > 0 then return { n = n, units = b.units, substance = b.substance } end
  for _, part in ipairs(expandParts(b.units, sign)) do
    local match
    for _, existing in ipairs(merged) do
      if signature(existing.u.dims) == signature(part.u.dims) then
        match = existing
        break
      end
    end
    if match then
      if match.u ~= part.u then
        n = n * unitFactor({ { u = part.u, e = part.e } }) / unitFactor({ { u = match.u, e = part.e } })
      end
      match.e = match.e + part.e
    else
      table.insert(merged, part)
    end
  end
  local list = {}
  for _, part in ipairs(merged) do
    if part.e ~= 0 then table.insert(list, part) end
  end
  if #list > 0 and next(units.dimsOf(list)) == nil then return scalar(n * unitFactor(list)) end
  return simplify({ n = n, units = list })
end

local function power(a, b)
  if a.date or not isScalar(b) then fail("Exponents must be plain numbers") end
  local list = {}
  for _, part in ipairs(a.units) do
    if b.n ~= 0 then table.insert(list, { u = part.u, e = part.e * b.n }) end
  end
  return { n = a.n ^ b.n, units = list }
end

local timeSignature = signature({ T = 1 })

local function isDuration(v) return not v.date and unitsSignature(v.units) == timeSignature end
local function unitId(v) return #v.units == 1 and v.units[1].e == 1 and v.units[1].u.id or nil end

local function nearInteger(n)
  local rounded = math.floor(n + 0.5)
  return math.abs(n - rounded) < 1e-6 and rounded or nil
end

local calendarMonths = { month = 1, quarter = 3, year = 12, decade = 120, century = 1200 }
local calendarDays = { day = 1, week = 7, fortnight = 14 }

local function shiftDate(date, v, sign)
  if v.components then
    for _, component in ipairs(v.components) do date = shiftDate(date, component, sign) end
    return date
  end
  if isScalar(v) and not v.percent then v = quantity(v.n, units.byId.day) end
  if not isDuration(v) then fail("Can’t add that to a date") end
  local id = unitId(v)
  if not (math.abs(v.n * unitFactor(v.units)) < 1e12) then fail("That date is too far away") end
  local out = { date = date.date, hasTime = date.hasTime, zone = date.zone }
  local months = calendarMonths[id] and nearInteger(v.n * calendarMonths[id])
  local days = calendarDays[id] and nearInteger(v.n * calendarDays[id])
  if id == "workday" then
    if math.abs(v.n) > 1e5 then fail("That’s too many workdays") end
    out.date = dates.addWorkdays(date.date, sign * math.floor(v.n), date.zone)
  elseif months then
    out.date = dates.addMonths(date.date, sign * months, date.zone)
  elseif days then
    out.date = dates.addDays(date.date, sign * days, date.zone)
  elseif not date.hasTime and (calendarMonths[id] or calendarDays[id]) then
    out.date = dates.addDays(date.date, math.floor(sign * v.n * unitFactor(v.units) / 86400 + 0.5), date.zone)
  else
    out.date = date.date + sign * v.n * unitFactor(v.units)
    out.hasTime = true
  end
  return out
end

local function dateDifference(from, to)
  local seconds = to.date - from.date
  if from.hasTime or to.hasTime then
    if math.abs(seconds) >= 86400 then return quantity(seconds / 86400, units.byId.day) end
    if math.abs(seconds) >= 3600 then return quantity(seconds / 3600, units.byId.h) end
    return quantity(seconds / 60, units.byId.min)
  end
  return quantity(math.floor(seconds / 86400 + 0.5), units.byId.day)
end

local function add(a, b, sign)
  if a.date and b.date then
    if sign > 0 then fail("Can’t add two dates") end
    return dateDifference(b, a)
  end
  if a.date then return shiftDate(a, b, sign) end
  if b.date then
    if sign < 0 then fail("Can’t subtract a date") end
    return shiftDate(b, a, 1)
  end
  if b.percent and not a.percent then return { n = a.n * (1 + sign * b.n), units = a.units, substance = a.substance } end
  if a.percent and b.percent then return { n = a.n + sign * b.n, units = {}, percent = true } end
  if isScalar(a) then return { n = a.n + sign * b.n, units = b.units, substance = b.substance } end
  return { n = a.n + sign * convert(b, a.units).n, units = a.units, substance = mixSubstances(a, b) }
end

local function percentOf(kind, percent, base)
  if base.date then fail("Can’t take a percentage of a date") end
  if kind == "of" then return multiply(base, scalar(percent.n), 1) end
  return { n = base.n * (kind == "off" and 1 - percent.n or 1 + percent.n), units = base.units, substance = base.substance }
end

local function percentRatio(kind, a, b)
  local ratio = multiply(a, b, -1)
  if not isScalar(ratio) then fail("Can’t compare different kinds of units") end
  local n = ratio.n
  if kind == "off" then n = 1 - n elseif kind == "on" then n = n - 1 end
  return { n = n, units = {}, percent = true }
end

-- Functions

local function toInteger(v)
  local n = isScalar(v) and math.tointeger(v.n)
  if not n then fail("That needs a whole number") end
  return n
end

local function gcd(a, b)
  while b ~= 0 do a, b = b, a % b end
  return math.abs(a)
end

local function factorial(n)
  if n < 0 or n % 1 ~= 0 then fail("Factorials need a whole number") end
  if n > 170 then return math.huge end
  local out = 1
  for i = 2, n do out = out * i end
  return out
end

local function permutations(n, k)
  if k < 0 or k > n then return 0 end
  if k > 10000 then fail("That’s too large") end
  local out = 1
  for i = 0, k - 1 do out = out * (n - i) end
  return out
end

local function combinations(n, k)
  k = math.min(k, n - k)
  if k < 0 then return 0 end
  if k > 10000 then fail("That’s too large") end
  local out = 1.0
  for i = 1, k do out = out * (n - k + i) / i end
  return math.floor(out + 0.5)
end

local function plain(fn, arity)
  return function(...)
    local args = {}
    for i, v in ipairs({ ... }) do
      if not isScalar(v) then fail("That function needs plain numbers") end
      args[i] = v.n
    end
    if #args < (arity or 1) then fail() end
    return scalar(fn(table.unpack(args)))
  end
end

local function keepUnits(fn)
  return function(v)
    if v.date then fail("That function needs a number") end
    return { n = fn(v.n), units = v.units, percent = v.percent, substance = v.substance }
  end
end

local function trig(fn)
  return function(v)
    if not isScalar(v) then v = convert(v, { { u = units.byId.rad, e = 1 } }) end
    local n = fn(v.n)
    return scalar(math.abs(n) < 1e-15 and 0 or n)
  end
end

local function total(...)
  local sum
  for _, v in ipairs({ ... }) do sum = sum and add(sum, v, 1) or v end
  return sum
end

local function pick(better)
  return function(...)
    local best
    for _, v in ipairs({ ... }) do
      if v.date then fail("That function needs numbers") end
      if not best or better(isScalar(best) and v.n or convert(v, best.units).n, best.n) then best = v end
    end
    return best
  end
end

local function average(...)
  return multiply(total(...), scalar(select("#", ...)), -1)
end

local function median(first, ...)
  local values = { first.n }
  for _, v in ipairs({ ... }) do table.insert(values, convert(v, first.units).n) end
  table.sort(values)
  local middle = #values // 2 + 1
  local n = #values % 2 == 1 and values[middle] or (values[middle - 1] + values[middle]) / 2
  return { n = n, units = first.units }
end

local function round(n) return n < 0 and math.ceil(n - 0.5) or math.floor(n + 0.5) end

local functions = {
  sqrt = function(v) return power(v, scalar(0.5)) end,
  cbrt = function(v)
    local out = power({ n = math.abs(v.n or 0), units = v.units or {}, date = v.date }, scalar(1 / 3))
    local whole = nearInteger(out.n)
    if whole then out.n = whole end
    if v.n < 0 then out.n = -out.n end
    return out
  end,
  abs = keepUnits(math.abs), round = keepUnits(round), floor = keepUnits(math.floor), ceil = keepUnits(math.ceil),
  sin = trig(math.sin), cos = trig(math.cos), tan = trig(math.tan),
  asin = plain(math.asin), acos = plain(math.acos), atan = plain(function(x) return math.atan(x) end),
  atan2 = plain(math.atan, 2),
  sinh = plain(function(x) return (math.exp(x) - math.exp(-x)) / 2 end),
  cosh = plain(function(x) return (math.exp(x) + math.exp(-x)) / 2 end),
  tanh = plain(function(x) return 1 - 2 / (math.exp(2 * x) + 1) end),
  ln = plain(function(x) return math.log(x) end), exp = plain(math.exp),
  log = plain(function(x, base) return math.log(x, base or 10) end),
  log2 = plain(function(x) return math.log(x, 2) end), log10 = plain(function(x) return math.log(x, 10) end),
  fact = plain(factorial), ncr = plain(combinations, 2), npr = plain(permutations, 2),
  root = function(degree, v)
    if not v then fail() end
    return power(v, multiply(scalar(1), degree, -1))
  end,
  hypot = function(a, b)
    if not b then fail() end
    return power(add(multiply(a, a, 1), multiply(b, b, 1), 1), scalar(0.5))
  end,
  gcd = function(a, b)
    if not b then fail() end
    return scalar(gcd(toInteger(a), toInteger(b)))
  end,
  lcm = function(a, b)
    if not b then fail() end
    local x, y = toInteger(a), toInteger(b)
    if x == 0 or y == 0 then return scalar(0) end
    return scalar(math.abs(x // gcd(x, y) * y))
  end,
  sum = total, average = average, median = median,
  max = pick(function(a, b) return a > b end), min = pick(function(a, b) return a < b end),
}
functions.total, functions.avg, functions.mean = functions.sum, functions.average, functions.average
functions.factorial, functions.ceiling = functions.fact, functions.ceil
functions.arcsin, functions.arccos, functions.arctan = functions.asin, functions.acos, functions.atan

local constants = {
  pi = math.pi, ["π"] = math.pi, tau = 2 * math.pi, phi = (1 + math.sqrt(5)) / 2, e = math.exp(1),
  half = 0.5, halves = 0.5, third = 1 / 3, thirds = 1 / 3, dozen = 12, zero = 0, one = 1, two = 2, three = 3, four = 4, five = 5,
  six = 6, seven = 7, eight = 8, nine = 9, ten = 10, eleven = 11, twelve = 12, twenty = 20, fifty = 50,
}

local multipliers = {
  hundred = 1e2, thousand = 1e3, million = 1e6, billion = 1e9, trillion = 1e12, dozen = 12,
  mn = 1e6, bn = 1e9, tn = 1e12,
}
local attachedMultipliers = { k = 1e3, K = 1e3, M = 1e6, T = 1e12 }
local moneyMultipliers = { m = 1e6, b = 1e9, B = 1e9, t = 1e12 }

-- Tokens: { t = "num" | "word" | "op" | "currency" | "time" | "date", ... },
-- with `spaced` set if whitespace came before it.

local replacements = {
  { "×", "*" }, { "÷", "/" }, { "−", "-" }, { "–", "-" }, { "—", "-" }, { "·", "*" }, { "√", " sqrt " },
  { "²", "^2" }, { "³", "^3" }, { "½", " 1/2 " }, { "¼", " 1/4 " }, { "¾", " 3/4 " },
  { "°C", " degC " }, { "°F", " degF " }, { "°", " deg " }, { "’", "'" }, { "′", "'" }, { "″", '"' },
  { "“", '"' }, { "”", '"' }, { "\194\160", " " }, { "\u{2126}", "Ω" }, { "[lL]%s*/%s*100%s*km", " lperhundredkm " },
}

local operators = { "**", "<<", ">>", "+", "-", "*", "/", "^", "(", ")", "%", "!", "&", "|", ",", "'", '"' }

local function matchTime(text, i)
  local h, m, s, after = text:match("^(%d%d?):(%d%d):(%d%d)()", i)
  if not h then
    h, m, after = text:match("^(%d%d?):(%d%d)()", i)
  end
  local bare = not h
  if bare then
    h, after = text:match("^(%d%d?)()", i)
  end
  if not h then return nil end
  h, m, s = tonumber(h), tonumber(m or 0), tonumber(s or 0)
  local half, close = text:lower():match("^%s*([ap])%.?m%.?()", after)
  if half and not text:match("^[%w]", close) and h >= 1 and h <= 12 then
    h = h % 12 + (half == "p" and 12 or 0)
    after = close
  elseif bare then
    return nil
  end
  if h > 23 or m > 59 or s > 59 then return nil end
  return { t = "time", secs = h * 3600 + m * 60 + s }, after
end

local function matchDate(text, i)
  local y, m, d, after = text:match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)()", i)
  if not y then
    m, d, y, after = text:match("^(%d%d?)/(%d%d?)/(%d%d%d%d)()", i)
  end
  if not y or text:match("^%d", after) then return nil end
  y, m, d = tonumber(y), tonumber(m), tonumber(d)
  if m > 12 then m, d = d, m end
  if not dates.isValid(y, m, d) then return nil end
  if text:match("^T%d", after) then after = after + 1 end
  return { t = "date", y = y, m = m, d = d }, after
end

local function matchNumber(text, i, inArguments)
  for prefix, base in pairs({ x = 16, b = 2, o = 8 }) do
    local digits, after = text:match("^0" .. prefix .. "(%x+)()", i)
    if digits then
      local n = tonumber(digits, base)
      if n then return { t = "num", n = n + 0.0 }, after end
    end
  end
  local digits, after
  if not inArguments then
    digits, after = text:match("^(%d%d?%d?,%d%d%d[%d,]*)()", i)
    if digits and not (digits .. ","):match("^%d+,[%d,]*$") then digits = nil end
    if digits then
      for group in digits:gmatch(",(%d*)") do
        if #group ~= 3 then digits = nil break end
      end
    end
  end
  if not digits then digits, after = text:match("^(%d*)()", i) end
  local fraction, close = text:match("^(%.%d+)()", after)
  if fraction then digits, after = digits .. fraction, close end
  if digits == "" then return nil end
  if text:match("^%.", after) and not text:match("^%.%.", after) then after = after + 1 end
  local exponent, exponentEnd = text:match("^[eE]([+-]?%d+)()", after)
  if exponent then digits, after = digits .. "e" .. exponent, exponentEnd end
  local ordinal = text:lower():match("^[snrt][tdh]", after)
  if ordinal and not exponent and not fraction and not text:match("^%w", after + 2)
    and (ordinal == "st" and digits:match("1$") or ordinal == "nd" or ordinal == "rd" or ordinal == "th") then
    after = after + 2
  end
  return { t = "num", n = tonumber((digits:gsub(",", ""))) + 0.0, integer = not fraction and not exponent }, after
end

local function matchCurrency(text, i)
  for _, entry in ipairs(units.currencySymbols) do
    if text:sub(i, i + #entry[1] - 1) == entry[1] then
      return { t = "currency", u = entry[2] }, i + #entry[1]
    end
  end
end

local function matchWord(text, i)
  local word, after = text:match("^([%a_\128-\255]+)()", i)
  if not word then return nil end
  for _, entry in ipairs(units.currencySymbols) do
    local at = entry[1]:byte() >= 128 and word:find(entry[1], 2, true)
    if at then word, after = word:sub(1, at - 1), i + at - 1 end
  end
  local digits, close = text:match("^(%d+)()", after)
  if digits and not text:match("^[%w.]", close) then
    if functions[(word .. digits):lower()] then return { t = "word", s = word .. digits }, close end
  end
  return { t = "word", s = word }, after
end

local function tokenize(text)
  local tokens, stack, i = {}, {}, 1
  while true do
    local start = text:match("^%s*()", i)
    if start > #text then break end
    local token, after
    local previous = tokens[#tokens]
    if text:match("^[%d.]", start) then
      token, after = matchDate(text, start)
      if not token then token, after = matchTime(text, start) end
      if not token then token, after = matchNumber(text, start, stack[#stack]) end
    end
    if not token then token, after = matchCurrency(text, start) end
    if not token then token, after = matchWord(text, start) end
    if not token then
      for _, op in ipairs(operators) do
        if text:sub(start, start + #op - 1) == op then
          token, after = { t = "op", s = op == "**" and "^" or op }, start + #op
          break
        end
      end
    end
    if not token then token, after = { t = "junk", s = text:sub(start, start) }, start + 1 end
    if token.s == "(" then
      table.insert(stack, previous and previous.t == "word" and functions[previous.s:lower()] ~= nil or false)
    elseif token.s == ")" then
      table.remove(stack)
    end
    token.spaced = start > i
    table.insert(tokens, token)
    i = after
  end
  return tokens
end

local infix = {
  plus = { "+", 10 }, minus = { "-", 10 }, less = { "-", 10 }, times = { "*", 20 }, x = { "*", 20 },
  over = { "/", 20 }, per = { "/", 20 }, mod = { "mod", 20 }, modulo = { "mod", 20 },
  of = { "of", 22 }, on = { "on", 22 }, off = { "off", 22 }, xor = { "xor", 5 },
  ["in"] = { "convert", 1 }, to = { "convert", 1 }, into = { "convert", 1 }, as = { "convert", 1 },
  ["until"] = { "until", 2 }, till = { "until", 2 }, since = { "since", 2 }, between = { "between", 2 },
  from = { "after", 3 }, after = { "after", 3 }, before = { "before", 3 },
  ["+"] = { "+", 10 }, ["-"] = { "-", 10 }, ["*"] = { "*", 20 }, ["/"] = { "/", 20 }, ["^"] = { "^", 30 },
  ["&"] = { "&", 6 }, ["|"] = { "|", 4 }, ["<<"] = { "<<", 7 }, [">>"] = { ">>", 7 },
}

-- Parser: precedence climbing, evaluating as it goes.

local Parser = {}
Parser.__index = Parser

function Parser:peek(offset) return self.tokens[self.i + (offset or 0)] end

function Parser:word(offset)
  local token = self:peek(offset)
  return token and token.t == "word" and token.s:lower() or nil
end

function Parser:op(s, offset)
  local token = self:peek(offset)
  return token ~= nil and token.t == "op" and token.s == s
end

function Parser:accept(...)
  local word = self:word()
  for _, candidate in ipairs({ ... }) do
    if word == candidate then
      self.i = self.i + 1
      return word
    end
  end
end

function Parser:phrase(count)
  local parts = {}
  for offset = 0, count - 1 do
    local token = self:peek(offset)
    if not token or token.t ~= "word" then return nil end
    parts[#parts + 1] = token.s
  end
  return table.concat(parts, " ")
end

function Parser:lookup(find)
  for count = 4, 1, -1 do
    local phrase = self:phrase(count)
    local found = phrase and find(phrase)
    if found then return found, count end
  end
end

local powerWords = { square = 2, sq = 2, squared = 2, cubic = 3, cu = 3, cubed = 3 }

function Parser:unitTerm()
  local start = self.i
  local exponent = 1
  local token = self:peek()
  if token and token.t == "currency" then
    self.i = self.i + 1
    return { u = token.u, e = 1 }
  end
  if token and token.t == "op" and (token.s == '"' or token.s == "'") then
    self.i = self.i + 1
    return { u = units.byId[token.s == '"' and "in" or "ft"], e = 1 }
  end
  local prefix = self:accept("square", "sq", "cubic", "cu")
  if prefix then exponent = powerWords[prefix] end
  local unit, count = self:lookup(units.lookup)
  if not unit then
    self.i = start
    return nil
  end
  self.i = self.i + count
  local suffix = self:accept("squared", "cubed")
  local nextToken = self:peek()
  if suffix then
    exponent = exponent * powerWords[suffix]
  elseif self:op("^") then
    local sign = self:op("-", 1) and -1 or 1
    local digits = self:peek(sign < 0 and 2 or 1)
    if digits and digits.t == "num" then
      exponent = exponent * sign * digits.n
      self.i = self.i + (sign < 0 and 3 or 2)
    end
  elseif nextToken and nextToken.t == "num" and not nextToken.spaced and (nextToken.n == 2 or nextToken.n == 3)
    and signature(unit.dims) == "L1" then
    local following = self:peek(1)
    if not following or following.spaced or following.t == "op" then
      exponent = exponent * nextToken.n
      self.i = self.i + 1
    end
  end
  return { u = unit, e = exponent }
end

function Parser:unitExpression(attachedOnly)
  local first = self:unitTerm()
  if not first then return nil end
  local list = { first }
  while true do
    local start = self.i
    local token = self:peek()
    if not token then break end
    local sign
    if token.t == "op" and token.s == "/" or token.t == "word" and token.s:lower() == "per" then
      sign = -1
    elseif not attachedOnly and token.t == "op" and token.s == "*" then
      sign = 1
    end
    if not sign or attachedOnly and token.t == "op" and token.spaced then break end
    self.i = self.i + 1
    local term = self:unitTerm()
    local following = self:peek()
    if not term or following and following.t == "num" and not following.spaced then
      self.i = start
      break
    end
    table.insert(list, { u = term.u, e = term.e * sign })
  end
  if #list > 1 and next(units.dimsOf(list)) == nil then
    self.i = self.i - 1
    return nil
  end
  return list
end

function Parser:zone()
  local zone, count = self:lookup(dates.zone)
  if zone then
    self.i = self.i + count
    return zone
  end
end

local function today(zone)
  local p = dates.parts(os.time(), zone)
  return { date = dates.fromDays(p.days, 0, zone), zone = zone }
end

function Parser:finishDate(v)
  local start = self.i
  if not v.hasTime then
    self:accept("at")
    local token = self:peek()
    if token and token.t == "time" then
      self.i = self.i + 1
      v.date, v.hasTime = v.date + token.secs, true
      local p = dates.parts(v.date - token.secs, v.zone)
      v.date = dates.fromDays(p.days, token.secs, v.zone)
    else
      self.i = start
    end
  end
  if v.hasTime and not v.zone then
    local zone = self:zone()
    if zone then
      local p = dates.parts(v.date)
      if v.timeOnly then p.days = dates.parts(os.time(), zone).days end
      v.zone = zone
      v.date = dates.fromDays(p.days, p.secs, zone)
    end
  end
  return v
end

function Parser:monthDay(month, day)
  local year, yearless
  local token = self:peek()
  local offset = 0
  if token and token.t == "op" and token.s == "," then
    offset = 1
    token = self:peek(1)
  end
  if token and token.t == "num" and token.integer and token.n >= 1000 and token.n <= 9999 then
    year = math.tointeger(token.n)
    self.i = self.i + offset + 1
  else
    year, yearless = dates.parts(os.time()).y, true
  end
  day = math.tointeger(day)
  if not day or not dates.isValid(year, month, day) then fail("That isn’t a real date") end
  return self:finishDate({ date = dates.make(year, month, day), month = month, day = day, yearless = yearless })
end

function Parser:dateAtom()
  local word = self:word()
  if not word then return nil end
  local relative = { today = 0, tomorrow = 1, yesterday = -1 }
  if word == "now" then
    self.i = self.i + 1
    return { date = os.time(), hasTime = true }
  end
  if relative[word] then
    self.i = self.i + 1
    local v = today()
    v.date = dates.addDays(v.date, relative[word])
    return self:finishDate(v)
  end
  local holiday = dates.holidays[word]
  if holiday then
    self.i = self.i + 1
    return self:monthDay(holiday[1], holiday[2])
  end
  local month = dates.months[word]
  local nextToken = self:peek(1)
  if month and nextToken and nextToken.t == "num" and nextToken.integer then
    if nextToken.n <= 31 then
      self.i = self.i + 2
      return self:monthDay(month, nextToken.n)
    elseif nextToken.n >= 1000 and nextToken.n <= 9999 then
      self.i = self.i + 2
      return { date = dates.make(math.tointeger(nextToken.n), month, 1) }
    end
  end
  local direction = (word == "next" or word == "last" or word == "this") and word
  local weekday = dates.weekdays[direction and self:word(1) or word]
  if weekday then
    self.i = self.i + (direction and 2 or 1)
    local v = today()
    local delta = (weekday - dates.parts(v.date).wday) % 7
    if direction == "last" then
      delta = delta - 7
    elseif direction == "next" and delta == 0 then
      delta = 7
    end
    v.date = dates.addDays(v.date, delta)
    return self:finishDate(v)
  end
  if (direction == "next" or direction == "last") and self:word(1) then
    local unit = units.lookup(self:word(1))
    if unit and (calendarMonths[unit.id] or calendarDays[unit.id]) then
      self.i = self.i + 2
      return shiftDate(today(), quantity(1, unit), direction == "next" and 1 or -1)
    end
  end
  local zone, count = self:lookup(dates.zone)
  if zone and self:word(count) == "time" then
    self.i = self.i + count + 1
    return { date = os.time(), hasTime = true, zone = zone }
  end
  if word == "time" then
    self.i = self.i + 1
    return { date = os.time(), hasTime = true }
  end
end

function Parser:substance(v)
  local source = unitsSignature(v.units)
  if source ~= massSignature and source ~= volumeSignature then return v end
  local start = self.i
  self:accept("of")
  while densities.modifiers[self:word() or ""] and not self:lookup(densities.lookup) do self.i = self.i + 1 end
  local word = self:word()
  if not word or self.context.variables and self.context.variables[word] then
    self.i = start
    return v
  end
  local found, count = self:lookup(densities.lookup)
  self.i = self.i + (count or 1)
  local following = self:lookup(densities.lookup)
  if following and (found or not infix[word] and word ~= "and") then
    fail(string.format("Unknown ingredient “%s %s”", found and found.name or word, self:word()))
  end
  if found then
    v.substance = found
  else
    self.i = start
  end
  return v
end

function Parser:withUnits(n, money)
  local token = self:peek()
  if token and token.t == "word" and (not token.spaced or token.s == "k") then
    local multiplier = attachedMultipliers[token.s] or money and moneyMultipliers[token.s]
    if multiplier then
      n = n * multiplier
      self.i = self.i + 1
    end
  end
  while self:word() and multipliers[self:word()] do
    n = n * multipliers[self:word()]
    self.i = self.i + 1
  end
  if money then return n end
  if self:word() == "in" then
    local following = self:peek(1)
    local ends = not following or following.t == "op" and following.s ~= "(" and following.s ~= "%"
      or following.t == "word" and (following.s == "in" or following.s == "to" or following.s == "as")
    if not ends then return scalar(n) end
  end
  local list = self:unitExpression(true)
  if list then return self:substance({ n = n, units = list }) end
  return scalar(n)
end

function Parser:numberAtom()
  local token = self:peek()
  self.i = self.i + 1
  local month = dates.months[self:word() or ""]
  if self:word() == "of" and dates.months[self:word(1) or ""] then
    month = dates.months[self:word(1)]
    self.i = self.i + 1
  end
  if month and token.integer and token.n >= 1 and token.n <= 31 then
    self.i = self.i + 1
    return self:monthDay(month, token.n)
  end
  local n = token.n
  local function fractionAt(offset)
    local numerator, denominator = self:peek(offset), self:peek(offset + 2)
    if numerator and numerator.integer and self:op("/", offset + 1) and denominator and denominator.integer
      and not self:peek(offset + 1).spaced and not denominator.spaced and denominator.n ~= 0 then
      return numerator.n / denominator.n
    end
  end
  if token.integer and self:peek() and self:peek().spaced and fractionAt(0) then
    n = n + fractionAt(0)
    self.i = self.i + 3
  elseif fractionAt(-1) then
    local start = self.i
    self.i = self.i + 2
    local v = self:peek() and self:peek().spaced and self:withUnits(fractionAt(-3))
    if v and (#v.units > 0 or self:word() == "of") then return v end
    self.i = start
  end
  return self:withUnits(n)
end

function Parser:currencyAtom(unit)
  local sign = 1
  if self:op("-") then
    sign = -1
    self.i = self.i + 1
  end
  local token = self:peek()
  if not token or token.t ~= "num" then return nil end
  self.i = self.i + 1
  local list = { { u = unit, e = 1 } }
  local n = sign * self:withUnits(token.n, true)
  local start = self.i
  if self:op("/") or self:word() == "per" then
    self.i = self.i + 1
    local term = self:unitTerm()
    local following = self:peek()
    if term and not (following and following.t == "num" and not following.spaced) and not term.u.currency then
      table.insert(list, { u = term.u, e = -term.e })
    else
      self.i = start
    end
  end
  return { n = n, units = list }
end

function Parser:arguments()
  local args = {}
  if self:op("(") then
    self.i = self.i + 1
    while not self:op(")") and self:peek() do
      table.insert(args, self:expression(0))
      if not self:op(",") then break end
      self.i = self.i + 1
    end
    if self:op(")") then
      self.i = self.i + 1
    elseif self:peek() then
      fail()
    end
    return args
  end
  self:accept("of")
  local outer = self.inList
  self.inList = true
  repeat
    table.insert(args, self:expression(21))
    local more = self:op(",") or self:word() == "and"
    if more then
      self.i = self.i + 1
      self:accept("and")
    end
  until not more
  self.inList = outer
  return args
end

function Parser:atom()
  local token = self:peek()
  if not token then fail() end
  if token.t == "num" then return self:numberAtom() end
  if token.t == "time" then
    self.i = self.i + 1
    local p = dates.parts(os.time())
    local v = { date = dates.fromDays(p.days, token.secs), hasTime = true, timeOnly = true }
    local start = self.i
    self:accept("on")
    local day = self:dateAtom()
    if day and not day.hasTime then
      v.date, v.timeOnly = dates.fromDays(dates.parts(day.date).days, token.secs), nil
    else
      self.i = start
    end
    return self:finishDate(v)
  end
  if token.t == "date" then
    self.i = self.i + 1
    return self:finishDate({ date = dates.make(token.y, token.m, token.d) })
  end
  if token.t == "currency" then
    self.i = self.i + 1
    local v = self:currencyAtom(token.u)
    if v then return v end
    return { n = 1, units = { { u = token.u, e = 1 } }, bare = true }
  end
  if token.t == "op" then
    if token.s == "(" then
      self.i = self.i + 1
      local outer = self.inList
      self.inList = false
      local v = self:expression(0)
      self.inList = outer
      if self:op(")") then
        self.i = self.i + 1
      elseif self:peek() then
        fail()
      end
      local list = self:unitExpression(true)
      return list and isScalar(v) and { n = v.n, units = list } or list and fail() or v
    elseif token.s == "-" or token.s == "+" then
      self.i = self.i + 1
      local v = self:expression(25)
      if v.date then fail("Can’t negate a date") end
      if token.s == "+" then return v end
      return { n = -v.n, units = v.units, percent = v.percent, substance = v.substance }
    end
    fail()
  end
  if token.t == "junk" then fail(nil, self.i) end

  local word = token.s:lower()
  local variable = self.context.variables and self.context.variables[word]
  if variable then
    self.i = self.i + 1
    return variable
  end
  if (word == "ans" or word == "answer" or word == "prev") and self.context.answer then
    self.i = self.i + 1
    return self.context.answer
  end
  if word == "square" and self:word(1) == "root" then
    self.i = self.i + 2
    return functions.sqrt(self:arguments()[1] or fail())
  elseif word == "cube" and self:word(1) == "root" then
    self.i = self.i + 2
    return functions.cbrt(self:arguments()[1] or fail())
  end
  if functions[word] and self:peek(1) and (self:op("(", 1) or not units.lookup(token.s) or self:word(1) == "of") then
    self.i = self.i + 1
    local args = self:arguments()
    if #args == 0 then fail() end
    return functions[word](table.unpack(args))
  end
  local date = self:dateAtom()
  if date then return date end
  local density = word == "density"
  if density then
    self.i = self.i + 1
    self:accept("of")
  end
  local substance, count = self:lookup(densities.lookup)
  if substance and density then
    self.i = self.i + count
    return { n = substance.factor / 1000, units = { { u = units.byId.g, e = 1 }, { u = units.byId.mL, e = -1 } } }
  elseif substance and self:peek(count) and self:peek(count).t == "num" then
    self.i = self.i + count
    local v = self:numberAtom()
    if not v.date and v.substance == nil then
      local kind = unitsSignature(v.units)
      if kind == massSignature or kind == volumeSignature then v.substance = substance end
    end
    return v
  end
  if word == "timespan" then
    self.i = self.i + 1
    return { n = 1, units = { { u = units.byId.day, e = 1 } }, bare = true, timespan = true }
  end
  if word == "a" or word == "an" then
    self.i = self.i + 1
    local list = self:unitExpression(true)
    if list then return self:substance({ n = 1, units = list }) end
    if constants[self:word() or ""] or multipliers[self:word() or ""] then return self:expression(25) end
    fail(nil, self.i - 1)
  end
  if constants[word] and token.s ~= "E" then
    self.i = self.i + 1
    return self:withUnits(constants[word])
  end
  if multipliers[word] then return self:withUnits(1) end
  local list = self:unitExpression(true)
  if list then
    if #list == 1 and list[1].u.currency then
      local v = self:currencyAtom(list[1].u)
      if v then return v end
    end
    return self:substance({ n = 1, units = list, bare = true })
  end
  fail(nil, self.i)
end

function Parser:infixOperator(left)
  local token = self:peek()
  if token.t == "op" then
    if token.s == "(" then return "*", 20, 0 end
    local entry = infix[token.s]
    if entry then return entry[1], entry[2], 1 end
    return nil
  end
  if token.t ~= "word" then return nil end
  local word = token.s:lower()
  if word == "multiplied" and self:word(1) == "by" then return "*", 20, 2 end
  if word == "divided" and self:word(1) == "by" then return "/", 20, 2 end
  if word == "to" and self:word(1) == "the" and self:word(2) == "power" then
    return "^", 30, self:word(3) == "of" and 4 or 3
  end
  if word == "and" and not self.inList then return "+", 10, 1 end
  if (word == "a" or word == "an") and self:word(1) and not left.date and #left.units > 0 then
    if units.lookup(self:peek(1).s) then return "/", 20, 1 end
  end
  if (word == "is" or word == "are") and left.bare then return "convert", 1, 1 end
  if word == "for" and not left.date then
    for _, part in ipairs(left.units) do
      if part.e < 0 and part.u.dims.T then return "*", 20, 1 end
    end
  end
  local entry = infix[word]
  if entry then return entry[1], entry[2], 1 end
  if constants[word] or functions[word] or self.context.variables and self.context.variables[word] then
    return "*", 20, 0
  end
end

local function rollYear(v, direction, reference)
  if v.yearless and (v.date - reference) * direction < 0 then
    local p = dates.parts(v.date)
    v.date = dates.addMonths(v.date, 12 * direction)
    if dates.parts(v.date).d ~= p.d then return v end
  end
  return v
end

local function countBetween(left, from, to)
  if left.timespan then return dateDifference(from, to) end
  if unitId(left) == "workday" then
    return quantity(dates.workdaysBetween(from.date, to.date), units.byId.workday)
  end
  return convert(dateDifference(from, to), left.units)
end

function Parser:dateCount(left, name)
  if not left.bare or not isDuration(left) then fail() end
  local reference = today()
  local outer = self.inList
  self.inList = name == "between"
  local v = self:expression(3)
  self.inList = outer
  if name == "between" then
    if not self:accept("and", "to") and not self:op("-") then fail() end
    local other = self:expression(3)
    if not v.date or not other.date then fail("That needs two dates") end
    return countBetween(left, v, rollYear(other, 1, v.date))
  end
  if not v.date then fail("That needs a date") end
  if v.hasTime then reference = { date = os.time(), hasTime = true } end
  if name == "until" then return countBetween(left, reference, rollYear(v, 1, reference.date)) end
  return countBetween(left, rollYear(v, -1, reference.date), reference)
end

local bases = {
  hex = 16, hexadecimal = 16, binary = 2, bin = 2, octal = 8, oct = 8,
}
local formats = {
  fraction = "fraction", scientific = "scientific", decimal = "decimal", number = "decimal",
  timestamp = "timestamp", unix = "timestamp", iso = "iso", iso8601 = "iso", date = "date",
}

local function withFormat(v, fields)
  local out = {}
  for k, value in pairs(v) do out[k] = value end
  for k, value in pairs(fields) do out[k] = value end
  return out
end

function Parser:formatTarget(left)
  local token = self:peek()
  if not token then return nil end
  local word = self:word()
  if self:op("%") or word == "percent" or word == "percentage" then
    self.i = self.i + 1
    local kind = self:accept("of", "on", "off")
    if kind then return percentRatio(kind, left, self:expression(3)) end
    if not isScalar(left) then fail("Can’t convert that to a percentage") end
    return { n = left.n, units = {}, percent = true }
  end
  if word == "nearest" then
    self.i = self.i + 1
    local step = self:expression(3)
    if left.date or step.date then fail() end
    if not isScalar(step) then left = convert(left, step.units) end
    return { n = round(left.n / step.n) * step.n, units = left.units, substance = left.substance }
  end
  if token.t == "num" and token.integer then
    local following = self:word(1)
    local places = following == "decimal" and (self:word(2) == "places" or self:word(2) == "place") and 3
      or (following == "dp" or following == "decimals" or following == "digits" or following == "places"
        or following == "decimal") and 2
    if places then
      if left.date then fail("Can’t round a date") end
      self.i = self.i + places
      local scale = 10 ^ math.min(token.n, 15)
      return { n = round(left.n * scale) / scale, units = left.units, percent = left.percent, substance = left.substance, places = math.tointeger(math.min(token.n, 15)) }
    end
  end
  if bases[word] then
    self.i = self.i + 1
    toInteger(left)
    return withFormat(left, { base = bases[word] })
  end
  local format = formats[word]
  if format then
    self.i = self.i + 1
    if word == "scientific" then self:accept("notation") end
    if word == "unix" then self:accept("time", "timestamp") end
    if format == "date" then
      if left.date then return withFormat(left, { hasTime = false }) end
      if not isScalar(left) then fail("Can’t convert that to a date") end
      if not (math.abs(left.n) < 1e12) then fail("That date is too far away") end
      return { date = left.n, hasTime = true }
    elseif format == "timestamp" or format == "iso" then
      if not left.date then fail("That needs a date") end
      if format == "timestamp" then return withFormat(scalar(math.floor(left.date)), { format = "timestamp" }) end
      return withFormat(left, { format = "iso" })
    end
    if left.date then fail("Can’t convert a date to a number") end
    if format == "decimal" then return scalar(left.n) end
    return withFormat(left, { format = format })
  end
end

function Parser:conversion(left)
  if not self:peek() then return left end
  if left.bare and self:peek() then
    local token = self:peek()
    if token.t == "num" or token.t == "currency" and self:peek(1) or self:word() == "a" or self:word() == "an" then
      local v = self:expression(3)
      if not v.date and v.substance == nil then v.substance = left.substance end
      return convert(v, left.units)
    end
  end
  self:accept("a", "an", "the")
  if not self:peek() then return left end
  local formatted = self:formatTarget(left)
  if formatted then return formatted end
  if left.date then
    if self:accept("local") then
      self:accept("time")
      return { date = left.date, hasTime = left.hasTime }
    end
    local zone = self:zone()
    if zone then
      self:accept("time")
      return { date = left.date, hasTime = true, zone = zone }
    end
    local other = self:expression(3)
    if not other.date then fail("Can’t convert a date to that") end
    if other.timeOnly and other.date < left.date then other.date = dates.addDays(other.date, 1, other.zone) end
    return dateDifference(left, rollYear(other, 1, left.date))
  end
  local list = self:unitExpression()
  if not list then
    local token = self:peek()
    if token.t == "word" then
      self.i = #self.tokens + 1
      fail(string.format("Unknown unit “%s”", token.s))
    end
    fail()
  end
  local target = self:substance({ n = 1, units = list })
  if not left.date and left.substance == nil then left = withFormat(left, { substance = target.substance }) end
  local converted = convert(left, list)
  if #list == 1 and list[1].e == 1 then
    local split = { list[1].u }
    while self:word() == "and" or self:op(",") do
      local start = self.i
      self.i = self.i + 1
      self:accept("and")
      local unit, count = self:lookup(units.lookup)
      if not unit or signature(unit.dims) ~= signature(list[1].u.dims) then
        self.i = start
        break
      end
      self.i = self.i + count
      table.insert(split, unit)
    end
    if #split > 1 then
      table.sort(split, function(a, b) return a.factor > b.factor end)
      converted = convert(converted, { { u = split[1], e = 1 } })
      converted.split = split
    end
  end
  return converted
end

local function bitwise(name, a, b)
  local x, y = toInteger(a), toInteger(b)
  if name == "&" then return scalar((x & y) + 0.0) end
  if name == "|" then return scalar((x | y) + 0.0) end
  if name == "xor" then return scalar((x ~ y) + 0.0) end
  if name == "<<" then return scalar(x * 2.0 ^ y) end
  return scalar((x // 2.0 ^ y))
end

function Parser:postfix(v)
  if self:op("%") or self:word() == "percent" or self:word() == "pct" then
    if not isScalar(v) or v.percent then fail() end
    self.i = self.i + 1
    return { n = v.n / 100, units = {}, percent = true }
  elseif self:op("!") then
    self.i = self.i + 1
    return functions.fact(v)
  elseif self:word() == "squared" or self:word() == "cubed" then
    local exponent = powerWords[self:word()]
    self.i = self.i + 1
    return power(v, scalar(exponent))
  end
end

function Parser:compound(left)
  local token = self:peek()
  local joined = 0
  if self:word() == "and" and not self.inList then
    joined = 1
    token = self:peek(1)
  end
  if left.date or left.bare or #left.units ~= 1 or left.units[1].e ~= 1 or not token or token.t ~= "num" then return nil end
  local start = self.i
  self.i = self.i + joined
  local right = self:numberAtom()
  if right.date or #right.units ~= 1 or right.units[1].e ~= 1 then
    self.i = start
    return nil
  end
  local metre, minute = units.byId.m, units.byId.min
  if isDuration(left) and right.units[1].u == metre then
    right = quantity(right.n, minute)
  elseif isDuration(right) and left.units[1].u == metre and #left.units == 1 then
    left = quantity(left.n, minute)
  end
  if unitsSignature(left.units) ~= unitsSignature(right.units) then
    self.i = start
    return nil
  end
  local v = add(left, right, left.n < 0 and -1 or 1)
  v.components = {}
  for _, component in ipairs(left.components or { left }) do table.insert(v.components, component) end
  table.insert(v.components, right)
  return v
end

function Parser:expression(minimum)
  local left = self:atom()
  while self:peek() do
    local compound = self:compound(left)
    local postfix = not compound and self:postfix(left)
    if compound then
      left = compound
    elseif postfix then
      left = postfix
    elseif self:word() == "ago" then
      if minimum > 3 then break end
      self.i = self.i + 1
      left = shiftDate(isDuration(left) and (left.units[1].u.factor or 0) < 86400 and { date = os.time(), hasTime = true } or today(), left, -1)
    else
      local name, precedence, consumed = self:infixOperator(left)
      if not name or precedence < minimum or precedence == minimum and name ~= "^" and minimum > 0 then break end
      self.i = self.i + consumed
      if name == "convert" then
        left = self:conversion(left)
      elseif name == "until" or name == "since" or name == "between" then
        left = self:dateCount(left, name)
      elseif name == "after" and left.bare then
        local from = self:expression(3)
        if not self:accept("to", "until", "till") then fail() end
        local to = self:expression(3)
        if not from.date or not to.date then fail("That needs two dates") end
        left = countBetween(left, from, rollYear(to, 1, from.date))
      else
        local right = self:expression(name == "^" and 24 or precedence)
        if name == "+" then
          left = add(left, right, 1)
        elseif name == "-" then
          left = add(left, right, -1)
        elseif name == "*" then
          left = multiply(left, right, 1)
        elseif name == "/" then
          left = multiply(left, right, -1)
        elseif name == "^" then
          left = power(left, right)
        elseif name == "mod" then
          if left.date or right.date then fail() end
          left = { n = left.n % (isScalar(left) and right.n or convert(right, left.units).n), units = left.units }
        elseif name == "of" and not left.percent then
          left = multiply(left, right, 1)
        elseif name == "of" or name == "on" or name == "off" then
          if not left.percent then fail() end
          left = percentOf(name, left, right)
        elseif name == "after" or name == "before" then
          if left.date or not right.date then fail("That needs a duration and a date") end
          left = shiftDate(right, left, name == "after" and 1 or -1)
        else
          left = bitwise(name, left, right)
        end
      end
    end
  end
  return left
end

-- Phrases that span the whole input, tried before the expression parser.
-- Patterns match lowercase text, and their captures are evaluated.

local function phrase(pattern, fn)
  return { pattern = pattern, fn = fn }
end

local function number(n) return scalar(n) end

local phrases = {
  phrase("^what %%%s*of (.+) is (.+)$", function(b, a) return percentRatio("of", a, b) end),
  phrase("^(.+) is what %%%s*of (.+)$", function(a, b) return percentRatio("of", a, b) end),
  phrase("^(.+) is what %%%s*off (.+)$", function(a, b) return percentRatio("off", a, b) end),
  phrase("^(.+) is what %%%s*on (.+)$", function(a, b) return percentRatio("on", a, b) end),
  phrase("^(.+) to (.+) is what %%$", function(a, b) return percentRatio("on", b, a) end),
  phrase("^%%%s*change from (.+) to (.+)$", function(a, b) return percentRatio("on", b, a) end),
  phrase("^%%%s*change between (.+) and (.+)$", function(a, b) return percentRatio("on", b, a) end),
  phrase("^(.+) to (.+) as %%$", function(a, b) return percentRatio("on", b, a) end),
  phrase("^(.+%%) of what is (.+)$", function(p, v) return multiply(v, number(p.n), -1) end),
  phrase("^(.+%%) off what is (.+)$", function(p, v) return multiply(v, number(1 - p.n), -1) end),
  phrase("^(.+%%) on what is (.+)$", function(p, v) return multiply(v, number(1 + p.n), -1) end),
  phrase("^(.+) is (.+%%) of what$", function(v, p) return multiply(v, number(p.n), -1) end),
  phrase("^(.+) is (.+%%) off what$", function(v, p) return multiply(v, number(1 - p.n), -1) end),
  phrase("^(.+) is (.+%%) on what$", function(v, p) return multiply(v, number(1 + p.n), -1) end),
  phrase("^(.+) is to (.+) as what is to (.+)$", function(a, b, d) return multiply(multiply(a, b, -1), d, 1) end),
  phrase("^(.+) is to (.+) as (.+) is to what$", function(a, b, c) return multiply(c, multiply(a, b, -1), -1) end),
}

local compounding = {
  monthly = 12, quarterly = 4, daily = 365, weekly = 52, yearly = 1, annually = 1,
}

local function finance(text, context)
  local lower = text:lower()
  local kind, period
  local prefix, after = lower:match("^([%a%s]-)%s+on ()")
  if prefix then
    if prefix:match("interest$") then
      kind = "interest"
    elseif prefix:match("payments?$") then
      kind = "repayment"
      period = prefix:match("^total") and "total" or prefix:match("^annual") and "annual"
        or prefix:match("^yearly") and "annual" or "monthly"
    else
      return nil
    end
    text = text:sub(after)
    lower = text:lower()
  end

  local perYear = 1
  local from, to, name = lower:find("%s+compound%a*%s+(%a+)")
  if from and compounding[name] then
    perYear = compounding[name]
    text = text:sub(1, from - 1) .. text:sub(to + 1)
    lower = text:lower()
  end

  local rateStart, rateEnd, rateText = lower:find("%s+at%s+([%d.]+)%s*%%")
  if not rateStart or not tonumber(rateText) then return nil end
  text = text:sub(1, rateStart - 1) .. text:sub(rateEnd + 1):gsub("^%s*per%s+annum", ""):gsub("^%s*interest", "")
  lower = text:lower()
  local principalEnd, termStart
  for _, word in ipairs({ "for", "over", "after" }) do
    principalEnd, termStart = lower:match("^.-()%s+" .. word .. "%s+()")
    if principalEnd then break end
  end
  if not principalEnd then return nil end

  local principal = evaluate(text:sub(1, principalEnd - 1), context)
  local term = evaluate(text:sub(termStart), context)
  if not principal or not term or principal.date or not isDuration(term) then return nil end
  local years = convert(term, { { u = units.byId.year, e = 1 } }).n
  years = nearInteger(years * 12) and nearInteger(years * 12) / 12 or years
  local rate = tonumber(rateText) / 100
  local n
  if kind == "repayment" then
    local months = years * 12
    n = rate == 0 and principal.n / months or principal.n * (rate / 12) / (1 - (1 + rate / 12) ^ -months)
    if period == "annual" then n = n * 12 elseif period == "total" then n = n * months end
  else
    n = principal.n * (1 + rate / perYear) ^ (perYear * years)
    if kind == "interest" then n = n - principal.n end
  end
  return { n = n, units = principal.units }
end

local function zoneDifference(lower)
  local first, second = lower:match("^time difference between (.+) and (.+)$")
  local a, b = first and dates.zone(first), second and dates.zone(second)
  if not a or not b then return nil end
  local now = os.time()
  return quantity((dates.offset(now, b) - dates.offset(now, a)) / 3600, units.byId.h)
end

local function tryPhrases(text, context)
  local lower = text:lower()
  local difference = zoneDifference(lower)
  if difference then return difference end
  for _, p in ipairs(phrases) do
    local captures = { lower:match(p.pattern) }
    if captures[1] then
      local values, from = {}, 1
      for i, capture in ipairs(captures) do
        local start, close = lower:find(capture, from, true)
        values[i] = evaluate(text:sub(start, close), context)
        from = close + 1
        if not values[i] or values[i].date then return nil end
      end
      return p.fn(table.unpack(values))
    end
  end
  return finance(text, context)
end

local fillers = {
  "^what is ", "^what's ", "^whats ", "^what are ", "^how much is ", "^how many ", "^how much ",
  "^calculate ", "^compute ", "^convert ", "^solve ", "^the ", "^what time is ", "^what day is ",
}

local function normalize(text)
  text = text:gsub("%s+", " "):gsub("^ ", ""):gsub("[ =?]+$", "")
  for _, r in ipairs(replacements) do text = text:gsub(r[1], (r[2]:gsub("%%", "%%%%"))) end
  text = text:gsub("[Pp]er ?cent%f[%A]", "%%"):gsub("[Pp]ercentage%f[%A]", "%%")
  text = text:gsub("^%s+", ""):gsub("%s+", " "):gsub("%s+$", "")
  text = text:gsub("^[Ww]hat time is it", "now")
  local changed = true
  while changed do
    changed = false
    for _, filler in ipairs(fillers) do
      local _, close = text:lower():find(filler)
      if close and not text:lower():match("^what is %%") then
        text = text:sub(close + 1)
        changed = true
      end
    end
  end
  local rest = text:match("^[Hh]ow long (.+)$") or text:match("^[Tt]ime (.+)$")
  local preposition = rest and rest:lower():match("^%a+")
  if preposition == "until" or preposition == "till" or preposition == "since" or preposition == "between" then
    text = "timespan " .. rest
  end
  text = text:gsub("([Aa]ll)%-(purpose)", "%1 %2"):gsub("([Ss]elf)%-(r[ia]i?sing)", "%1 %2"):gsub("half%-and%-half", "half and half")
  text = text:gsub("%% tip on ", "%% of ")
  text = text:gsub(" are there in ", " in "):gsub(" are in ", " in "):gsub(" is in ", " in ")
  return text
end

local function parse(text, context)
  local tokens = tokenize(text)
  local first = tokens[1]
  if first and context.answer and first.t == "op" and infix[first.s] and first.s ~= "-" then
    table.insert(tokens, 1, { t = "word", s = "ans" })
  end
  for _ = 1, 40 do
    local last = tokens[#tokens]
    while last and (last.t == "op" and (infix[last.s] or last.s == "(" or last.s == ",")
      or last.t == "word" and #tokens > 1 and infix[last.s:lower()] and last.s:lower() ~= "in") do
      table.remove(tokens)
      last = tokens[#tokens]
    end
    if #tokens == 0 then return nil end
    local parser = setmetatable({ tokens = tokens, i = 1, context = context }, Parser)
    local ok, result = pcall(function()
      local v = parser:expression(0)
      if parser:peek() then
        local token = parser:peek()
        fail(nil, (token.t == "word" or token.t == "junk") and parser.i or nil)
      end
      return v
    end)
    if ok then
      if result.bare then return nil end
      return result
    end
    if type(result) ~= "table" then return nil, nil, result end
    if not result.unknown then return nil, result.message end
    table.remove(tokens, result.unknown)
  end
end

evaluate = function(text, context)
  context = context or {}
  text = normalize(text)
  if text == "" then return nil end
  local ok, v = pcall(tryPhrases, text, context)
  if ok and v then return v end
  if not ok and type(v) == "table" and v.message then return nil, v.message end
  if not ok and type(v) ~= "table" then return nil, nil, v end
  return parse(text, context)
end

local reserved = { ans = true, answer = true, prev = true, clear = true, time = true, now = true, ago = true }

local function isReserved(name)
  return reserved[name] or infix[name] or functions[name] or constants[name] or multipliers[name] or powerWords[name]
    or dates.months[name] or dates.weekdays[name] or dates.holidays[name] or units.lookup(name) ~= nil
    or name == "today" or name == "tomorrow" or name == "yesterday" or name == "a" or name == "an"
end

-- Returns the value, plus the variable name if the text is an assignment.
function M.evaluate(text, context)
  local name, rest = text:match("^%s*([%a_]+)%s*=%s*(.+)$")
  if name then
    name = name:lower()
    if isReserved(name) then return nil, string.format("“%s” already has a meaning", name) end
    local v, message, bug = evaluate(rest, context)
    if not v then return nil, message, bug end
    return v, nil, nil, name
  end
  return evaluate(text, context)
end

-- Formatting

local function group(digits)
  local sign, whole, rest = digits:match("^(-?)(%d+)(.*)$")
  whole = whole:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
  return sign .. whole .. rest
end

local function trimZeros(s)
  return s:find(".", 1, true) and (s:gsub("0+$", ""):gsub("%.$", "")) or s
end

local function formatNumber(n, places)
  if n ~= n then return "undefined" end
  if n == math.huge then return "∞" elseif n == -math.huge then return "-∞" end
  local size = math.abs(n)
  if size >= 1e15 or size > 0 and size < 1e-6 then
    return (string.format("%.6e", n):gsub("%.?0*e", "e"):gsub("e%+?(-?)0*(%d)", "e%1%2"))
  end
  if places then return group(string.format("%." .. places .. "f", n)) end
  local decimals = 4
  if size > 0 and size < 1 then decimals = 3 - math.floor(math.log(size, 10)) end
  local text = trimZeros(string.format("%." .. decimals .. "f", n))
  return group(text == "-0" and "0" or text)
end

local function preciseNumber(n)
  local size = math.abs(n)
  if size >= 1e15 and size < math.huge then return (string.format("%.15g", n):gsub("e%+", "e")) end
  if n ~= n or size == math.huge or size > 0 and size < 1e-6 then return (formatNumber(n):gsub(",", "")) end
  local decimals = size == 0 and 0 or math.max(0, 11 - math.floor(math.log(size, 10)))
  return trimZeros(string.format("%." .. math.min(decimals, 17) .. "f", n))
end

local function formatBase(n, base)
  local value = math.tointeger(n)
  local sign = value < 0 and "-" or ""
  if value < 0 then value = -value end
  local digits = {}
  repeat
    table.insert(digits, 1, ("0123456789ABCDEF"):sub(value % base + 1, value % base + 1))
    value = value // base
  until value <= 0
  return sign .. ({ [16] = "0x", [2] = "0b", [8] = "0o" })[base] .. table.concat(digits)
end

local function fraction(n)
  local sign, size = n < 0 and "-" or "", math.abs(n)
  if size > 1e6 or n % 1 == 0 then return nil end
  for denominator = 2, 1000 do
    local numerator = math.floor(size * denominator + 0.5)
    if numerator > 0 and math.abs(size - numerator / denominator) < 1e-11 * math.max(1, size) then
      return string.format("%s%d/%d", sign, numerator, denominator)
    end
  end
end

local function unitLabel(unit, amount)
  if not unit.long then return unit.sym end
  return amount == "1" and unit.long[1] or unit.long[2]
end

local function formatSplit(v, list)
  local remaining = math.abs(v.n) * v.units[1].u.factor
  local last = list[#list]
  remaining = math.floor(remaining / last.factor * 100 + 0.5) / 100 * last.factor
  local parts = {}
  for i, unit in ipairs(list) do
    local amount = remaining / unit.factor
    if i < #list then
      amount = math.floor(amount + 1e-9)
      remaining = math.max(0, remaining - amount * unit.factor)
    end
    local text = trimZeros(string.format("%.2f", amount))
    if text ~= "0" or i == #list and #parts == 0 then
      table.insert(parts, text .. " " .. unitLabel(unit, text))
    end
  end
  return (v.n < 0 and "-" or "") .. table.concat(parts, " ")
end

function M.format(v)
  if v.date then
    if v.format == "iso" then return dates.iso(v.date, v.hasTime, v.zone) end
    return dates.format(v.date, v.hasTime, v.zone)
  end
  if v.percent then return formatNumber(v.n * 100, v.places) .. "%" end
  if v.split then return formatSplit(v, v.split) end
  if v.base then return formatBase(v.n, v.base) end
  if v.format == "timestamp" then return string.format("%.0f", v.n) end
  if v.format == "fraction" and fraction(v.n) then
    return fraction(v.n) .. (#v.units > 0 and " " .. unitsText(v.units) or "")
  end
  if v.format == "scientific" then
    return (string.format("%.6e", v.n):gsub("%.?0*e", "e"):gsub("e%+?(-?)0*(%d)", "e%1%2"))
      .. (#v.units > 0 and " " .. unitsText(v.units) or "")
  end
  if #v.units == 0 then return formatNumber(v.n, v.places) end

  local first = v.units[1]
  if first.u.currency and first.e == 1 then
    local size = math.abs(v.n)
    local places = v.places
    if not places and first.u.decimals <= 2 and (size >= 0.01 or size == 0) then places = first.u.decimals end
    local amount = formatNumber(size, places)
    if not places and first.u.decimals > 2 then
      amount = group(trimZeros(string.format("%." .. first.u.decimals .. "f", size)))
    end
    local sign = v.n < 0 and "-" or ""
    local suffix = unitsText(v.units):sub(#first.u.sym + 1)
    if first.u.prefix then return sign .. first.u.prefix .. amount .. suffix end
    return sign .. amount .. " " .. first.u.sym .. suffix
  end
  local amount = formatNumber(v.n, v.places)
  if #v.units == 1 and first.e == 1 then
    if first.u.id == "°" then return amount .. "°" end
    return amount .. " " .. unitLabel(first.u, amount)
  end
  return amount .. " " .. unitsText(v.units)
end

-- The value as input that evaluates back to it, without losing precision.
function M.editable(v)
  if v.date then return (dates.iso(v.date, v.hasTime, v.zone):gsub("[+-]%d%d:%d%d$", "")) end
  if v.percent then return preciseNumber(v.n * 100) .. "%" end
  if #v.units == 0 then return preciseNumber(v.n) end
  return preciseNumber(v.n) .. " " .. unitsText(v.units) .. (v.substance and " " .. v.substance.name or "")
end

-- The assumed density of the value's substance, if it has one.
function M.note(v)
  return v.substance and v.substance.note
end

local relatedUnits = {
  { "km", "m", "cm", "mm", "mi", "yd", "ft", "in" },
  { "kg", "g", "mg", "lb", "oz", "st" },
  { "year", "month", "week", "day", "h", "min", "s", "ms" },
  { "°C", "°F", "K" },
  { "L", "mL", "gal", "cup", "fl oz", "tbsp", "tsp" },
  { "ha", "acre" },
  { "km/h", "mph", "knots" },
  { "GB", "GiB", "MB", "MiB", "TB", "KB" },
  { "J", "kJ", "kcal", "kWh" },
  { "W", "kW", "hp" },
  { "bar", "psi", "kPa", "atm" },
  { "mpg", "L/100km" },
  { "°", "rad" },
  { "USD", "EUR", "GBP", "JPY", "CAD", "AUD" },
}

local related = {}
for _, ids in ipairs(relatedUnits) do
  for _, id in ipairs(ids) do
    local unit = units.byId[id]
    if unit then
      local key = signature(unit.dims)
      related[key] = related[key] or {}
      table.insert(related[key], unit)
    end
  end
end

local maxRelated = 5
local durationUnits = { units.byId.day, units.byId.h, units.byId.min, units.byId.s }

-- Other ways to express a value, each { text, label }.
function M.alternatives(v)
  local out, seen = {}, { [M.format(v)] = true }
  local function insert(text, label)
    if text and not seen[text] then
      seen[text] = true
      table.insert(out, { text = text, label = label })
    end
  end

  if v.date then
    insert(dates.iso(v.date, v.hasTime, v.zone), "ISO 8601")
    if v.zone then insert(dates.format(v.date, true), "Local time") end
    local from = v.hasTime and { date = os.time(), hasTime = true } or today()
    local difference = dateDifference(from, v)
    if difference.n ~= 0 then
      local size = M.format({ n = math.abs(difference.n), units = difference.units })
      insert(size .. (difference.n > 0 and " from now" or " ago"), "Relative")
    end
    insert(string.format("%d", math.floor(v.date)), "Unix timestamp")
    return out
  end
  if v.n ~= v.n or math.abs(v.n) == math.huge then return out end

  if isScalar(v) then
    if v.base then insert(formatNumber(v.n), "Decimal") end
    insert(preciseNumber(v.n), v.percent and "Decimal" or "Full precision")
    if not v.percent then
      insert(fraction(v.n), "Fraction")
      if v.n % 1 == 0 and v.n >= 0 and v.n < 2 ^ 53 then
        insert(formatBase(v.n, 16), "Hexadecimal")
        insert(formatBase(v.n, 2), "Binary")
        insert(formatBase(v.n, 8), "Octal")
      end
    end
    return out
  end

  if isDuration(v) and unitId(v) ~= "workday" and math.abs(v.n * unitFactor(v.units)) >= 60 then
    local converted = convert(v, { { u = units.byId.s, e = 1 } })
    insert(formatSplit(converted, durationUnits), "Duration")
  end
  if unitId(v) == "ft" and v.n % 1 ~= 0 then insert(formatSplit(v, { units.byId.ft, units.byId["in"] }), "Feet and inches") end
  if v.substance then
    local isMass = unitsSignature(v.units) == massSignature
    for _, id in ipairs(isMass and { "cup", "tbsp", "tsp", "mL" } or { "g", "oz", "lb" }) do
      local converted = convert(v, { { u = units.byId[id], e = 1 } })
      if math.abs(converted.n) >= 0.01 then insert(M.format(converted), isMass and "Volume" or "Weight") end
    end
  end
  local count = 0
  local smallest = isDuration(v) and 0.1 or 0.01
  for _, unit in ipairs(related[unitsSignature(v.units)] or {}) do
    if count == maxRelated or unitId(v) == "workday" then break end
    if unit ~= v.units[1].u or #v.units > 1 then
      local ok, converted = pcall(convert, v, { { u = unit, e = 1 } })
      local size = ok and math.abs(converted.n)
      if ok and (unit.offset or unit.currency or size >= smallest and size < 1e7) then
        insert(M.format(converted), unit.currency and unit.id or "Conversion")
        count = count + 1
      end
    end
  end
  insert(preciseNumber(v.n), "Number only")
  return out
end

-- Values as plain tables, for hs.settings.

function M.serialize(v)
  if v.date then return { date = v.date, hasTime = v.hasTime or false, zone = v.zone } end
  if v.n ~= v.n or math.abs(v.n) == math.huge then return nil end
  local list = {}
  for i, part in ipairs(v.units) do list[i] = { id = part.u.id, e = part.e } end
  return { n = v.n, percent = v.percent or false, units = list, substance = v.substance and v.substance.name }
end

function M.deserialize(data)
  if type(data) ~= "table" then return nil end
  if data.date then return { date = data.date, hasTime = data.hasTime, zone = data.zone } end
  if not data.n then return nil end
  local list = {}
  for i, part in ipairs(data.units or {}) do
    local unit = units.byId[part.id]
    if not unit then return nil end
    list[i] = { u = unit, e = part.e }
  end
  return { n = data.n + 0.0, percent = data.percent or nil, units = list, substance = data.substance and densities.lookup(data.substance) }
end

return M
