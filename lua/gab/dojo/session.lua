-- One exercise run: a sandbox directory, a tab of its own, a key counter and the goal check.
local M = {}

local util = require("gab.dojo.util")

local function ui()
  return require("gab.dojo.ui")
end

---@alias gab.dojo.Mode "practice"|"exam"|"daily"|"drill"|"ghost"|"watch"|"lab"

---@class gab.dojo.Run the exercise with the text of one seed
---@field seed? integer
---@field goal string
---@field file? string
---@field files table<string, string>
---@field open string[]
---@field cursor? integer[]
---@field target? string|fun(ctx: table): string
---@field check? fun(ctx: table): boolean
---@field setup? fun(ctx: table)
---@field after? fun(ctx: table)
---@field solution gab.dojo.Step[]
---@field par integer

---@class gab.dojo.Session
---@field ex gab.dojo.Exercise
---@field run gab.dojo.Run
---@field mode gab.dojo.Mode
---@field series? gab.dojo.Series
---@field dir string
---@field tab integer
---@field keys integer
---@field start integer
---@field first? integer
---@field hints integer
---@field helped boolean
---@field watching boolean
---@field done boolean
---@field typed string[]
---@field cwd string the global directory before the exercise
---@field fed string[] keys that a plugin typed, still to come: they are not keys of the user
---@field shown string[] the keys that "watch" typed so far
---@field coach gab.dojo.Coach
---@field timeline gab.dojo.Ghost
---@field ghost? gab.dojo.Ghost the best run, in a ghost race
---@field result? gab.dojo.Result
---@field improved? { first: boolean, best: boolean }
---@field cmdline? { from: integer, to?: integer } the keys of the last command line

---@type gab.dojo.Session?
M.current = nil

local ns = vim.api.nvim_create_namespace("gab_dojo_keys")
local ghost_ns = vim.api.nvim_create_namespace("gab_dojo_ghost")
local group = vim.api.nvim_create_augroup("gab_dojo", { clear = true })
-- Not in group: the result of a done exercise stops the watchers, and closing its tab must still stop it.
local tab_group = vim.api.nvim_create_augroup("gab_dojo_tab", { clear = true })
local timer ---@type uv.uv_timer_t?
local runs = 0
local getchar = { getchar = vim.fn.getchar, getcharstr = vim.fn.getcharstr }
local nvim_input = vim.api.nvim_input
local nvim_feedkeys = vim.api.nvim_feedkeys
M.feedkeys = nvim_feedkeys
local max_events = 600

-- In the temporary directory of this Neovim: outside every project, so no LSP server takes it into its
-- workspace, and Neovim deletes it on exit.
M.root = vim.fn.fnamemodify(vim.fn.tempname(), ":h") .. "/dojo"

local function write(file, content)
  vim.fn.mkdir(vim.fn.fnamemodify(file, ":h"), "p")
  local f = assert(io.open(file, "w"))
  f:write(content)
  f:close()
end

local function git(dir, ...)
  local out = vim
    .system({
      "git",
      "-C",
      dir,
      "-c",
      "user.name=Dojo",
      "-c",
      "user.email=dojo@localhost",
      "-c",
      "commit.gpgsign=false",
      "-c",
      "init.defaultBranch=main",
      ...,
    }, { text = true })
    :wait()
  assert(out.code == 0, out.stderr)
  return out.stdout
end

local function key_text(tokens)
  return table.concat(tokens, " ")
end

local function hint_tokens(hint)
  local out = {}
  for _, word in ipairs(vim.split(hint, " ", { trimempty = true })) do
    vim.list_extend(out, util.tokens(word))
  end
  return out
end

-- A hint that lists the keys of the solution must follow the solution of the varied text.
local function vary_hints(ex, solution)
  local keys = key_text(vim.tbl_filter(function(k)
    return k ~= "…"
  end, util.solution_tokens(ex.solution)))
  local new = vim.tbl_filter(function(k)
    return k ~= "…"
  end, util.solution_tokens(solution))
  return vim.tbl_map(function(hint)
    return key_text(hint_tokens(hint)) == keys and key_text(new) or hint
  end, ex.hints or {})
end

---@param ex gab.dojo.Exercise
---@param seed? integer 0 or nil: the text of the chapter
---@return gab.dojo.Run
function M.resolve(ex, seed)
  local run = { seed = seed }
  for _, key in ipairs({
    "goal",
    "text",
    "file",
    "files",
    "open",
    "cursor",
    "target",
    "check",
    "setup",
    "after",
    "solution",
    "par",
    "hints",
    "uses",
  }) do
    run[key] = ex[key]
  end
  local varied = seed and seed > 0 and ex.vary and ex.vary(util.rng(seed)) or {}
  for key, value in pairs(varied) do
    run[key] = value
  end
  if varied.solution and not varied.hints then
    run.hints = vary_hints(ex, run.solution)
  end
  run.file = run.file or (run.text and "practice.txt")
  run.files = vim.deepcopy(run.files or {})
  if run.text then
    run.files[run.file] = run.text
    run.text = nil
  end
  run.open = run.open or { run.file }
  run.solution = run.solution or {}
  return run
