-- One exercise run: a sandbox directory, a tab of its own, a key counter and the goal check.
local M = {}

---@class gab.dojo.Session
---@field ex gab.dojo.Exercise
---@field dir string
---@field tab integer
---@field keys integer
---@field start integer
---@field first? integer
---@field hints integer
---@field helped boolean
---@field watching boolean
---@field done boolean
---@field result? { stars: integer, keys: integer, time: number, helped: boolean }

---@type gab.dojo.Session?
M.current = nil

local ns = vim.api.nvim_create_namespace("gab_dojo_keys")
local group = vim.api.nvim_create_augroup("gab_dojo", { clear = true })
local timer ---@type uv.uv_timer_t?
local runs = 0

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
  local out = vim.system({ "git", "-C", dir, ... }, { text = true }):wait()
  assert(out.code == 0, out.stderr)
end

-- What the check functions of the exercises get.
local function context(s)
  local ctx = { dir = s.dir }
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
    local buf = vim.fn.bufnr(ctx.path(rel or s.ex.file))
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
  return ctx
end
M.context = context

local function target_lines(s, ctx)
  local target = s.ex.target
  if type(target) == "function" then
    target = target(ctx)
  end
  return vim.split(target:gsub("\n$", ""), "\n", { plain = true })
end

local function passed(s)
  if vim.api.nvim_get_current_tabpage() ~= s.tab or vim.fn.mode() ~= "n" then
    return false
  end
  local ctx = context(s)
  if s.ex.target then
    return vim.deep_equal(ctx.lines(), target_lines(s, ctx))
  end
  local ok, result = pcall(s.ex.check, ctx)
  return ok and result == true
end

local function stars(s)
  if s.helped then
    return 0
  end
  local par = s.ex.par
  return s.keys <= par and 3 or s.keys <= par * 2 and 2 or 1
end

local function stop_watchers()
  vim.api.nvim_clear_autocmds({ group = group })
  vim.on_key(nil, ns)
  if timer then
    timer:stop()
    timer:close()
    timer = nil
  end
end

local function finish(s)
  s.done = true
  stop_watchers()
  local time = (vim.uv.now() - s.start) / 1000
  s.result = { stars = stars(s), keys = s.keys, time = time, helped = s.helped }
  if not s.watching then
    require("gab.dojo.progress").record(s.ex.id, s.result)
  end
  require("gab.dojo.ui").panel(s)
  require("gab.dojo.ui").result(s)
end

function M.check()
  local s = M.current
  if s and not s.done and passed(s) then
    finish(s)
  end
end

