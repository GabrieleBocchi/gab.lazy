-- Exercises that teach this config: each one gives a goal, and the dojo checks when you reach it.
local M = {}

---@class gab.dojo.Exercise
---@field id string chapter and name, like "basics.words"
---@field title string
---@field goal string
---@field keys string[] the keys that the exercise teaches; `:Dojo keys` and the coverage test read them
---@field maps? string[] the keys from the config that the exercise needs ("mode:lhs", default n); the tests check that they exist
---@field par integer the keys of the best solution
---@field uses? (string|string[])[] keys that a run must type, each a key or a list of choices: one star at most without them
---@field hints? string[] first the idea, then the keys
---@field solution gab.dojo.Step[]
---@field help? string a :help tag about the keys of the exercise
---@field text? string the content of file
---@field file? string the file to change or to start from; default "practice.txt" when text is set
---@field files? table<string, string> the sandbox files, by relative path
---@field open? string[] the files to open, the last one in front; default: { file }
---@field cursor? integer[] row from 1, column from 0
---@field target? string|fun(ctx: table): string the content that file must have
---@field check? fun(ctx: table): boolean the goal, when it is not a content
---@field setup? fun(ctx: table) runs when the files and the first commit exist, before the exercise tab opens
---@field after? fun(ctx: table) runs when the files are open, before the keys count
---@field vary? fun(rng: gab.dojo.Rng): table fields of a new text for a seed: text, target, cursor, solution, par…
---@field git? boolean make the sandbox a git repository
---@field slow? number seconds more in an exam, for a tool that takes time to start
---@field challenge? boolean the last exercise of a chapter: no hints, and it unlocks the next chapter
---@field lesson? boolean no check: the user tries the keys and marks it done
---@field lab? boolean the free sandbox of :Dojo lab
---@field chapter gab.dojo.Chapter
---@field index integer

---@class gab.dojo.Chapter
---@field id string
---@field title string
---@field about string
---@field vim? boolean the solutions are plain Vim keys: the coach can explain them
---@field exercises gab.dojo.Exercise[]
---@field index integer

M.chapter_ids =
  { "basics", "motions", "edit", "find", "windows", "code", "git", "search", "tools", "debug", "langs", "ai" }

-- Each belt needs the exams of its chapters and of every belt before it.
M.belts = {
  { name = "White", chapters = {} },
  { name = "Yellow", chapters = { "basics" } },
  { name = "Orange", chapters = { "motions", "edit" } },
  { name = "Green", chapters = { "find", "windows" } },
  { name = "Blue", chapters = { "code", "git" } },
  { name = "Brown", chapters = { "search", "tools" } },
  { name = "Black", chapters = { "debug", "langs" } },
}

-- An exam picks this many exercises of the chapter.
M.exam_size = 5

local chapters ---@type gab.dojo.Chapter[]?
local by_id = {} ---@type table<string, gab.dojo.Exercise>

local function progress()
  return require("gab.dojo.progress")
end

local function series()
  return require("gab.dojo.series")
end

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
      ex.id = id .. "." .. ex.id
      ex.chapter, ex.index = ch, j
      by_id[ex.id] = ex
    end
    chapters[i] = ch
  end
  return chapters
end

function M.chapter(id)
  for _, ch in ipairs(M.chapters()) do
    if ch.id == id then
      return ch
    end
  end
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
  return progress().done(ex.id)
end

local function challenge_done(ch)
  for _, ex in ipairs(ch.exercises) do
    if ex.challenge and not done(ex) then
      return false
    end
  end
  return true
end

-- Open when the challenge before it is done; a chapter stays open once you have done one of its exercises.
function M.unlocked(ch)
  if ch.index == 1 or challenge_done(M.chapters()[ch.index - 1]) then
    return true
  end
  for _, ex in ipairs(ch.exercises) do
    if done(ex) then
      return true
    end
  end
  return false
end

-- The challenge of a chapter is open as soon as the chapter before is open: pass it to skip ahead.
function M.available(ex)
  local ch = ex.chapter
  if done(ex) then
    return true
  end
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

-- The exercises with a check, for exams and reviews.
function M.drills(ch)
  return vim.tbl_filter(function(ex)
    return not ex.lesson
  end, ch.exercises)
end

function M.has_exam(ch)
  return #M.drills(ch) >= 3
end

function M.exam_open(ch)
  return M.has_exam(ch) and challenge_done(ch) and M.unlocked(ch)
end

---@return integer index of the belt in M.belts
function M.belt()
  local belt = 1
  for i, b in ipairs(M.belts) do
    for _, id in ipairs(b.chapters) do
      local ch = M.chapter(id)
      if ch and M.has_exam(ch) and not (progress().exam(id) or {}).passed then
        return belt
      end
    end
    belt = i
  end
  return belt
end

