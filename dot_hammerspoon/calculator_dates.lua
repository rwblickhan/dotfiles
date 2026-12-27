-- Dates and time zones for calculator.lua. Moments are Unix timestamps; a nil
-- zone is the local one.

local M = {}

local zoneDirectory = "/usr/share/zoneinfo/"

M.months = {}
for i, name in ipairs({ "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december" }) do
  M.months[name] = i
  M.months[name:sub(1, 3)] = i
end
M.months.sept = 9

M.weekdays = {}
for i, name in ipairs({ "sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday" }) do
  M.weekdays[name] = i
  M.weekdays[name:sub(1, 3)] = i
end
M.weekdays.tues, M.weekdays.thur, M.weekdays.thurs = 3, 5, 5

M.holidays = { christmas = { 12, 25 }, halloween = { 10, 31 } }

local monthNames = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local weekdayNames = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }

local aliases = {
  utc = "UTC", gmt = "UTC", zulu = "UTC",
  pst = "America/Los_Angeles", pdt = "America/Los_Angeles", pt = "America/Los_Angeles", pacific = "America/Los_Angeles",
  mst = "America/Denver", mdt = "America/Denver", cst = "America/Chicago", cdt = "America/Chicago",
  est = "America/New_York", edt = "America/New_York", et = "America/New_York", eastern = "America/New_York",
  bst = "Europe/London", cet = "Europe/Paris", cest = "Europe/Paris", eet = "Europe/Athens",
  ist = "Asia/Kolkata", jst = "Asia/Tokyo", kst = "Asia/Seoul", hkt = "Asia/Hong_Kong", sgt = "Asia/Singapore",
  aest = "Australia/Sydney", aedt = "Australia/Sydney", nzst = "Pacific/Auckland", nzdt = "Pacific/Auckland",
  ["san francisco"] = "America/Los_Angeles", sf = "America/Los_Angeles", seattle = "America/Los_Angeles",
  ["san diego"] = "America/Los_Angeles", ["las vegas"] = "America/Los_Angeles", portland = "America/Los_Angeles",
  california = "America/Los_Angeles", la = "America/Los_Angeles", nyc = "America/New_York",
  boston = "America/New_York", miami = "America/New_York", atlanta = "America/New_York",
  washington = "America/New_York", philadelphia = "America/New_York", austin = "America/Chicago",
  dallas = "America/Chicago", houston = "America/Chicago", montreal = "America/Toronto", ottawa = "America/Toronto",
  calgary = "America/Edmonton", rio = "America/Sao_Paulo",
  beijing = "Asia/Shanghai", shenzhen = "Asia/Shanghai", china = "Asia/Shanghai", mumbai = "Asia/Kolkata",
  delhi = "Asia/Kolkata", ["new delhi"] = "Asia/Kolkata", bangalore = "Asia/Kolkata", bengaluru = "Asia/Kolkata",
  india = "Asia/Kolkata", japan = "Asia/Tokyo", osaka = "Asia/Tokyo", kyoto = "Asia/Tokyo", korea = "Asia/Seoul",
  taiwan = "Asia/Taipei", israel = "Asia/Jerusalem", ["tel aviv"] = "Asia/Jerusalem", ["abu dhabi"] = "Asia/Dubai",
  uk = "Europe/London", england = "Europe/London", edinburgh = "Europe/London", manchester = "Europe/London",
  france = "Europe/Paris", germany = "Europe/Berlin", munich = "Europe/Berlin", frankfurt = "Europe/Berlin",
  hamburg = "Europe/Berlin", spain = "Europe/Madrid", barcelona = "Europe/Madrid", italy = "Europe/Rome",
  milan = "Europe/Rome", geneva = "Europe/Zurich", kyiv = "Europe/Kyiv", canberra = "Australia/Sydney",
  wellington = "Pacific/Auckland", hawaii = "Pacific/Honolulu",
}

local zones

local function loadZones()
  zones = {}
  local file = io.open(zoneDirectory .. "zone.tab", "r")
  if file then
    for line in file:lines() do
      local id = line:match("^%u%u\t[^\t]+\t([%w/_+-]+)")
      if id then zones[id:match("([^/]+)$"):gsub("_", " "):lower()] = id end
    end
    file:close()
  end
  for name, id in pairs(aliases) do zones[name] = id end
end

function M.zone(name)
  if not zones then loadZones() end
  return zones[name:lower()]
end

function M.zoneName(zone)
  return (zone:match("([^/]+)$"):gsub("_", " "))
end

local offsets = {}

local function parseOffset(s)
  local sign, h, m = (s or ""):match("([+-])(%d%d)(%d%d)")
  if not sign then return 0 end
  return (sign == "-" and -1 or 1) * (tonumber(h) * 3600 + tonumber(m) * 60)
