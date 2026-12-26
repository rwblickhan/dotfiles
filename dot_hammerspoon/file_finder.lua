-- File finder, mimicking Bloom's global search panel: an unindexed, real-time
-- fd search for file names containing every word of the query. A query starting
-- with ~ or / navigates folders instead, and an empty one lists recently used
-- items and the home folder. Return opens the item (folders open in Bloom),
-- cmd+U or cmd+Return reveals it in Bloom, cmd+F searches in the selected
-- folder (Delete in an empty query leaves it), and Tab completes the item's path.

local index = require("index")
local webchooser = require("webchooser")

local M = {}

local home = os.getenv("HOME")
local usageSettingsKey = "fileFinderUsage"
local fdPath = home .. "/.local/share/mise/shims/fd"
local searchRoots = { home, home .. "/Library/Mobile Documents" }
local homeExcludes = { "/Library" }
local excludes = { "**/*.app/*", "**/*.photoslibrary/*" }
local maxMatches = 8000
local maxResults = 50
local maxRecents = 8
local defaultPlaceholder = "Search files, or type ~ or / to browse…"

local results = {}
local usage = {}
local searchTask = nil
local generation = 0
local pendingActivation = nil
local scope = nil

local chooser

-- Paths

local function basename(path)
  return path:match("([^/]+)$") or path
end

local function parent(path)
  local dir = path:match("^(.*)/[^/]+$")
  return dir == "" and "/" or dir or "/"
end

local function join(dir, name)
  return dir == "/" and "/" .. name or dir .. "/" .. name
end