---@param ex gab.dojo.Exercise
function M.start(ex)
  M.stop()
  -- A new directory for each run: M.stop() deletes the last one later.
  runs = runs + 1
  local dir = ("%s/%s-%d"):format(M.root, ex.id:gsub("%.", "-"), runs)
  vim.fn.delete(dir, "rf")
  vim.fn.mkdir(dir, "p")
  dir = vim.uv.fs_realpath(dir) or dir
  for rel, content in pairs(ex.files or {}) do
    write(dir .. "/" .. rel, content)
  end
  if ex.git then
    git(dir, "init", "--quiet")
    git(dir, "add", "--all")
    git(
      dir,
      "-c",
      "user.name=Dojo",
      "-c",
      "user.email=dojo@localhost",
      "-c",
      "commit.gpgsign=false",
      "commit",
      "--quiet",
      "--message",
      "start"
    )
  end

  vim.cmd.tabnew()
  local tab = vim.api.nvim_get_current_tabpage()
  local empty = vim.api.nvim_get_current_buf()
  vim.cmd.tcd(vim.fn.fnameescape(dir))
  for _, rel in ipairs(ex.open or { ex.file }) do
    vim.cmd.edit(vim.fn.fnameescape(dir .. "/" .. rel))
  end
  local scratch = vim.api.nvim_get_current_buf()
  if ex.cursor then
    vim.api.nvim_win_set_cursor(0, ex.cursor)
  end

  ---@type gab.dojo.Session
  local s = {
    ex = ex,
    dir = dir,
    tab = tab,
    keys = 0,
    start = vim.uv.now(),
    hints = 0,
    helped = false,
    watching = false,
    done = false,
  }
  M.current = s
  if ex.setup then
    ex.setup(context(s))
  end
  -- :edit reuses the empty buffer of the new tab, so it can be one of the files.
  if empty ~= scratch and vim.api.nvim_buf_is_valid(empty) and vim.api.nvim_buf_get_name(empty) == "" then
    pcall(vim.api.nvim_buf_delete, empty, {})
  end

  vim.on_key(function(_, typed)
    if typed ~= "" and M.current == s and not s.done and vim.api.nvim_get_current_tabpage() == s.tab then
      s.keys = s.keys + 1
      s.first = s.first or vim.uv.now()
    end
  end, ns)
  vim.api.nvim_create_autocmd({
    "TextChanged",
    "TextChangedI",
    "CursorMoved",
    "BufEnter",
    "WinNew",
    "WinClosed",
    "ModeChanged",
    "BufWritePost",
    "QuickFixCmdPost",
  }, { group = group, callback = vim.schedule_wrap(M.check) })
  vim.api.nvim_create_autocmd("TabClosed", {
    group = group,
    callback = vim.schedule_wrap(function()
      if M.current == s and not vim.api.nvim_tabpage_is_valid(s.tab) then
        M.stop()
      end
    end),
  })
  -- Some goals change without an event, like a file that the explorer creates.
  timer = assert(vim.uv.new_timer())
  local tick = 0
  timer:start(
    200,
    200,
    vim.schedule_wrap(function()
      if M.current ~= s or s.done then
        return
      end
      M.check()
      tick = tick + 1
      if tick % 5 == 0 and not s.done then
        require("gab.dojo.ui").panel(s)
      end
    end)
  )
  require("gab.dojo.ui").panel(s)
  vim.schedule(M.check)
  return s
end

function M.hint()
  local s = M.current
  if not s or s.done or s.ex.challenge then
    return nil
  end
  s.hints = math.min(s.hints + 1, #(s.ex.hints or {}))
  s.helped = s.hints > 0
  require("gab.dojo.ui").panel(s)
  return s.ex.hints and s.ex.hints[s.hints]
end

-- Starts the exercise again and types the solution slowly.
function M.watch(delay)
  local s = M.current
  if not s then
    return
  end
  s = M.start(s.ex)
  s.watching = true
  s.helped = true
  require("gab.dojo.ui").panel(s)
  require("gab.dojo.play").play(s.ex.solution, {
    delay = delay or 150,
    active = function()
      return M.current == s
    end,
  })
end

function M.stop()
  local s = M.current
  M.current = nil
  stop_watchers()
  require("gab.dojo.ui").close()
  if not s then
    return
  end
  for _, picker in ipairs(_G.Snacks and Snacks.picker.get() or {}) do
    picker:close()
  end
  if vim.api.nvim_tabpage_is_valid(s.tab) then
    if #vim.api.nvim_list_tabpages() == 1 then
      vim.cmd.tabnew()
    end
    -- :tabclose! still fails on a changed buffer that cannot be hidden, like a picker prompt.
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(s.tab)) do
      pcall(vim.api.nvim_win_close, win, true)
    end
  end
  -- The next exercise deletes the sandbox, and a server with its root there would stay behind.
  for _, client in ipairs(vim.lsp.get_clients()) do
    if client.root_dir and vim.startswith(client.root_dir, s.dir) then
      client:stop()
    end
  end
  -- Neovim fails on an LSP response for a deleted buffer, so give the pending requests time.
  vim.defer_fn(function()
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.startswith(vim.api.nvim_buf_get_name(buf), s.dir .. "/") and vim.fn.bufwinid(buf) == -1 then
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
      end
    end
    vim.fn.delete(s.dir, "rf")
  end, 3000)
end

return M