---@param id string
---@param opts? gab.dojo.StartOpts
function M.start(id, opts)
  local ex = M.get(id)
  if not ex then
    return vim.notify("No dojo exercise " .. id, vim.log.levels.ERROR)
  end
  if not (opts and opts.series) then
    series().cancel()
  end
  return require("gab.dojo.session").start(ex, opts)
end

function M.next()
  if series().current then
    return series().advance()
  end
  local ex = M.next_exercise()
  if ex then
    return M.start(ex.id)
  end
  M.quit()
  vim.notify("Every exercise is done. :Dojo practice keeps them fresh.", vim.log.levels.INFO)
end

-- The done exercises whose last runs have less than three stars or more keys than par, the weakest first.
function M.weak_spots()
  local score = {}
  local ids = vim.tbl_filter(function(id)
    local p, ex = progress().get(id), M.get(id)
    score[id] = p and p.done and not ex.lesson and progress().weakness(id, ex.par) or 0
    return score[id] > 0
  end, M.ids())
  table.sort(ids, function(a, b)
    if score[a] ~= score[b] then
      return score[a] > score[b]
    end
    return (progress().get(a).last or 0) < (progress().get(b).last or 0)
  end)
  return ids
end

-- Five exercises at most. The practice of the day has up to three due reviews, one new exercise and
-- the weak spots. After it, the practice takes the due reviews that are left, then the weak spots.
---@return { id: string, seed?: integer, kind: "review"|"new"|"weak" }[]
---@return boolean daily the practice of the day is still to do
function M.practice_items()
  local items, seen = {}, {}
  local function add(id, kind, seed)
    if #items < 5 and not seen[id] then
      seen[id] = true
      items[#items + 1] = { id = id, seed = seed, kind = kind }
    end
  end
  local due = progress().due(M.ids())
  local daily = not progress().load().daily[require("gab.dojo.util").day()]
  for _, id in ipairs(daily and vim.list_slice(due, 1, 3) or due) do
    add(id, "review", series().seed())
  end
  local new = daily and M.next_exercise()
  if new then
    add(new.id, "new")
  end
  for _, id in ipairs(M.weak_spots()) do
    add(id, "weak", series().seed())
  end
  return items, daily
end

function M.practice()
  local items, daily = M.practice_items()
  if #items == 0 then
    return vim.notify("Nothing to practise now: no reviews, no new exercises and no weak spots.", vim.log.levels.INFO)
  end
  series().begin(daily and "daily" or "drill", items)
end

---@param id? string a chapter; default: the chapter of the current exercise, or the last open exam
function M.exam(id)
  local ch = id and M.chapter(id)
  if id and not ch then
    return vim.notify("No dojo chapter " .. id, vim.log.levels.ERROR)
  end
  if not ch then
    local s = require("gab.dojo.session").current
    ch = s and M.has_exam(s.ex.chapter) and s.ex.chapter or nil
  end
  if not ch then
    for _, c in ipairs(M.chapters()) do
      if M.exam_open(c) then
        ch = c
      end
    end
  end
  if not ch then
    return vim.notify("Pass a chapter challenge to open its exam.", vim.log.levels.WARN)
  end
  if not M.has_exam(ch) then
    return vim.notify(ch.title .. " has no exam.", vim.log.levels.WARN)
  end
  if not M.exam_open(ch) then
    return vim.notify("Pass the challenge of " .. ch.title .. " to open its exam.", vim.log.levels.WARN)
  end
  local rng = require("gab.dojo.util").rng(series().seed())
  local items = vim.tbl_map(function(ex)
    return { id = ex.id, seed = series().seed() }
  end, rng.sample(M.drills(ch), M.exam_size))
  series().begin("exam", items, { chapter = ch, limit = series().time_limit(items) })
end

-- Race against the best run of an exercise, on the same text.
function M.ghost(id)
  local s = require("gab.dojo.session").current
  id = id or (s and s.ex.id)
  local ghost = id and progress().ghost(id)
  if not ghost then
    return vim.notify("No ghost yet: finish the exercise without help first.", vim.log.levels.WARN)
  end
  M.start(id, { seed = ghost.seed, mode = "ghost" })
end

function M.restart()
  local s = require("gab.dojo.session").current
  if not s then
    return
  end
  if s.ex.lab then
    return M.lab()
  end
  if s.series and series().current == s.series then
    return series().retry()
  end
  M.start(s.ex.id, { seed = s.run.seed, mode = s.mode == "watch" and "practice" or s.mode })
end

function M.quit()
  series().cancel()
  require("gab.dojo.session").stop()
end

function M.open()
  require("gab.dojo.views").dashboard()
end

function M.hint()
  local hint, why = require("gab.dojo.session").hint()
  if why == "off" then
    vim.notify("No hints in exams and challenges.", vim.log.levels.INFO)
  elseif why == "none" then
    vim.notify("This exercise has no hints.", vim.log.levels.INFO)
  elseif why == "used" then
    vim.notify("No more hints. Watch the solution from the menu.", vim.log.levels.INFO)
  end
end

local function has_tag(tag)
  return vim.tbl_contains(vim.fn.getcompletion(tag, "help"), tag)
end

-- lazy.nvim adds the docs of a plugin to the help only when it loads the plugin: load the plugin
-- whose docs have the tag.
---@return boolean found
function M.find_help(tag)
  if has_tag(tag) then
    return true
  end
  local ok, config = pcall(require, "lazy.core.config")
  if not ok then
    return false
  end
  local mark = "*" .. tag .. "*"
  for name, plugin in pairs(config.plugins) do
    for _, file in ipairs(vim.fn.glob(plugin.dir .. "/doc/*.txt", false, true)) do
      local f = io.open(file, "r")
      local text = f and f:read("*a") or ""
      if f then
        f:close()
      end
      if text:find(mark, 1, true) then
        require("lazy").load({ plugins = { name } })
        if not vim.uv.fs_stat(plugin.dir .. "/doc/tags") then
          pcall(vim.cmd.helptags, vim.fn.fnameescape(plugin.dir .. "/doc"))
        end
        return has_tag(tag)
      end
    end
  end
  return false
end

---@param ex? gab.dojo.Exercise default: the current one
function M.help(ex)
  local s = require("gab.dojo.session").current
  ex = ex or (s and s.ex)
  if not (ex and ex.help) then
    return vim.notify("This exercise has no help page.", vim.log.levels.INFO)
  end
  if not M.find_help(ex.help) then
    return vim.notify("No help page " .. ex.help, vim.log.levels.WARN)
  end
  vim.cmd("tab help " .. ex.help)
  require("gab.dojo.session").drop_tab_dir()
end

-- <leader>h: the exercise menu in an exercise, else the dashboard.
function M.menu()
  local session = require("gab.dojo.session")
  local s = session.current
  if not s or not session.own_tab(s) then
    return M.open()
  end
  local items = {}
  local function add(label, fn)
    items[#items + 1] = { label, fn }
  end
  if s.ex.lab then
    add("Reset the lab", M.lab)
  elseif s.ex.lesson then
    add("Mark the lesson as done", session.complete)
  elseif s.mode ~= "exam" and not s.ex.challenge then
    if s.hints < #(s.run.hints or {}) then
      add(("Show a hint (%s at most)"):format(s.hints == 0 and "two stars" or "one star"), M.hint)
    end
    add("Watch the solution (no stars)", session.watch)
  end
  if s.ex.help then
    add("Read the help: " .. s.ex.help, M.help)
  end
  if s.mode ~= "exam" and not s.ex.lab then
    add("Restart", M.restart)
  end
  -- The keys of the dashboard start other exercises, and that ends the series.
  if not (s.series and series().current == s.series) then
    add("Dashboard", M.open)
  end
  if s.series and series().current == s.series and s.series.stop then
    add("Show the results", M.next)
  else
    add(s.mode == "exam" and "Give up the exam" or "Quit the dojo", M.quit)
  end
  local resume = session.pause("<leader>h")
  vim.ui.select(items, {
    prompt = s.ex.title,
    format_item = function(item)
      return item[1]
    end,
  }, function(item)
    resume()
    if item then
      item[2]()
    end
  end)
end

function M.lab()
  series().cancel()
  require("gab.dojo.lab").start()
end

local commands = {
  start = function(id)
    if id then
      return M.start(id)
    end
    require("gab.dojo.pick").exercises()
  end,
  next = M.next,
  practice = M.practice,
  exam = M.exam,
  ghost = M.ghost,
  hint = M.hint,
  help = function()
    M.help()
  end,
  watch = function()
    require("gab.dojo.session").watch()
  end,
  done = function()
    require("gab.dojo.session").complete()
  end,
  restart = M.restart,
  quit = M.quit,
  stats = function()
    require("gab.dojo.views").stats()
  end,
  keys = function()
    require("gab.dojo.pick").keys()
  end,
  lab = M.lab,
}

function M.command(opts)
  require("gab.dojo.session").uncount_cmdline()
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
    local names = vim.tbl_keys(commands)
    table.sort(names)
    return names
  end
  if args[2] == "start" or args[2] == "ghost" then
    return M.ids()
  end
  if args[2] == "exam" then
    return vim.tbl_map(function(ch)
      return ch.id
    end, vim.tbl_filter(M.has_exam, M.chapters()))
  end
  return {}
end

---@return { id: string, done: boolean, keys: integer, mode: string, seed?: integer, result?: table }?
function M.status()
  local s = require("gab.dojo.session").current
  return s and { id = s.ex.id, done = s.done, keys = s.keys, mode = s.mode, seed = s.run.seed, result = s.result }
end

return M