local function abbreviate(path)
  if path == home then return "~" end
  if path:sub(1, #home + 1) == home .. "/" then return "~" .. path:sub(#home + 1) end
  return path
end

local function isDirectory(path)
  return hs.fs.attributes(path, "mode") == "directory"
end

local function isFolder(path)
  local uti = hs.fs.fileUTI(path)
  return uti == "public.folder" or uti == "public.volume"
end

-- Results

local iconCache = {}

local function icon(path, directory)
  local extension = basename(path):match("^.+%.([^.]+)$")
  local key
  if directory and (extension == "app" or not extension and parent(path) == home) then
    key = path
  else
    key = (directory and "dir:" or "file:") .. (extension or ""):lower()
  end
  if iconCache[key] == nil then iconCache[key] = hs.image.iconForFile(path) or false end
  return iconCache[key] or nil
end

local function render(paths)
  results = {}
  local choices = {}
  for _, path in ipairs(paths) do
    if #results == maxResults then break end
    local mode = hs.fs.attributes(path, "mode")
    if mode then
      table.insert(results, path)
      choices[#results] = {
        text = basename(path),
        subText = abbreviate(parent(path)),
        detail = usage[path] and "Recently used" or nil,
        image = icon(path, mode == "directory"),
        folder = isFolder(path),
        id = #results,
      }
    end
  end
  chooser:choices(choices)
end

local function sortedPaths(scored)
  table.sort(scored, function(a, b)
    if a.rank == b.rank then
      local lowerA, lowerB = a.path:lower(), b.path:lower()
      if lowerA == lowerB then return a.path < b.path end
      return lowerA < lowerB
    end
    return a.rank > b.rank
  end)
  local paths = {}
  for i, s in ipairs(scored) do paths[i] = s.path end
  return paths
end

local function listFolder(dir, partial)
  local scored = {}
  pcall(function()
    for name in hs.fs.dir(dir) do
      if name ~= "." and name ~= ".." and (name:sub(1, 1) ~= "." or partial:sub(1, 1) == ".") then
        local path = join(dir, name)
        local rank = partial == "" and 0 or index.rank(partial, name, name, index.frecencyScore(usage[path]))
        if rank then table.insert(scored, { path = path, rank = rank }) end
      end
    end
  end)
  return sortedPaths(scored)
end

local function navigate(query)
  local expanded = query:gsub("^~", function() return home end)
  if query == "~" then expanded = home .. "/" end
  local dir, partial = expanded:match("^(.*)/([^/]*)$")
  if not dir then return {} end
  dir = dir:gsub("/+$", "")
  if dir == "" then dir = "/" end
  local paths = listFolder(dir, partial)
  if partial == "" and isDirectory(dir) then table.insert(paths, 1, dir) end
  return paths
end

local function recentsAndHome()
  local recents = {}
  for path, entry in pairs(usage) do
    table.insert(recents, { path = path, rank = entry.lastUsed })
  end
  local paths, seen = {}, {}
  for _, path in ipairs(sortedPaths(recents)) do
    if #paths == maxRecents then break end
    if hs.fs.attributes(path, "mode") then
      table.insert(paths, path)
      seen[path] = true
    end
  end
  for _, path in ipairs(listFolder(home, "")) do
    if not seen[path] then table.insert(paths, path) end
  end
  return paths
end

local function matchRank(query, words, path)
  local name = basename(path):lower()
  local rank = 1
  if name == query or name:match("^(.+)%.[^.]+$") == query then
    rank = 6
  elseif name:sub(1, #query) == query then
    rank = 4
  elseif name:find(query, 1, true) then
    rank = 2
  end
  for _, word in ipairs(words) do
    local start = name:find(word, 1, true)
    if start and (start == 1 or not name:sub(start - 1, start - 1):match("[%w\128-\255]")) then
      rank = rank + 1 / #words
    end
  end
  local _, depth = path:gsub("/", "")
  rank = rank / (1 + 0.03 * depth + 0.005 * #name)
  return rank * (1 + math.log(1 + index.frecencyScore(usage[path])))
end

-- Search

local function cancelSearch()
  generation = generation + 1
  pendingActivation = nil
  if searchTask then
    searchTask:terminate()
    searchTask = nil
  end
end

local function activate(path, revealOnly)
  index.recordUse(usageSettingsKey, path)
  if revealOnly then
    hs.task.new("/usr/bin/osascript", function(exitCode, _, stdErr)
      if exitCode ~= 0 then hs.alert.show("Reveal failed: " .. stdErr) end
    end, {
      "-e", "on run argv",
      "-e", 'tell application "Bloom"',
      "-e", "activate",
      "-e", "reveal files {POSIX file (item 1 of argv)}",
      "-e", "end tell",
      "-e", "end run",
      path,
    }):start()
    return
  end
  local args = isFolder(path) and { "-a", "Bloom", path } or { path }
  hs.task.new("/usr/bin/open", function(exitCode, _, stdErr)
    if exitCode ~= 0 then hs.alert.show("Open failed: " .. stdErr) end
  end, args):start()
end

local function closeAndActivate(path, revealOnly)
  chooser:hide()
  chooser:restoreFocus()
  activate(path, revealOnly)
end

local function search(query)
  local words = {}
  for word in query:lower():gmatch("%S+") do table.insert(words, word) end

  -- fd writes to a file because hs.task can split its output mid-character.
  local outputPath = os.tmpname()
  local args = {
    "-c", 'out="$1"; shift; exec "$@" > "$out"', "sh", outputPath,
    fdPath, "--absolute-path", "--ignore-case", "--fixed-strings", "--color=never",
    "--max-results=" .. maxMatches,
  }
  for _, exclude in ipairs(excludes) do table.insert(args, "--exclude=" .. exclude) end
  if not scope then
    for _, exclude in ipairs(homeExcludes) do table.insert(args, "--exclude=" .. exclude) end
  end
  for i = 2, #words do table.insert(args, "--and=" .. words[i]) end
  table.insert(args, "--")
  table.insert(args, words[1])
  for _, root in ipairs(scope and { scope } or searchRoots) do
    if isDirectory(root) then table.insert(args, root) end
  end

  local current = generation
  searchTask = hs.task.new("/bin/sh", function()
    local scored = {}
    if current == generation then
      local file = io.open(outputPath, "r")
      if file then
        for line in file:lines() do
          local path = line:gsub("/$", "")
          table.insert(scored, { path = path, rank = matchRank(table.concat(words, " "), words, path) })
        end
        file:close()
      end
    end
    os.remove(outputPath)
    if current ~= generation then return end
    searchTask = nil
    render(sortedPaths(scored))
    local activation = pendingActivation
    pendingActivation = nil
    if activation and results[1] then closeAndActivate(results[1], activation.revealOnly) end
  end, args)
  searchTask:start()
end

local function setScope(path)
  scope = path
  chooser:chip(path and basename(path))
  chooser:placeholderText(path and "Search" or defaultPlaceholder)
  chooser:query("")
end

local function refresh(query)
  cancelSearch()
  if index.trim(query) == "" then
    render(scope and listFolder(scope, "") or recentsAndHome())
  elseif query:match("^[~/]") then
    render(navigate(query))
  else
    search(query)
  end
end

chooser = webchooser.new(function(choice)
  cancelSearch()
  local path = choice and results[choice.id]
  if path then activate(path, hs.eventtap.checkKeyboardModifiers().cmd) end
end, {
  shortcuts = { "f", "u" },
  hints = {
    { keys = { "⌘", "F" }, label = "Search in this Folder", folderOnly = true },
    { keys = { "⌘", "U" }, label = "Reveal" },
    { keys = { "↩" }, label = "Open" },
  },
})
chooser:queryChangedCallback(refresh)
chooser:interceptCallback(function()
  if not searchTask then return false end
  pendingActivation = { revealOnly = hs.eventtap.checkKeyboardModifiers().cmd }
  return true
end)
chooser:completeCallback(function(choice)
  local path = results[choice.id]
  if path then chooser:query(abbreviate(path) .. (isDirectory(path) and path ~= "/" and "/" or "")) end
end)
chooser:chipRemovedCallback(function() setScope(nil) end)
chooser:shortcutCallback(function(key, choice)
  local path = results[choice.id]
  if key == "f" then
    if path and isFolder(path) then setScope(path) end
  elseif searchTask then
    pendingActivation = { revealOnly = true }
  elseif path then
    closeAndActivate(path, true)
  end
end)

function M.show()
  usage = hs.settings.get(usageSettingsKey) or {}
  setScope(nil)
  chooser:show()
end

return M
