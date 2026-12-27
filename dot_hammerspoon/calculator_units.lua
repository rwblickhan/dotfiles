-- Units and currencies for calculator.lua. A unit has a symbol, a factor to
-- its dimension's base unit, and its dimensions; compound units such as mph
-- also have parts, so that they cancel against other units.

local M = {}

local exact, folded = {}, {}

M.byId = {}

local function register(unit, names)
  M.byId[unit.id] = unit
  exact[unit.id] = exact[unit.id] or unit
  for _, name in ipairs(names) do
    exact[name] = exact[name] or unit
    local lower = name:lower()
    folded[lower] = folded[lower] or unit
    if #name > 3 and not name:match("s$") then folded[lower .. "s"] = folded[lower .. "s"] or unit end
  end
  folded[unit.id:lower()] = folded[unit.id:lower()] or unit
  return unit
end

local function split(names)
  local out = {}
  for name in names:gmatch("[^,]+") do table.insert(out, name) end
  return out
end

local function define(id, factor, dims, names, extra)
  local unit = { id = id, sym = id, factor = factor, dims = dims }
  for k, v in pairs(extra or {}) do unit[k] = v end
  return register(unit, split(names))
end

local function defineAll(dims, list)
  for _, u in ipairs(list) do define(u[1], u[2], dims, u[3], u[4]) end
end

local L, AREA, VOLUME = { L = 1 }, { L = 2 }, { L = 3 }
local TIME, MASS, DATA, ANGLE = { T = 1 }, { M = 1 }, { D = 1 }, { A = 1 }
local ENERGY = { M = 1, L = 2, T = -2 }
local POWER = { M = 1, L = 2, T = -3 }
local PRESSURE = { M = 1, L = -1, T = -2 }
local FORCE = { M = 1, L = 1, T = -2 }

defineAll(L, {
  { "m", 1, "meter,metre" },
  { "km", 1000, "kilometer,kilometre,kms" },
  { "cm", 0.01, "centimeter,centimetre,cms" },
  { "mm", 0.001, "millimeter,millimetre" },
  { "dm", 0.1, "decimeter,decimetre" },
  { "µm", 1e-6, "um,micrometer,micrometre,micron" },
  { "nm", 1e-9, "nanometer,nanometre" },
  { "in", 0.0254, "inch,inches" },
  { "ft", 0.3048, "foot,feet" },
  { "yd", 0.9144, "yard,yds" },
  { "mi", 1609.344, "mile" },
  { "nmi", 1852, "nautical mile" },
  { "fathom", 1.8288, "fathom" },
  { "furlong", 201.168, "furlong" },
  { "AU", 149597870700, "astronomical unit" },
  { "ly", 9460730472580800, "light year,lightyear" },
  { "pc", 3.0856775814913673e16, "parsec" },
})

defineAll(TIME, {
  { "h", 3600, "hour,hr,hrs", { long = { "hour", "hours" } } },
  { "min", 60, "minute,mins", { long = { "minute", "minutes" } } },
  { "s", 1, "second,sec,secs", { long = { "second", "seconds" } } },
  { "ms", 1e-3, "millisecond" },
  { "µs", 1e-6, "us,microsecond" },
  { "ns", 1e-9, "nanosecond" },
  { "day", 86400, "d,days", { long = { "day", "days" } } },
  { "workday", 86400, "workdays,business day,working day,weekday", { long = { "workday", "workdays" } } },
  { "week", 604800, "wk,wks,weeks", { long = { "week", "weeks" } } },
  { "fortnight", 1209600, "fortnight", { long = { "fortnight", "fortnights" } } },
  { "month", 86400 * 365.2425 / 12, "mo,mos,months", { long = { "month", "months" } } },
  { "quarter", 86400 * 365.2425 / 4, "quarter", { long = { "quarter", "quarters" } } },
  { "year", 86400 * 365.2425, "yr,yrs,years", { long = { "year", "years" } } },
  { "decade", 864000 * 365.2425, "decade", { long = { "decade", "decades" } } },
  { "century", 8640000 * 365.2425, "century,centuries", { long = { "century", "centuries" } } },
})

defineAll(MASS, {
  { "kg", 1, "kilogram,kilo,kgs" },
  { "g", 1e-3, "gram,gramme,gm" },
  { "mg", 1e-6, "milligram" },
  { "µg", 1e-9, "ug,mcg,microgram" },
  { "lb", 0.45359237, "pound,lbs" },
  { "oz", 0.028349523125, "ounce" },
  { "st", 6.35029318, "stone,stones" },
  { "t", 1000, "tonne,metric ton" },
  { "ton", 907.18474, "tons,short ton,us ton" },
  { "long ton", 1016.0469088, "imperial ton" },
  { "ozt", 0.0311034768, "troy ounce" },
  { "ct", 0.0002, "carat" },
})

defineAll({ K = 1 }, {
  { "°C", 1, "degC,C,celsius,centigrade,degrees C,degrees celsius,degree celsius", { offset = 273.15 } },
  { "°F", 5 / 9, "degF,F,fahrenheit,degrees F,degrees fahrenheit,degree fahrenheit", { offset = 459.67 * 5 / 9 } },
  { "K", 1, "kelvin", { offset = 0 } },
})

