-- Results per exercise, kept in the state directory between sessions.
local M = {}

-- Days until a done exercise comes back in the review, by box. A good run moves it one box up.
M.intervals = { 1, 3, 7, 14, 30, 60 }

local data

local function path()
  return vim.fn.stdpath("state") .. "/dojo.json"
end

function M.load()
  if data then
    return data
  end
  data = { exercises = {} }
  local file = io.open(path(), "r")
  if file then
    local ok, decoded = pcall(vim.json.decode, file:read("*a"))
    file:close()
    if ok and type(decoded) == "table" and type(decoded.exercises) == "table" then
      data = decoded
    end
  end
  return data
end

function M.save()
  vim.fn.mkdir(vim.fn.fnamemodify(path(), ":h"), "p")
  local tmp = path() .. ".tmp"
  local file = assert(io.open(tmp, "w"))
  file:write(vim.json.encode(M.load()))
  file:close()
  assert(vim.uv.fs_rename(tmp, path()))
end

---@return table?
function M.get(id)
  return M.load().exercises[id]
end

function M.done(id)
  local entry = M.get(id)
  return entry ~= nil and entry.done == true
end

---@param result { stars: integer, keys: integer, time: number, helped: boolean }
function M.record(id, result)
  local exercises = M.load().exercises
  local entry = exercises[id] or {}
  exercises[id] = entry
  entry.done = true
  entry.runs = (entry.runs or 0) + 1
  entry.last = os.time()
  if not result.helped then
    entry.stars = math.max(entry.stars or 0, result.stars)
    entry.keys = math.min(entry.keys or math.huge, result.keys)
    entry.time = math.min(entry.time or math.huge, result.time)
  end
  entry.stars = entry.stars or 0
  entry.box = result.stars >= 2 and math.min((entry.box or 0) + 1, #M.intervals) or 1
  entry.due = entry.last + M.intervals[entry.box] * 86400
  M.save()
end

---@param ids string[]
---@return string[] ids of the done exercises that are due, the oldest first
function M.due(ids, now)
  now = now or os.time()
  local due = vim.tbl_filter(function(id)
    local entry = M.get(id)
    return entry ~= nil and entry.done and (entry.due or 0) <= now
  end, ids)
  table.sort(due, function(a, b)
    return M.get(a).due < M.get(b).due
  end)
  return due
end

function M.reset()
  data = { exercises = {} }
  M.save()
end

return M