end

-- The exercises push quickfix lists, and a push frees the lists after the current one.
local function qf_save()
  local lists = {}
  for nr = 1, vim.fn.getqflist({ nr = "$" }).nr do
    lists[nr] = vim.fn.getqflist({ nr = nr, all = 1 })
  end
  return { lists = lists, nr = vim.fn.getqflist({ nr = 0 }).nr }
end

local function qf_restore(saved)
  local same = vim.fn.getqflist({ nr = "$" }).nr == #saved.lists
  for nr, list in ipairs(saved.lists) do
    same = same and vim.fn.getqflist({ nr = nr, id = 0 }).id == list.id
  end
  if not same then
    vim.fn.setqflist({}, "f")
    for _, list in ipairs(saved.lists) do
      vim.fn.setqflist({}, " ", {
        items = list.items,
        title = list.title,
        context = list.context,
        idx = list.idx,
        efm = list.efm,
        quickfixtextfunc = list.quickfixtextfunc,
      })
    end
  end
  if saved.nr > 0 and vim.fn.getqflist({ nr = 0 }).nr ~= saved.nr then
    vim.cmd(("silent %dchistory"):format(saved.nr))
  end
end

-- The registers are global: the exercises yank, delete, search and record macros.
local registers = vim.split("0123456789abcdefghijklmnopqrstuvwxyz-/", "")

local function save_registers()
  local saved = { hlsearch = vim.v.hlsearch, searchforward = vim.v.searchforward, regs = {} }
  local names = vim.list_extend({ '"' }, registers)
  -- With clipboard=unnamed(plus) a yank goes to the system clipboard too.
  if vim.o.clipboard ~= "" and vim.fn.has("clipboard") == 1 then
    vim.list_extend(names, { "+", "*" })
  end
  for _, name in ipairs(names) do
    saved.regs[name] = vim.fn.getreginfo(name)
  end
  return saved
end

---@param yanked table<string, true> the clipboard registers that a yank of the exercise changed
local function restore_registers(saved, yanked)
  for name, info in pairs(saved.regs) do
    -- The clipboard can get a new text from another program: only a yank of the exercise goes back.
    local clipboard = name == "+" or name == "*"
    if name ~= '"' and (not clipboard or yanked[name]) and not vim.deep_equal(vim.fn.getreginfo(name), info) then
      vim.fn.setreg(name, info)
    end
  end
  vim.fn.setreg('"', saved.regs['"'])
  vim.v.hlsearch = saved.hlsearch
  vim.v.searchforward = saved.searchforward
end

-- The commands and searches of the exercise would come back with <Up> in the work of the user, and the
-- entries of the user would change the results of the history pickers in the exercise.
local histories = { "cmd", "search" }

---@return table<string, string[]> the entries of each history, oldest first
local function save_histories()
  local saved = {}
  for _, name in ipairs(histories) do
    saved[name] = {}
    for i = 1, vim.fn.histnr(name) do
      local entry = vim.fn.histget(name, i)
      if entry ~= "" then
        table.insert(saved[name], entry)
      end
    end
  end
  return saved
end

local function restore_histories(saved)
  for _, name in ipairs(histories) do
    vim.fn.histdel(name)
    for _, entry in ipairs(saved[name] or {}) do
      vim.fn.histadd(name, entry)
    end
  end
end

-- <leader>sR resumes the last picker: one of the exercise would open on the sandbox.
local function save_resume()
  local resume = package.loaded["snacks.picker.resume"]
  return resume and vim.tbl_extend("force", {}, resume.state) or {}
end

local function restore_resume(saved)
  local resume = package.loaded["snacks.picker.resume"]
  if resume then
    for source in pairs(resume.state) do
      resume.state[source] = saved[source]
    end
    for source, state in pairs(saved) do
      resume.state[source] = state
    end
  end
end

-- The buffers of the user would be in the buffer pickers and in H and L of the exercise, and <leader>bo
-- there would delete them.
---@return integer[] the buffers that were listed
local function hide_buffers()
  local hidden = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted then
      vim.bo[buf].buflisted = false
      table.insert(hidden, buf)
    end
  end
  return hidden
end

local function show_buffers(bufs)
  for _, buf in ipairs(bufs or {}) do
    if vim.api.nvim_buf_is_valid(buf) then
      vim.bo[buf].buflisted = true
    end
  end
end

local function save_user()
  return { registers = save_registers(), histories = save_histories(), qf = qf_save(), resume = save_resume() }
end