defineAll(AREA, {
  { "acre", 4046.8564224, "acre", { long = { "acre", "acres" } } },
  { "ha", 10000, "hectare" },
})

defineAll(VOLUME, {
  { "L", 1e-3, "l,liter,litre" },
  { "mL", 1e-6, "ml,milliliter,millilitre,cc" },
  { "cL", 1e-5, "cl,centiliter,centilitre" },
  { "dL", 1e-4, "dl,deciliter,decilitre" },
  { "gal", 0.003785411784, "gallon,us gallon" },
  { "qt", 0.000946352946, "quart" },
  { "pt", 0.000473176473, "pint,us pint" },
  { "cup", 0.0002365882365, "cups", { long = { "cup", "cups" } } },
  { "fl oz", 2.95735295625e-5, "fluid ounce,floz" },
  { "tbsp", 1.478676478125e-5, "tablespoon,tbs" },
  { "tsp", 4.92892159375e-6, "teaspoon" },
  { "imp gal", 0.00454609, "imperial gallon,uk gallon" },
  { "imp pt", 0.00056826125, "imperial pint,uk pint" },
  { "imp fl oz", 2.84130625e-5, "imperial fluid ounce" },
  { "bbl", 0.158987294928, "barrel" },
})

defineAll(ENERGY, {
  { "J", 1, "joule" },
  { "kJ", 1e3, "kilojoule" },
  { "MJ", 1e6, "megajoule" },
  { "GJ", 1e9, "gigajoule" },
  { "cal", 4.184, "calorie" },
  { "kcal", 4184, "kilocalorie" },
  { "Wh", 3600, "watt hour" },
  { "kWh", 3.6e6, "kilowatt hour" },
  { "MWh", 3.6e9, "megawatt hour" },
  { "GWh", 3.6e12, "gigawatt hour" },
  { "eV", 1.602176634e-19, "electronvolt" },
  { "BTU", 1055.05585262, "british thermal unit" },
})

defineAll(POWER, {
  { "W", 1, "watt" },
  { "mW", 1e-3, "milliwatt" },
  { "kW", 1e3, "kilowatt" },
  { "MW", 1e6, "megawatt" },
  { "GW", 1e9, "gigawatt" },
  { "hp", 745.6998715822702, "horsepower" },
})

defineAll(PRESSURE, {
  { "Pa", 1, "pascal" },
  { "hPa", 100, "hectopascal" },
  { "kPa", 1e3, "kilopascal" },
  { "MPa", 1e6, "megapascal" },
  { "bar", 1e5, "bars" },
  { "mbar", 100, "millibar" },
  { "psi", 6894.757293168361, "pounds per square inch" },
  { "atm", 101325, "atmosphere" },
  { "mmHg", 133.322387415, "torr" },
  { "inHg", 3386.389, "inches of mercury" },
})

defineAll(FORCE, {
  { "N", 1, "newton" },
  { "kN", 1e3, "kilonewton" },
  { "lbf", 4.4482216152605, "pound force" },
})

defineAll({ T = -1 }, {
  { "Hz", 1, "hertz" },
  { "kHz", 1e3, "kilohertz" },
  { "MHz", 1e6, "megahertz" },
  { "GHz", 1e9, "gigahertz" },
  { "rpm", 1 / 60, "rpm" },
})

defineAll({ I = 1 }, {
  { "A", 1, "amp,amps,ampere" },
  { "mA", 1e-3, "milliamp" },
})
defineAll({ I = 1, T = 1 }, {
  { "coulomb", 1, "coulomb" },
  { "Ah", 3600, "amp hour" },
  { "mAh", 3.6, "milliamp hour" },
})
defineAll({ M = 1, L = 2, T = -3, I = -1 }, {
  { "V", 1, "volt" },
  { "mV", 1e-3, "millivolt" },
  { "kV", 1e3, "kilovolt" },
})
defineAll({ M = 1, L = 2, T = -3, I = -2 }, {
  { "Ω", 1, "ohm,ohms" },
  { "kΩ", 1e3, "kiloohm,kohm" },
})

defineAll(ANGLE, {
  { "°", math.pi / 180, "deg,degree" },
  { "rad", 1, "radian" },
  { "grad", math.pi / 200, "gradian" },
  { "turn", 2 * math.pi, "turns,revolution" },
  { "arcmin", math.pi / 10800, "arcminute" },
  { "arcsec", math.pi / 648000, "arcsecond" },
})

define("B", 8, DATA, "byte")
define("bit", 1, DATA, "bits")
for i, p in ipairs({ { "k", "kilo" }, { "M", "mega" }, { "G", "giga" }, { "T", "tera" }, { "P", "peta" } }) do
  local upper = p[1]:upper()
  local binary = p[2]:sub(1, 2) .. "bi"
  define(p[1] .. "B", 8 * 1000 ^ i, DATA, p[2] .. "byte," .. upper .. "B")
  define(upper .. "iB", 8 * 1024 ^ i, DATA, binary .. "byte")
  define(p[1] .. "b", 1000 ^ i, DATA, p[2] .. "bit," .. upper .. "b," .. p[1]:lower() .. "bit")