end

function M.offset(t, zone)
  if zone == "UTC" then return 0 end
  t = math.floor(t)
  if not zone then return parseOffset(os.date("%z", t)) end
  local key = zone .. ":" .. t // 900
  if not offsets[key] then
    local pipe = io.popen(string.format("TZ='%s' /bin/date -r %d +%%z", zone, t))
    offsets[key] = parseOffset(pipe and pipe:read("a"))
    if pipe then pipe:close() end
  end
  return offsets[key]
end

function M.daysFromCivil(y, m, d)
  y = y + (m - 1) // 12
  m = (m - 1) % 12 + 1
  if m <= 2 then y = y - 1 end
  local era = y // 400
  local yoe = y - era * 400
  local doy = (153 * (m + (m > 2 and -3 or 9)) + 2) // 5 + d - 1
  return era * 146097 + yoe * 365 + yoe // 4 - yoe // 100 + doy - 719468
end

local function civilFromDays(z)
  z = z + 719468
  local era = z // 146097
  local doe = z - era * 146097
  local yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
  local doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
  local mp = (5 * doy + 2) // 153
  local m = mp + (mp < 10 and 3 or -9)
  return yoe + era * 400 + (m <= 2 and 1 or 0), m, doy - (153 * mp + 2) // 5 + 1
end

function M.isValid(y, m, d)
  if m < 1 or m > 12 or d < 1 then return false end
  local _, month = civilFromDays(M.daysFromCivil(y, m, d))
  return month == m
end

function M.fromDays(days, secs, zone)
  local civil = days * 86400 + (secs or 0)
  local t = civil - M.offset(civil, zone)
  return civil - M.offset(t, zone)
end

function M.make(y, m, d, secs, zone)
  return M.fromDays(M.daysFromCivil(y, m, d), secs, zone)
end

function M.parts(t, zone)
  local civil = math.floor(t) + M.offset(t, zone)
  local days, secs = civil // 86400, civil % 86400
  local y, m, d = civilFromDays(days)
  return { y = y, m = m, d = d, days = days, secs = secs, wday = (days + 4) % 7 + 1 }
end

function M.addMonths(t, months, zone)
  local p = M.parts(t, zone)
  local first = M.daysFromCivil(p.y, p.m + months, 1)
  local length = M.daysFromCivil(p.y, p.m + months + 1, 1) - first
  return M.fromDays(first + math.min(p.d, length) - 1, p.secs, zone)
end

function M.addDays(t, days, zone)
  local p = M.parts(t, zone)
  return M.fromDays(p.days + days, p.secs, zone)
end

local function isWorkday(days)
  local wday = (days + 4) % 7
  return wday ~= 0 and wday ~= 6
end

function M.addWorkdays(t, count, zone)
  local p = M.parts(t, zone)
  local days, step = p.days, count < 0 and -1 or 1
  local weeks = math.abs(count) // 5
  if weeks > 0 and isWorkday(days) then
    days = days + step * weeks * 7
    count = count - step * weeks * 5
  end
  local remaining = math.abs(count)
  while remaining > 0 do
    days = days + step
    if isWorkday(days) then remaining = remaining - 1 end
  end
  return M.fromDays(days, p.secs, zone)
end

function M.workdaysBetween(from, to)
  if to < from then return -M.workdaysBetween(to, from) end
  local first, last = M.parts(from).days, M.parts(to).days
  local weeks = (last - first) // 7
  local count = weeks * 5
  for day = first + weeks * 7, last - 1 do
    if isWorkday(day) then count = count + 1 end
  end
  return count
end

function M.format(t, hasTime, zone)
  local p = M.parts(t, zone)
  local text = string.format("%s, %s %d, %d", weekdayNames[p.wday], monthNames[p.m], p.d, p.y)
  if not hasTime then return text end
  local h, m, s = p.secs // 3600, p.secs // 60 % 60, p.secs % 60
  local time = string.format("%d:%02d", (h + 11) % 12 + 1, m)
  if s ~= 0 then time = time .. string.format(":%02d", s) end
  text = string.format("%s %s · %s", time, h < 12 and "AM" or "PM", text)
  return zone and text .. " (" .. M.zoneName(zone) .. ")" or text
end

function M.iso(t, hasTime, zone)
  local p = M.parts(t, zone)
  local text = string.format("%04d-%02d-%02d", p.y, p.m, p.d)
  if not hasTime then return text end
  local offset = M.offset(t, zone)
  local sign = offset < 0 and "-" or "+"
  offset = math.abs(offset)
  return text .. string.format("T%02d:%02d:%02d%s%02d:%02d", p.secs // 3600, p.secs // 60 % 60, p.secs % 60,
    sign, offset // 3600, offset // 60 % 60)
end

return M