local function leave_exercise(s)
  s.inside = false
  s.exercise = { registers = save_registers(), histories = save_histories(), qf = qf_save(), resume = save_resume() }
  qf_restore(s.user.qf)
  restore_registers(s.user.registers, s.yanked)
  restore_histories(s.user.histories)
  restore_resume(s.user.resume)
  s.exercise.buffers = hide_buffers()
  show_buffers(s.user.buffers)
  s.yanked = {}
end

local function enter_exercise(s)
  s.inside = true
  s.user = save_user()
  qf_restore(s.exercise.qf)
  restore_registers(s.exercise.registers, {})
  restore_histories(s.exercise.histories)
  restore_resume(s.exercise.resume)
  s.user.buffers = hide_buffers()
  show_buffers(s.exercise.buffers)
end

-- The exercise tab, and the tabs opened from it: they get the directory of the sandbox from :tcd.
local function within(dir, path)
  return path == dir or vim.startswith(path, dir .. "/")
end

local function own_tab(s, tab)
  tab = tab or vim.api.nvim_get_current_tabpage()
  if tab == s.tab then
    return true
  end
  -- A tab opened from the exercise gets its directory. A :cd there changes the global one, which the tabs
  -- of the user follow.
  local nr = vim.api.nvim_tabpage_get_number(tab)
  return vim.fn.haslocaldir(-1, nr) == 1 and within(s.dir, vim.fn.getcwd(-1, nr))
end
M.own_tab = own_tab

-- The tabs of the exercise and the ones of the user each keep their own registers, histories,
-- quickfix lists and picker to resume.
local function sync_tab(s)
  local inside = own_tab(s)
  if inside and not s.inside then
    enter_exercise(s)
  elseif not inside and s.inside then
    leave_exercise(s)
  end
end