end

local function dimsOf(parts)
  local dims = {}
  for _, part in ipairs(parts) do
    for d, e in pairs(part.u.dims) do
      dims[d] = (dims[d] or 0) + e * part.e
      if dims[d] == 0 then dims[d] = nil end
    end
  end
  return dims
end

local function compound(id, names, ...)
  local parts, factor = {}, 1
  for _, p in ipairs({ ... }) do
    local unit = M.byId[p[1]]
    table.insert(parts, { u = unit, e = p[2] })
    factor = factor * unit.factor ^ p[2]
  end
  define(id, factor, dimsOf(parts), names, { parts = parts })
end

compound("mph", "miles per hour", { "mi", 1 }, { "h", -1 })
compound("km/h", "kmh,kph,kmph", { "km", 1 }, { "h", -1 })
compound("knots", "knot,kn,kt,kts", { "nmi", 1 }, { "h", -1 })
compound("fps", "fps", { "ft", 1 }, { "s", -1 })
compound("mpg", "miles per gallon", { "mi", 1 }, { "gal", -1 })
compound("bps", "bps", { "bit", 1 }, { "s", -1 })
compound("kbps", "kbps", { "kb", 1 }, { "s", -1 })
compound("Mbps", "mbps", { "Mb", 1 }, { "s", -1 })
compound("Gbps", "gbps", { "Gb", 1 }, { "s", -1 })
define("L/100km", 1e-8, AREA, "lperhundredkm")

-- Currencies

local symbols = {
  USD = "$", EUR = "€", GBP = "£", JPY = "¥", INR = "₹", KRW = "₩", ILS = "₪", VND = "₫", PHP = "₱",
  UAH = "₴", TRY = "₺", NGN = "₦", BTC = "₿", CAD = "CA$", AUD = "A$", NZD = "NZ$", HKD = "HK$",
  SGD = "S$", TWD = "NT$", MXN = "MX$", BRL = "R$", CNY = "CN¥",
}

local currencyNames = {
  USD = "dollar,buck,us dollar", EUR = "euro", GBP = "pound sterling,sterling,british pound,quid", JPY = "yen,japanese yen",
  CAD = "canadian dollar", AUD = "australian dollar", NZD = "new zealand dollar", HKD = "hong kong dollar",
  SGD = "singapore dollar", INR = "rupee,indian rupee", CNY = "yuan,rmb,renminbi", CHF = "franc,swiss franc",
  MXN = "mexican peso", KRW = "korean won", SEK = "swedish krona", NOK = "norwegian krone",
  DKK = "danish krone", THB = "baht", BRL = "brazilian real", ILS = "shekel", TRY = "turkish lira",
  PLN = "zloty", BTC = "bitcoin", ETH = "ethereum",
}

local uppercaseOnly = {}
for code in ("ALL AMD BAM CUP GEL LAK MAD MOP PEN RON SOS STD STN TOP TRY"):gmatch("%a+") do
  uppercaseOnly[code] = true
end

local wholeCurrencies = { JPY = true, KRW = true, VND = true, CLP = true, ISK = true, IDR = true }

local function defineCurrency(code)
  if M.byId[code] then return M.byId[code] end
  local unit = {
    id = code,
    sym = code,
    prefix = symbols[code],
    currency = true,
    decimals = code == "BTC" and 8 or code == "ETH" and 6 or wholeCurrencies[code] and 0 or 2,
    dims = { C = 1 },
  }
  M.byId[code] = unit
  exact[code] = exact[code] or unit
  if not uppercaseOnly[code] then folded[code:lower()] = folded[code:lower()] or unit end
  for _, name in ipairs(split(currencyNames[code] or "")) do
    folded[name] = folded[name] or unit
    folded[name .. "s"] = folded[name .. "s"] or unit
  end
  return unit
end

for code in ("USD EUR GBP JPY CAD AUD NZD CHF CNY HKD SGD INR KRW MXN BRL SEK NOK DKK PLN CZK HUF ILS TRY ZAR THB PHP IDR MYR TWD VND AED SAR UAH NGN BTC ETH"):gmatch("%a+") do
  defineCurrency(code)
end

M.currencySymbols = {}
for code, symbol in pairs(symbols) do table.insert(M.currencySymbols, { symbol, M.byId[code] }) end
table.insert(M.currencySymbols, { "US$", M.byId.USD })
table.insert(M.currencySymbols, { "C$", M.byId.CAD })
table.sort(M.currencySymbols, function(a, b)
  if #a[1] == #b[1] then return a[1] < b[1] end
  return #a[1] > #b[1]
end)

function M.setRates(perDollar)
  for code, rate in pairs(perDollar) do
    if type(rate) == "number" and rate > 0 and code:match("^%u%u%u$") then
      defineCurrency(code).factor = 1 / rate
    end
  end
end

function M.lookup(name)
  if name == "a" or name == "an" then return nil end
  return exact[name] or folded[name:lower()]
end

M.dimsOf = dimsOf

return M
