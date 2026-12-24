-- Exercises that teach this config: each one gives a goal, and the dojo checks when you reach it.
local M = {}

---@class gab.dojo.Exercise
---@field id string chapter and name, like "basics.words"
---@field title string
---@field goal string
---@field keys string[] the keys that the exercise teaches
---@field maps? string[] the keys from the config that the exercise needs; the tests check that they exist
---@field par integer the keys of the best solution
---@field hints? string[] first the idea, then the keys
---@field solution gab.dojo.Step[]
---@field file? string the file to change or to start from
---@field files? table<string, string> the sandbox files, by relative path
---@field open? string[] the files to open, the last one in front; default: { file }
---@field cursor? integer[] row from 1, column from 0
---@field target? string|fun(ctx: table): string the content that file must have
---@field check? fun(ctx: table): boolean the goal, when it is not a content
---@field setup? fun(ctx: table)
---@field git? boolean make the sandbox a git repository
---@field challenge? boolean the last exercise of a chapter: no hints, and it unlocks the next chapter
---@field chapter gab.dojo.Chapter
---@field index integer

---@class gab.dojo.Chapter
---@field id string
---@field title string
---@field about string
---@field exercises gab.dojo.Exercise[]
---@field index integer

M.chapter_ids = { "basics", "edit", "find" }

local chapters ---@type gab.dojo.Chapter[]?
local by_id = {} ---@type table<string, gab.dojo.Exercise>
local queue = {} ---@type string[]

---@return gab.dojo.Chapter[]
function M.chapters()
  if chapters then
    return chapters
  end
  chapters = {}
  for i, id in ipairs(M.chapter_ids) do
    local ch = require("gab.dojo.chapters." .. id)
    ch.id, ch.index = id, i
    for j, ex in ipairs(ch.exercises) do
      ex.chapter, ex.index = ch, j
      by_id[ex.id] = ex
    end
    chapters[i] = ch
  end
  return chapters
end

function M.ids()
  local ids = {}
  for _, ch in ipairs(M.chapters()) do
    for _, ex in ipairs(ch.exercises) do
      ids[#ids + 1] = ex.id
    end
  end
  return ids
end

function M.get(id)
  M.chapters()
  return by_id[id]
end

local function done(ex)
  return require("gab.dojo.progress").done(ex.id)
end

local function challenge_done(ch)
  for _, ex in ipairs(ch.exercises) do
    if ex.challenge and not done(ex) then
      return false
    end
  end
  return true
end

function M.unlocked(ch)
  return ch.index == 1 or challenge_done(M.chapters()[ch.index - 1])
end

-- The challenge of a chapter is open as soon as the chapter before is open: pass it to skip ahead.
function M.available(ex)
  local ch = ex.chapter
  if ex.challenge then
    return ch.index == 1 or M.unlocked(M.chapters()[ch.index - 1])
  end
  return M.unlocked(ch) and (ex.index == 1 or done(ch.exercises[ex.index - 1]))
end

---@param ch? gab.dojo.Chapter only in this chapter
function M.next_exercise(ch)
  for _, c in ipairs(ch and { ch } or M.chapters()) do
    for _, ex in ipairs(c.exercises) do
      if not done(ex) and M.available(ex) then
        return ex
      end
    end
  end
end

function M.start(id)
  local ex = M.get(id)
  if not ex then
    return vim.notify("No dojo exercise " .. id, vim.log.levels.ERROR)
  end
  return require("gab.dojo.session").start(ex)
end

function M.next()
  local id = table.remove(queue, 1)
  if id then
    return M.start(id)
  end
  local ex = M.next_exercise()
  if ex then
    return M.start(ex.id)
  end
  M.quit()
  vim.notify("Every exercise is done. Come back for the review.", vim.log.levels.INFO)
end

function M.review()
  queue = vim.list_slice(require("gab.dojo.progress").due(M.ids()), 1, 5)
  if #queue == 0 then
    return vim.notify("Nothing to review today.", vim.log.levels.INFO)
  end
  M.next()
end

function M.restart()
  local s = require("gab.dojo.session").current
  if s then
    M.start(s.ex.id)
  end
end

function M.quit()
  queue = {}
  require("gab.dojo.session").stop()
end

function M.open()
  require("gab.dojo.ui").dashboard()
end

function M.hint()
  local hint = require("gab.dojo.session").hint()
  if not hint then
    vim.notify("No more hints. Watch the solution from the menu.", vim.log.levels.INFO)
  end
end

-- <leader>h: the exercise menu in an exercise, else the dashboard.
function M.menu()
  local session = require("gab.dojo.session")
  local s = session.current
  if not s or vim.api.nvim_get_current_tabpage() ~= s.tab then
    return M.open()
  end
  local items = {}
  if not s.ex.challenge then
    if s.hints < #(s.ex.hints or {}) then
      items[#items + 1] = { "Show a hint (no stars)", M.hint }
    end
    items[#items + 1] = { "Watch the solution", session.watch }
  end
  vim.list_extend(items, { { "Restart", M.restart }, { "Dashboard", M.open }, { "Quit the dojo", M.quit } })
  vim.ui.select(items, {
    prompt = s.ex.title,
    format_item = function(item)
      return item[1]
    end,
  }, function(item)
    if item then
      item[2]()
    end
  end)
end

local commands = {
  start = M.start,
  next = M.next,
  review = M.review,
  hint = M.hint,
  watch = function()
    require("gab.dojo.session").watch()
  end,
  restart = M.restart,
  quit = M.quit,
}

function M.command(opts)
  local name, arg = opts.fargs[1], opts.fargs[2]
  if not name then
    return M.open()
  end
  local fn = commands[name]
  if not fn then
    return vim.notify("Unknown :Dojo command " .. name, vim.log.levels.ERROR)
  end
  fn(arg)
end

function M.complete(_, line)
  local args = vim.split(line, "%s+")
  if #args <= 2 then
    return vim.tbl_keys(commands)
  end
  if args[2] == "start" then
    return M.ids()
  end
  return {}
end

---@return { id: string, done: boolean, keys: integer, result?: table }?
function M.status()
  local s = require("gab.dojo.session").current
  return s and { id = s.ex.id, done = s.done, keys = s.keys, result = s.result }
end

return M