-- What the check and setup functions of the exercises get.
local function context(s)
  local ctx = { dir = s.dir, run = s.run, seed = s.run.seed }
  function ctx.path(rel)
    return s.dir .. "/" .. rel
  end
  function ctx.exists(rel)
    return vim.uv.fs_stat(ctx.path(rel)) ~= nil
  end
  function ctx.read(rel)
    local f = io.open(ctx.path(rel), "r")
    if not f then
      return nil
    end
    local content = f:read("*a")
    f:close()
    return content
  end
  function ctx.write(rel, content)
    write(ctx.path(rel), content)
  end
  ---@return string stdout
  function ctx.git(...)
    return git(s.dir, ...)
  end
  ---@return string? the current file, relative to the sandbox
  function ctx.current()
    local name = vim.api.nvim_buf_get_name(0)
    if vim.startswith(name, s.dir .. "/") then
      return name:sub(#s.dir + 2)
    end
  end
  ---@return integer[] the normal windows of the exercise tab
  function ctx.wins()
    return vim.tbl_filter(function(win)
      return vim.api.nvim_win_get_config(win).relative == ""
    end, vim.api.nvim_tabpage_list_wins(s.tab))
  end
  function ctx.lines(rel)
    local buf = vim.fn.bufnr(ctx.path(rel or s.run.file))
    if buf == -1 or not vim.api.nvim_buf_is_loaded(buf) then
      return nil
    end
    return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  end
  function ctx.line()
    return vim.api.nvim_get_current_line()
  end
  function ctx.cursor()
    return vim.api.nvim_win_get_cursor(0)
  end
  ---@return integer[] the tabs opened from the exercise tab
  function ctx.tabs()
    return vim.tbl_filter(function(tab)
      return tab ~= s.tab and own_tab(s, tab)
    end, vim.api.nvim_list_tabpages())
  end
  -- Undoes a change of the exercise outside its tab, when the exercise stops.
  function ctx.on_stop(fn)
    table.insert(s.cleanup, fn)
  end
  -- The quickfix list can hold the lists of the user too.
  ---@return table[] the entries of the current quickfix list in the sandbox
  function ctx.quickfix()
    return vim.tbl_filter(function(item)
      return item.bufnr > 0 and vim.startswith(vim.api.nvim_buf_get_name(item.bufnr), s.dir .. "/")
    end, vim.fn.getqflist())
  end
  return ctx
end
M.context = context

local function target_lines(s, ctx)
  local target = s.run.target
  if type(target) == "function" then
    target = target(ctx)
  end
  return vim.split(target:gsub("\n$", ""), "\n", { plain = true })
end

-- The Snacks explorer follows every DirChanged, also the ones of other tabs: the dojo changes the
-- directory of its tabs without the event.
local function chdir(cmd, dir)
  vim.cmd({ cmd = cmd, args = { vim.fn.fnameescape(dir) }, mods = { noautocmd = true } })
end

-- A new tab gets the directory of the tab it opens from: :cd gives it the global one again.
function M.drop_tab_dir()
  chdir("cd", vim.fn.getcwd(-1, -1))
  -- The tab was a tab of the exercise when it got its TabEnter.
  if M.current then
    sync_tab(M.current)
  end
end

local function passed(s)
  if s.ex.lesson or s.ex.lab then
    return false
  end
  -- Plain normal mode: not after an operator, and not while a plugin waits for a key.
  local mode = vim.api.nvim_get_mode()
  if vim.api.nvim_get_current_tabpage() ~= s.tab or mode.mode ~= "n" or mode.blocking then
    return false
  end
  -- The cursor of a window of the dojo, like the dashboard, is not the cursor of the exercise.
  if ui().owns(vim.api.nvim_get_current_win()) then
    return false
  end
  local ctx = context(s)
  if s.run.target then
    return vim.deep_equal(ctx.lines(), target_lines(s, ctx))
  end
  local ok, result = pcall(s.run.check, ctx)
  return ok and result == true
end

local function contains(list, seq)
  for i = 1, #list - #seq + 1 do
    if vim.deep_equal(vim.list_slice(list, i, i + #seq - 1), seq) then
      return true
    end
  end
  return false
end

-- The first key of `uses` that the run did not type: the goal can have other ways.
---@return string?
function M.unused(s)
  for _, entry in ipairs(s.run.uses or {}) do
    local choices = type(entry) == "table" and entry or { entry }
    local used = vim.iter(choices):any(function(choice)
      return contains(s.typed, util.tokens(choice))
    end)
    if not used then
      return choices[1]
    end
  end
end

local function stars(s)
  if s.helped then
    return 0
  end
  local par = s.run.par
  local n = s.keys <= par and 3 or s.keys <= par * 2 and 2 or 1
  -- Each hint takes a star: the last one shows the keys.
  n = math.min(n, math.max(1, 3 - s.hints))
  return M.unused(s) and math.min(n, 1) or n
end

local function stop_watchers()
  vim.api.nvim_clear_autocmds({ group = group })
  vim.on_key(nil, ns)
  for name, fn in pairs(getchar) do
    vim.fn[name] = fn
  end
  vim.api.nvim_input = nvim_input
  vim.api.nvim_feedkeys = nvim_feedkeys
  if timer then
    timer:stop()
    timer:close()
    timer = nil
  end
end

local function elapsed(s)
  return vim.uv.now() - s.start
end

local function finish(s)
  s.done = true
  stop_watchers()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    vim.api.nvim_buf_clear_namespace(buf, ghost_ns, 0, -1)
  end
  local time = elapsed(s) / 1000
  s.result = {
    stars = s.ex.lesson and 0 or stars(s),
    keys = s.keys,
    par = s.run.par,
    time = time,
    helped = s.helped,
    mode = s.mode,
    seed = s.run.seed,
    lesson = s.ex.lesson,
    limit = require("gab.dojo.series").item_time(s.ex, s.run.par),
  }
  if not s.watching then
    s.timeline.time, s.timeline.keys, s.timeline.seed = time, s.keys, s.run.seed
    local ghost = not s.helped and not s.ex.lesson and s.timeline or nil
    s.improved = require("gab.dojo.progress").record(s.ex.id, s.result, ghost)
  end
  -- A watch run types the solution: it does not replace the result of the item.
  if s.series and not s.watching then
    s.series.results[s.series.i] = s.result
    if s.series.i == #s.series.items then
      require("gab.dojo.series").last_done(s.series)
    end
  end
  ui().panel(s)
  ui().result(s)
end

function M.check()
  local s = M.current
  if s and not s.done and passed(s) then
    finish(s)
  end
end

-- A lesson has no check: the user ends it.
function M.complete()
  local s = M.current
  if s and not s.done and s.ex.lesson then
    finish(s)
  end
end

local function add_event(s, event)
  local events = s.timeline.events
  if #events < max_events then
    events[#events + 1] = event
  end
end

local function on_cursor(s)
  if s.done or s.watching or vim.api.nvim_get_current_tabpage() ~= s.tab then
    return
  end
  local name = vim.api.nvim_buf_get_name(0)
  if not vim.startswith(name, s.dir .. "/") then
    return
  end
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local last = s.timeline.events[#s.timeline.events]
  local file = name:sub(#s.dir + 2)
  if last and last.row == row and last.col == col and last.file == file then
    return
  end
  add_event(s, { t = elapsed(s), k = s.keys, row = row, col = col, file = file })
end

-- Shows where the ghost was at this time of its run: its key count, and its cursor in the same file.
local function show_ghost(s)
  local g = s.ghost
  if not g then
    return
  end
  local t = elapsed(s)
  local at
  for _, event in ipairs(g.events) do
    if event.t > t then
      break
    end
    if event.row then
      at = event
    end
    s.ghost_keys = event.k
  end
  s.ghost_done = t >= g.time * 1000
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    vim.api.nvim_buf_clear_namespace(buf, ghost_ns, 0, -1)
  end
  if not at or s.ghost_done or vim.api.nvim_get_current_tabpage() ~= s.tab then
    return
  end
  local buf = vim.fn.bufnr(s.dir .. "/" .. at.file)
  if buf == -1 or not vim.api.nvim_buf_is_loaded(buf) or at.row > vim.api.nvim_buf_line_count(buf) then
    return
  end
  local line = vim.api.nvim_buf_get_lines(buf, at.row - 1, at.row, false)[1]
  if at.col < #line then
    vim.api.nvim_buf_set_extmark(buf, ghost_ns, at.row - 1, at.col, {
      end_col = at.col + 1,
      hl_group = "DojoGhost",
      strict = false,
      priority = 300,
    })
  else
    vim.api.nvim_buf_set_extmark(buf, ghost_ns, at.row - 1, 0, {
      virt_text = { { " ", "DojoGhost" } },
      virt_text_pos = "eol",
    })
  end
end

---@class gab.dojo.StartOpts
---@field seed? integer
---@field mode? gab.dojo.Mode
---@field series? gab.dojo.Series

---@param ex gab.dojo.Exercise
---@param opts? gab.dojo.StartOpts
function M.start(ex, opts)
  opts = opts or {}
  M.stop()
  local run = M.resolve(ex, opts.seed)
  -- A new directory for each run: M.stop() deletes the last one later.
  runs = runs + 1
  local dir = ("%s/%s-%d"):format(M.root, ex.id:gsub("%.", "-"), runs)
  vim.fn.delete(dir, "rf")
  vim.fn.mkdir(dir, "p")
  dir = vim.uv.fs_realpath(dir) or dir
  for rel, content in pairs(run.files) do
    write(dir .. "/" .. rel, content)
  end
  if ex.git then
    git(dir, "init", "--quiet")
    -- The hooks of the user, from a template or a global path, can refuse a commit of the exercise.
    git(dir, "config", "core.hooksPath", "/dev/null")
    git(dir, "add", "--all")
    git(dir, "commit", "--quiet", "--message", "Start")
  end

  local mode = opts.mode or "practice"
  ---@type gab.dojo.Session
  local s = {
    ex = ex,
    run = run,
    mode = mode,
    series = opts.series,
    dir = dir,
    tab = -1,
    keys = 0,
    start = vim.uv.now(),
    hints = 0,
    paused = 0,
    helped = mode == "watch",
    watching = mode == "watch",
    done = false,
    typed = {},
    last = {},
    fed = {},
    shown = {},
    coach = require("gab.dojo.coach").new(),
    timeline = { time = 0, keys = 0, events = {} },
    user = save_user(),
    cwd = vim.fn.getcwd(-1, -1),
    inside = true,
    yanked = {},
    cleanup = {},
    terms = {},
  }
  if mode == "ghost" then
    s.ghost = require("gab.dojo.progress").ghost(ex.id)
  end
  -- The setup can change the files after the first commit, so git shows the change.
  if run.setup then
    run.setup(context(s))
  end

  -- Format on save would change the text of a goal: <leader>cf still formats.
  vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, {
    group = group,
    callback = function(ev)
      if within(dir, vim.api.nvim_buf_get_name(ev.buf)) then
        vim.b[ev.buf].autoformat = false
      end
    end,
  })
  -- After the setup: an error there must leave the state of the user as it is.
  restore_histories({})
  s.user.buffers = hide_buffers()
  -- A run starts in normal mode, whatever the last run left.
  vim.cmd.stopinsert()
  vim.cmd.tabnew()
  s.tab = vim.api.nvim_get_current_tabpage()
  local empty = vim.api.nvim_get_current_buf()
  chdir("tcd", dir)
  for _, rel in ipairs(run.open) do
    vim.cmd.edit(vim.fn.fnameescape(dir .. "/" .. rel))
  end
  local current = vim.api.nvim_get_current_buf()
  if run.cursor then
    vim.api.nvim_win_set_cursor(0, run.cursor)
  end
  M.current = s
  -- :edit reuses the empty buffer of the new tab, so it can be one of the files.
  if empty ~= current and vim.api.nvim_buf_is_valid(empty) and vim.api.nvim_buf_get_name(empty) == "" then
    pcall(vim.api.nvim_buf_delete, empty, {})
  end
  if run.after then
    run.after(context(s))
  end
  s.start = vim.uv.now()
  on_cursor(s)

  local coach = mode ~= "exam" and mode ~= "watch" and not ex.lab
  -- The arrows of a completion menu pick an item, and the ones of a prompt move in a picker.
  local function editing()
    local blink = package.loaded["blink.cmp"]
    local menu = vim.fn.pumvisible() == 1 or (blink and blink.is_menu_visible())
    return vim.bo.buftype == "" and not menu
  end
  local function count(tokens, mode)
    for _, token in ipairs(tokens) do
      -- A click counts once, and scrolling to read the text is no key.
      if token:find("Release>$") or token:find("Drag>$") or token:find("ScrollWheel") or token:find("MouseMove") then
        goto continue
      end
      if s.fed[1] == token then
        table.remove(s.fed, 1)
        goto continue
      end
      s.fed = {}
      s.keys = s.keys + 1
      s.first = s.first or vim.uv.now()
      if #s.typed < 300 then
        s.typed[#s.typed + 1] = token
      end
      -- s.typed stops at 300 keys: pause() needs the last keys of every run.
      table.insert(s.last, token)
      if #s.last > 64 then
        table.remove(s.last, 1)
      end
      if not s.watching then
        add_event(s, { t = elapsed(s), k = s.keys })
      end
      if coach and require("gab.dojo.coach").feed(s.coach, token, mode, editing()) then
        vim.schedule(function()
          ui().panel(s)
        end)
      end
      ::continue::
    end
  end
  local function counting()
    return M.current == s
      and not s.done
      and s.paused == 0
      and own_tab(s)
      and not ui().owns(vim.api.nvim_get_current_win())
  end
  vim.on_key(function(key, typed)
    if typed ~= "" and counting() then
      count(util.split(vim.fn.keytrans(typed)), vim.fn.mode())
    end
  end, ns)
  vim.api.nvim_create_autocmd({ "CmdlineEnter", "CmdlineLeave" }, {
    group = group,
    callback = function(ev)
      if vim.v.event.cmdtype ~= ":" or not counting() then
        return
      end
      if ev.event == "CmdlineEnter" then
        -- The key that opened the command line is already counted.
        s.cmdline = { from = s.keys - 1 }
      elseif s.cmdline then
        s.cmdline.to = s.keys
      end
    end,
  })
  -- A plugin can type keys, like the keymaps picker with nvim_input(). which-key reads the keys after a
  -- prefix or an operator itself, then types them again as typed keys.
  local function fed(keys)
    -- A timer of a plugin can call it, and counting() calls functions that a fast event cannot.
    if not vim.in_fast_event() and counting() then
      vim.list_extend(s.fed, util.split(vim.fn.keytrans(keys)))
    end
  end
  vim.api.nvim_input = function(keys)
    fed(vim.keycode(keys))
    return nvim_input(keys)
  end
  vim.api.nvim_feedkeys = function(keys, flags, escape_ks)
    if flags:find("t", 1, true) then
      fed(keys)
    end
    return nvim_feedkeys(keys, flags, escape_ks)
  end
  -- A plugin reads some keys with getchar(), like the char of a surround or a flash jump: on_key does not
  -- get them.
  for name, fn in pairs(getchar) do
    vim.fn[name] = function(...)
      local result = fn(...)
      -- getchar(1) only looks at the next key, and a macro gives the keys of its register.
      if (select("#", ...) == 0 or select(1, ...) ~= 1) and vim.fn.reg_executing() == "" then
        local chars = type(result) == "number" and (result > 0 and vim.fn.nr2char(result) or "") or result
        if type(chars) == "string" and chars ~= "" and counting() then
          count(util.split(vim.fn.keytrans(chars)), vim.fn.mode())
        end
      end
      return result
    end
  end
  vim.api.nvim_create_autocmd({
    "TextChanged",
    "TextChangedI",
    "BufEnter",
    "WinNew",
    "WinClosed",
    "ModeChanged",
    "BufWritePost",
    "QuickFixCmdPost",
  }, { group = group, callback = vim.schedule_wrap(M.check) })
  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
    group = group,
    callback = vim.schedule_wrap(function()
      if M.current == s then
        on_cursor(s)
        M.check()
      end
    end),
  })
  vim.api.nvim_create_autocmd({ "VimResized", "TabEnter" }, {
    group = group,
    callback = vim.schedule_wrap(function()
      if M.current == s then
        ui().panel(s)
      end
    end),
  })
  -- A closed terminal window keeps its job, like lazygit: stop() ends the ones of the exercise.
  vim.api.nvim_create_autocmd("TermOpen", {
    group = group,
    callback = function(ev)
      -- A terminal of nvim_open_term has no process: its plugin writes to it later, like neotest.
      if M.current == s and own_tab(s) and pcall(vim.fn.jobpid, vim.bo[ev.buf].channel) then
        s.terms[ev.buf] = true
      end
    end,
  })
  vim.api.nvim_create_autocmd("TextYankPost", {
    group = tab_group,
    callback = function()
      if not own_tab(s) then
        return
      end
      local name = vim.v.event.regname
      if name ~= "" then
        s.yanked[name] = true
        return
      end
      local clipboard = vim.opt.clipboard:get()
      s.yanked["+"] = vim.tbl_contains(clipboard, "unnamedplus") or s.yanked["+"]
      s.yanked["*"] = vim.tbl_contains(clipboard, "unnamed") or s.yanked["*"]
    end,
  })
  vim.api.nvim_create_autocmd("TabEnter", {
    group = tab_group,
    callback = function()
      if M.current == s then
        sync_tab(s)
      end
    end,
  })
  vim.api.nvim_create_autocmd("TabClosed", {
    group = tab_group,
    callback = vim.schedule_wrap(function()
      if M.current == s and not vim.api.nvim_tabpage_is_valid(s.tab) then
        require("gab.dojo").quit()
      end
    end),
  })
  -- Some goals change without an event, like a file that the explorer creates.
  timer = assert(vim.uv.new_timer())
  local tick = 0
  local every = s.ghost and 100 or 200
  timer:start(
    every,
    every,
    vim.schedule_wrap(function()
      if M.current ~= s or s.done then
        return
      end
      M.check()
      if s.done then
        return
      end
      show_ghost(s)
      tick = tick + 1
      if s.ghost or tick % (1000 / every) == 0 then
        ui().panel(s)
      end
    end)
  )
  ui().panel(s)
  vim.schedule(M.check)
  return s
end

local function take_back(s, n)
  -- The run is over: its timeline is the saved ghost.
  if s.done then
    return
  end
  if #s.typed == s.keys then
    for _ = 1, n do
      table.remove(s.typed)
    end
  end
  for _ = 1, n do
    table.remove(s.last)
  end
  s.keys = s.keys - n
  local events = s.timeline.events
  while #events > 0 and events[#events].k > s.keys do
    table.remove(events)
  end
end

-- The keys of the dojo itself, like its menu or a :Dojo command, are not keys of the exercise: takes
-- them back when they are the last keys typed.
---@param keys string
function M.uncount(keys)
  local s = M.current
  if not s then
    return
  end
  local tokens = util.tokens(keys)
  local n = #tokens
  if n <= #s.last and vim.deep_equal(vim.list_slice(s.last, #s.last - n + 1), tokens) then
    take_back(s, n)
  end
end

-- Takes back the keys of the command line that runs the current command, completion included.
function M.uncount_cmdline()
  local s = M.current
  local line = s and s.cmdline
  if line and line.to == s.keys then
    take_back(s, math.min(line.to - line.from, #s.last))
  end
end

-- Stops the count while a window of the dojo is open, and takes back the keys that opened it.
---@param keys? string
---@return fun() counts again
function M.pause(keys)
  local s = M.current
  if not s then
    return function() end
  end
  if keys then
    M.uncount(keys)
  end
  s.paused = s.paused + 1
  local done = false
  return function()
    if not done then
      done = true
      s.paused = s.paused - 1
    end
  end
end

function M.hint()
  local s = M.current
  if not s or s.done then
    return nil
  end
  if s.ex.challenge or s.mode == "exam" then
    return nil, "off"
  end
  local hints = s.run.hints or {}
  if #hints == 0 then
    return nil, "none"
  end
  if s.hints >= #hints then
    return nil, "used"
  end
  s.hints = s.hints + 1
  ui().panel(s)
  return hints[s.hints]
end

-- Starts the exercise again with the same text and types the solution slowly.
function M.watch(delay)
  local s = M.current
  if not s then
    return
  end
  if s.mode == "exam" or (s.ex.challenge and not s.done) then
    return vim.notify("No watching in exams and challenges.", vim.log.levels.INFO)
  end
  if s.ex.lab or s.ex.lesson then
    return vim.notify("This exercise has no solution to watch.", vim.log.levels.INFO)
  end
  s = M.start(s.ex, { seed = s.run.seed, mode = "watch", series = s.series })
  require("gab.dojo.play").play(s.run.solution, {
    delay = delay or 150,
    active = function()
      return M.current == s
    end,
    on_key = function(keys)
      vim.list_extend(s.shown, util.tokens(keys))
      ui().panel(s)
    end,
  })
end

-- The servers of the sandbox would stay behind when it is deleted: the ones with their root there, and
-- the ones without a root that only served its files.
local function stop_clients(dir)
  local clients = {}
  for _, client in ipairs(vim.lsp.get_clients()) do
    local own = client.root_dir and within(dir, client.root_dir)
    if not client.root_dir and next(client.attached_buffers) then
      own = true
      for buf in pairs(client.attached_buffers) do
        own = own and vim.startswith(vim.api.nvim_buf_get_name(buf), dir .. "/")
      end
    end
    if own then
      clients[#clients + 1] = client
    end
  end
  -- A request that is open when its buffer detaches fails, and gopls answers it with an error that
  -- Neovim shows. Closing the tab can send one, like for the inlay hints.
  vim.wait(500, function()
    return vim.iter(clients):all(function(client)
      return vim.iter(pairs(client.requests)):all(function(_, request)
        return request.type ~= "pending"
      end)
    end)
  end, 10)
  for _, client in ipairs(clients) do
    -- A request sent after the shutdown fails with "session is shut down", so detach first.
    for buf in pairs(client.attached_buffers) do
      pcall(vim.lsp.buf_detach_client, buf, client.id)
    end
    -- A busy server, like lua_ls on its first scan, answers the shutdown late: the sandbox goes anyway.
    client:stop(1000)
  end
end

---@param debug dap.Session
---@param dir string
function M.debugs(debug, dir)
  local config = debug.config or {}
  for _, path in ipairs({ config.program, config.cwd }) do
    if type(path) == "string" and (path == dir or vim.startswith(path, dir .. "/")) then
      return true
    end
  end
  return false
end

-- The debug sessions of the sandbox would keep their program running, and the next <leader>dc would
-- act on them. Closes them without a terminate request: delve then resets the connection, and nvim-dap
-- shows ECONNRESET as an error.
local function stop_debug(dir)
  if not package.loaded.dap then
    return
  end
  local dap = require("dap")
  local function own(debug)
    return M.debugs(debug, dir)
  end
  for _ = 1, 10 do
    local found = vim.tbl_filter(own, vim.tbl_values(dap.sessions()))[1]
    if not found then
      break
    end
    dap.set_session(found)
    dap.close()
  end
  local breakpoints = require("dap.breakpoints")
  for buf, list in pairs(breakpoints.get()) do
    if vim.startswith(vim.api.nvim_buf_get_name(buf), dir .. "/") then
      for _, bp in ipairs(list) do
        breakpoints.remove(buf, bp.line)
      end
    end
  end
end

function M.stop()
  local s = M.current
  M.current = nil
  stop_watchers()
  vim.api.nvim_clear_autocmds({ group = tab_group })
  ui().close()
  if not s then
    return
  end
  -- Closing a picker makes it the one to resume.
  local resume = save_resume()
  -- Insert mode stays on when its window closes.
  if own_tab(s) then
    vim.cmd.stopinsert()
  end
  -- Only the pickers of the exercise tabs: the user can keep the explorer open in a tab of their own.
  for _, picker in ipairs(_G.Snacks and Snacks.picker.get({ tab = false }) or {}) do
    local win = picker.layout and picker.layout.root and picker.layout.root.win
    if win and vim.api.nvim_win_is_valid(win) and own_tab(s, vim.api.nvim_win_get_tabpage(win)) then
      picker:close()
    end
  end
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    vim.api.nvim_buf_clear_namespace(buf, ghost_ns, 0, -1)
  end
  -- Before the new tab below: its buffer is one of the user.
  if s.inside then
    leave_exercise(s)
  else
    restore_resume(resume)
  end
  -- A file of the user opened in the exercise, like one of the config, stays in the list.
  for _, buf in ipairs(s.exercise and s.exercise.buffers or {}) do
    local name = vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_get_name(buf) or ""
    if name ~= "" and not within(s.dir, name) and vim.bo[buf].buftype == "" then
      vim.bo[buf].buflisted = true
    end
  end
  local tabs = vim.tbl_filter(function(tab)
    return own_tab(s, tab)
  end, vim.api.nvim_list_tabpages())
  if #tabs > 0 and #tabs == #vim.api.nvim_list_tabpages() then
    vim.cmd.tabnew()
    M.drop_tab_dir()
  end
  -- :tabclose! still fails on a changed buffer that cannot be hidden, like a picker prompt.
  for _, tab in ipairs(tabs) do
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
      pcall(vim.api.nvim_win_close, win, true)
    end
  end
  for buf in pairs(s.terms) do
    if vim.api.nvim_buf_is_valid(buf) then
      pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end
  end
  if within(s.dir, vim.fn.getcwd(-1, -1)) then
    vim.fn.chdir(s.cwd, "global")
  end
  for _, fn in ipairs(s.cleanup) do
    pcall(fn)
  end
  stop_debug(s.dir)
  stop_clients(s.dir)
  -- Neovim fails on an LSP response for a deleted buffer, so give the pending requests time.
  vim.defer_fn(function()
    -- A server can start after the stop: it finds its root with an asynchronous call.
    stop_clients(s.dir)
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      -- Only files: a plugin can name a buffer of its own in the sandbox, like the output panel of
      -- neotest, and write to it later.
      local file = vim.bo[buf].buftype == "" and vim.startswith(vim.api.nvim_buf_get_name(buf), s.dir .. "/")
      if file and vim.fn.bufwinid(buf) == -1 then
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
      end
    end
    vim.fn.delete(s.dir, "rf")
  end, 3000)
end

-- persistence.nvim saves the session when Neovim quits: it must not keep the sandbox, which is gone
-- at the next start.
local exit_group = vim.api.nvim_create_augroup("gab_dojo_exit", { clear = true })
vim.api.nvim_create_autocmd("User", {
  group = exit_group,
  pattern = "PersistenceSavePre",
  callback = function()
    require("gab.dojo").quit()
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.startswith(vim.api.nvim_buf_get_name(buf), M.root .. "/") then
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
      end
    end
  end,
})

-- ShaDa saves the registers and histories after this: they must be the ones of the user.
vim.api.nvim_create_autocmd("VimLeavePre", {
  group = exit_group,
  callback = function()
    local s = M.current
    if s and s.inside then
      leave_exercise(s)
    end
  end,
})

return M
