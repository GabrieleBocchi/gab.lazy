local h = require("tests.helpers")
local eq = MiniTest.expect.equality
local no_eq = MiniTest.expect.no_equality

local child = h.child()
local T = MiniTest.new_set({
  hooks = {
    pre_once = function()
      -- The progress of the tests goes to a directory of its own.
      local state = vim.env.XDG_STATE_HOME
      vim.env.XDG_STATE_HOME = vim.fn.tempname()
      child.setup()
      vim.env.XDG_STATE_HOME = state
    end,
    post_once = child.stop,
  },
})

local dojo = require("gab.dojo")

local function text()
  return table.concat(child.lua_get("vim.api.nvim_buf_get_lines(0, 0, -1, false)"), "\n")
end

-- The text of the goal panel.
local function panel()
  return child.lua_get([[(function()
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].filetype == "dojo" and not vim.api.nvim_win_get_config(win).focusable then
        return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
      end
    end
    return ""
  end)()]])
end

local function has(haystack, needle)
  no_eq(haystack:find(needle, 1, true), nil)
end

-- Plays the solution of the current exercise, with the keys of the given steps.
local function play(steps)
  child.lua(
    [[
    _G.dojo_play = nil
    require("gab.dojo.play").play(..., {
      done = function(ok, err) _G.dojo_play = { ok = ok, err = err } end,
    })
  ]],
    { steps }
  )
end

-- In the middle of a command the child waits for keys and refuses requests.
local function wait_done(timeout)
  local status
  vim.wait(timeout or 30000, function()
    if child.is_blocked() then
      return false
    end
    status = child.lua_get("require('gab.dojo').status()")
    return status == vim.NIL or status.done or child.lua_get("_G.dojo_play ~= nil and not _G.dojo_play.ok")
  end, 100)
  return status
end

local function solve_current(timeout)
  child.lua([[
    _G.dojo_play = nil
    local s = require("gab.dojo.session").current
    require("gab.dojo.play").play(s.run.solution, {
      done = function(ok, err) _G.dojo_play = { ok = ok, err = err } end,
    })
  ]])
  return wait_done(timeout)
end

local function reset()
  child.lua("require('gab.dojo').quit(); require('gab.dojo.progress').reset()")
  child.cmd("silent! only | silent! tabonly")
end

T["the dojo loads only on its first use"] = function()
  eq(child.lua_get("package.loaded['gab.dojo'] == nil"), true)
  eq(child.fn.exists(":Dojo"), 2)
  eq(child.lua_get("vim.fn.maparg('<leader>h', 'n', false, true).desc"), "Dojo")
  -- The start screen shows the reviews without the dojo.
  child.lua([[require("gab.dojo.progress").record("basics.insert", { stars = 1, keys = 9, par = 7, time = 9 })]])
  child.lua([[require("gab.dojo.progress").load().exercises["basics.insert"].due = 0]])
  local desc = child.lua_get([[(function()
    for _, key in ipairs(Snacks.config.dashboard.preset.keys) do
      local item = type(key) == "function" and key() or key
      if item.key == "d" then
        return item.desc
      end
    end
  end)()]])
  has(desc, "1 to review")
  eq(child.lua_get("package.loaded['gab.dojo'] == nil"), true)
end

T["the dashboard lists every chapter and opens the one of the next exercise"] = function()
  reset()
  child.cmd("Dojo")
  local lines = text()
  for _, ch in ipairs(dojo.chapters()) do
    has(lines, ch.title .. " · " .. ch.about)
  end
  for _, ex in ipairs(dojo.chapters()[1].exercises) do
    has(lines, ex.title)
  end
  has(lines, "White belt")
  child.type_keys("q")
  no_eq(child.lua_get("vim.bo.filetype"), "dojo")
  -- With every exercise of the first chapter done, the next chapter is the open one.
  child.lua([[
    for _, ex in ipairs(require("gab.dojo").chapters()[1].exercises) do
      require("gab.dojo.progress").record(ex.id, { stars = 3, keys = ex.par, par = ex.par, time = 1 })
    end
  ]])
  child.cmd("Dojo")
  local first = dojo.chapters()[1].exercises
  local second = dojo.chapters()[2].exercises
  eq(text():find(first[#first].title, 1, true), nil)
  has(text(), second[#second].title)
  -- <Tab> closes the chapter under the cursor, and opens it again.
  child.type_keys("<Tab>")
  eq(text():find(second[#second].title, 1, true), nil)
  child.type_keys("<Tab>")
  has(text(), second[#second].title)
  child.type_keys("q")
end

T["the keys of the config that the exercises need exist"] = function()
  local missing = {}
  for _, id in ipairs(dojo.ids()) do
    for _, spec in ipairs(dojo.get(id).maps or {}) do
      local mode, lhs = spec:match("^(%a):(.+)$")
      mode, lhs = mode or "n", lhs or spec
      if child.fn.maparg(lhs, mode) == "" then
        missing[#missing + 1] = id .. ": " .. mode .. " " .. lhs
      end
    end
  end
  eq(missing, {})
end

T["every help tag of the exercises exists"] = function()
  local missing = {}
  for _, id in ipairs(dojo.ids()) do
    local tag = dojo.get(id).help
    if tag and not child.lua_get("require('gab.dojo').find_help(...)", { tag }) then
      missing[#missing + 1] = id .. ": " .. tag
    end
  end
  eq(missing, {})
end

T["every <leader> key of the config has an exercise or a reason to skip it"] = function()
  -- Some plugins add keys when they load, like gitsigns: load them all, in a Neovim of its own.
  local all = h.child()
  all.setup()
  all.lua([[require("lazy").load({ plugins = vim.tbl_keys(require("lazy.core.config").plugins) })]])
  -- LazyVim maps the LSP keys in the buffer when a server attaches.
  all.cmd("edit " .. h.fixtures .. "/lua/init.lua")
  eq(h.wait(all, "#vim.lsp.get_clients({ bufnr = 0, name = 'lua_ls' }) > 0", 30000), true)
  local missing = all.lua_get("require('gab.dojo.coverage').missing()")
  all.stop()
  eq(missing, {})
end

T["a solved exercise saves the result and Enter opens the next one"] = function()
  reset()
  child.lua("require('gab.dojo').start('basics.insert')")
  child.type_keys("e", "a", ",", "<Esc>", "A", "!", "<Esc>")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  eq(child.lua_get("require('gab.dojo.progress').get('basics.insert').stars"), 3)
  has(text(), "You   e a , <Esc> A ! <Esc>")
  child.type_keys("<CR>")
  eq(h.wait(child, "require('gab.dojo').status().id == 'basics.open-line'"), true)
  eq(child.lua_get("require('gab.dojo').available(require('gab.dojo').get('basics.line-ends'))"), false)
  child.lua("require('gab.dojo').quit()")
end

T["keys that which-key takes count once"] = function()
  child.lua("require('gab.dojo').start('basics.insert')")
  -- No register: which-key shows the registers, and the clipboard fails in the tests.
  local keys =
    { "m", "a", "'", "a", "z", "z", "2", "z", "t", "g", "s", "a", "i", "w", '"', "c", "i", "w", "x", "<Esc>" }
  child.type_keys(unpack(keys))
  h.wait(child, ("#require('gab.dojo.session').current.typed >= %d"):format(#keys), 3000)
  eq(child.lua_get("require('gab.dojo.session').current.typed"), keys)
  eq(child.lua_get("require('gab.dojo').status().keys"), #keys)
  child.lua("require('gab.dojo').quit()")
end

T["keys that plugins read or type again count once"] = function()
  child.lua("require('gab.dojo').start('basics.insert')")
  -- After an operator and in Visual mode which-key reads the keys, and flash reads the char of f and t.
  local keys = { "y", "y", "y", "w", "y", "t", "o", "2", "y", "e", "y", "i", "w", "d", "<Esc>", "<Esc>" }
  vim.list_extend(
    keys,
    { "g", "<Esc>", "<Esc>", "v", "e", "2", "g", "U", "u", "q", "a", "0", "f", "o", "q", "2", "@", "a" }
  )
  vim.list_extend(keys, { "i", "è", "<Esc>" })
  child.type_keys(unpack(keys))
  h.wait(child, ("#require('gab.dojo.session').current.typed >= %d"):format(#keys), 3000)
  eq(child.lua_get("require('gab.dojo.session').current.typed"), keys)
  child.lua("require('gab.dojo').quit()")
end

T["a run without the key of the exercise gets one star"] = function()
  child.lua("require('gab.dojo').start('basics.join')")
  child.lua("require('gab.dojo.session').current.run.uses = { 'J' }")
  child.type_keys("~", "A", " ", "<Del>", "<Esc>")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  eq(child.lua_get("require('gab.dojo').status().result.stars"), 1)
  has(text(), "The exercise is about J: without it, one star at most.")
  child.lua("require('gab.dojo').quit()")
end

T["a hint takes a star"] = function()
  child.lua("require('gab.dojo').start('basics.join')")
  child.lua("require('gab.dojo').hint()")
  child.type_keys("~", "J")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  eq(child.lua_get("require('gab.dojo').status().result.stars"), 2)
  has(text(), "With a hint: ★★ at most")
  child.lua("require('gab.dojo').quit()")
end

T["the key hint follows the text of the run"] = function()
  local seed = child.lua_get([[(function()
    local ex = require("gab.dojo").get("basics.lines")
    for seed = 1, 50 do
      if require("gab.dojo.session").resolve(ex, seed).solution[1] ~= ex.solution[1] then
        return seed
      end
    end
  end)()]])
  child.lua("require('gab.dojo').start('basics.lines', { seed = ... })", { seed })
  child.lua("require('gab.dojo').hint()")
  child.lua("require('gab.dojo').hint()")
  local run = "require('gab.dojo.session').current.run"
  has(
    panel(),
    "Hint: " .. child.lua_get(("table.concat(require('gab.dojo.util').solution_tokens(%s.solution), ' ')"):format(run))
  )
  child.lua("require('gab.dojo').quit()")
end

-- The keys that the result marks as extra or missing.
local marked = [[(function()
  local out = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true })) do
    local hl = m[4].hl_group
    if hl == "DojoExtra" or hl == "DojoMissing" then
      local line = vim.api.nvim_buf_get_lines(0, m[2], m[2] + 1, false)[1]
      table.insert(out, line:sub(m[3] + 1, m[4].end_col))
    end
  end
  return out
end)()]]

T["the result shows the extra keys next to the solution"] = function()
  child.lua("require('gab.dojo').start('basics.join')")
  child.type_keys("l", "h", "~", "J")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  has(text(), "You   l h ~ J")
  has(text(), "Par   ~ J")
  eq(child.lua_get(marked), { "l", "h" })
  child.lua("require('gab.dojo').quit()")
end

T["a run at par marks no key, also with other keys than the solution"] = function()
  child.lua("require('gab.dojo').start('basics.lines')")
  child.type_keys("j", "d", "2", "j")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  has(text(), "You   j d 2 j")
  has(text(), "Par   j 3 d d")
  eq(child.lua_get(marked), {})
  child.lua("require('gab.dojo').quit()")
end

T["the coach has a tip for a key that repeats"] = function()
  child.lua("require('gab.dojo').start('basics.lines')")
  child.type_keys("j", "j", "j", "j")
  has(panel(), "Tip: Use a count")
  child.lua("require('gab.dojo').quit()")
end

T["watch types the solution and shows its keys"] = function()
  local runs = "(require('gab.dojo.progress').get('basics.join') or {}).runs"
  local before = child.lua_get(runs)
  child.lua("require('gab.dojo').start('basics.join')")
  child.lua("require('gab.dojo.session').watch(20)")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  has(panel(), "Watching: ~ J")
  eq(child.lua_get(runs), before)
  child.lua("require('gab.dojo').quit()")
end

T["a ghost race replays the best run"] = function()
  reset()
  child.lua("require('gab.dojo').start('basics.join')")
  child.type_keys("~", "J")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  child.type_keys("G")
  eq(h.wait(child, "require('gab.dojo').status().mode == 'ghost'"), true)
  has(panel(), "ghost race")
  has(panel(), "Ghost")
  child.type_keys("~", "J")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  has(text(), "ghost")
  child.lua("require('gab.dojo').quit()")
end

T["an exam of the chapter gives the belt"] = function()
  reset()
  -- The same text every time, so the run does not depend on chance.
  child.lua("require('gab.dojo.series').seed = function() return 1 end")
  child.lua([[
    local dojo = require("gab.dojo")
    for _, ex in ipairs(dojo.chapters()[1].exercises) do
      require("gab.dojo.progress").record(ex.id, { stars = 3, keys = ex.par, par = ex.par, time = 1, helped = false })
    end
  ]])
  eq(child.lua_get("require('gab.dojo').belt()"), 1)
  child.cmd("Dojo exam basics")
  for i = 1, dojo.exam_size do
    eq(h.wait(child, "require('gab.dojo').status() and require('gab.dojo').status().mode == 'exam'"), true)
    if i == 1 then
      child.cmd("Dojo watch")
      eq(child.lua_get("require('gab.dojo').status().mode"), "exam")
    end
    local status = solve_current()
    eq(status.done, true)
    eq(status.result.stars, 3)
    child.type_keys("<CR>")
    if i < dojo.exam_size then
      eq(h.wait(child, ("require('gab.dojo.series').current.i == %d"):format(i + 1)), true)
    end
  end
  eq(h.wait(child, "require('gab.dojo.progress').exam('basics') ~= nil"), true)
  eq(child.lua_get("require('gab.dojo.progress').exam('basics').passed"), true)
  has(text(), "Exam passed!")
  has(text(), "New record: ")
  has(text(), "Yellow belt")
  eq(child.lua_get("require('gab.dojo').belt()"), 2)
  child.type_keys("q")
end

T["an exam ends when the time is up"] = function()
  child.lua("require('gab.dojo.series').time_limit = function() return 1 end")
  child.cmd("Dojo exam basics")
  eq(h.wait(child, "require('gab.dojo.series').current == nil"), true)
  has(text(), "Time is up")
  child.type_keys("q")
end

T["the practice of the day mixes reviews and a new exercise"] = function()
  reset()
  child.lua(
    [[require("gab.dojo.progress").record("basics.insert", { stars = 1, keys = 20, par = 7, time = 9, helped = false })]]
  )
  child.cmd("Dojo practice")
  eq(child.lua_get("require('gab.dojo').status().mode"), "daily")
  local items = child.lua_get("vim.tbl_map(function(i) return i.id end, require('gab.dojo.series').current.items)")
  eq(vim.tbl_contains(items, "basics.insert"), true)
  eq(vim.tbl_contains(items, "basics.open-line"), true)
  -- Skipping every exercise ends the series, but the day is not done.
  for _ = 1, #items do
    child.cmd("Dojo next")
  end
  eq(h.wait(child, "require('gab.dojo.series').current == nil"), true)
  has(text(), "the practice of the day is still open")
  eq(child.lua_get("require('gab.dojo.progress').load().daily[require('gab.dojo.util').day()]"), vim.NIL)
  child.type_keys("q")
end

T["after the practice of the day, the practice takes the reviews left and the weak spots"] = function()
  reset()
  child.lua([[
    local progress = require("gab.dojo.progress")
    progress.record("basics.insert", { stars = 1, keys = 20, par = 7, time = 9 })
    progress.record("basics.words", { stars = 3, keys = 7, par = 7, time = 3 })
    progress.record("basics.join", { stars = 3, keys = 2, par = 2, time = 3 })
    progress.get("basics.join").due = 0
    progress.record_daily(require("gab.dojo.util").day())
  ]])
  child.cmd("Dojo practice")
  eq(child.lua_get("require('gab.dojo').status().mode"), "drill")
  eq(child.lua_get("vim.tbl_map(function(i) return i.id end, require('gab.dojo.series').current.items)"), {
    "basics.join",
    "basics.insert",
  })
  child.lua("require('gab.dojo').quit()")
end

T["a fast run with three stars comes back later than a slow one"] = function()
  reset()
  local record = [[require("gab.dojo.progress").record(%q, { stars = %d, keys = 9, par = 7, time = %d, limit = 40 })]]
  local box = "require('gab.dojo.progress').get(%q).box"
  child.lua(record:format("basics.insert", 3, 5))
  child.lua(record:format("basics.words", 3, 30))
  child.lua(record:format("basics.join", 3, 50))
  eq(child.lua_get(box:format("basics.insert")), 2)
  eq(child.lua_get(box:format("basics.words")), 1)
  eq(child.lua_get(box:format("basics.join")), 1)
  -- Two stars move up to the box of three days, and keep a longer box, like a slow run.
  child.lua(record:format("basics.words", 2, 5))
  eq(child.lua_get(box:format("basics.words")), 2)
  child.lua(record:format("basics.insert", 3, 5))
  eq(child.lua_get(box:format("basics.insert")), 4)
  child.lua(record:format("basics.insert", 2, 5))
  child.lua(record:format("basics.insert", 3, 50))
  eq(child.lua_get(box:format("basics.insert")), 4)
  -- A poor run comes back tomorrow.
  child.lua(record:format("basics.insert", 1, 5))
  eq(child.lua_get(box:format("basics.insert")), 1)
end

T["the coach explains a key of the par that the run did not use"] = function()
  child.lua("require('gab.dojo').start('basics.line-ends')")
  child.type_keys("A", "<Down>")
  eq(
    vim.wait(5000, function()
      return panel():find("Leave insert mode", 1, true) ~= nil
    end),
    true
  )
  child.type_keys("<Esc>")
  child.lua("require('gab.dojo').restart()")
  child.type_keys("A", ";", "<Esc>", "j", "A", ";", "<Esc>", "j", "A", ";", "<Esc>")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  has(text(), "Dot (.) repeats the last change.")
  child.lua("require('gab.dojo').quit()")
  -- Only the commands of the solution: not text objects, keys like ]f, registers or typed text.
  local missed =
    "require('gab.dojo.coach').missed(require('gab.dojo.util').tokens(%q), require('gab.dojo.util').tokens(%q))"
  eq(child.lua_get(missed:format("x", 'yiwjdd$viw"0p')), vim.NIL)
  eq(child.lua_get(missed:format("jjjjjj", "]f]f]f")), vim.NIL)
  eq(child.lua_get(missed:format("x", "cwfoo.<Esc>")), vim.NIL)
  eq(child.lua_get(missed:format("A;<C-c>j.j.", "A;<Esc>j.j.")), vim.NIL)
end

T["leaving the last result ends the daily practice"] = function()
  reset()
  child.lua("require('gab.dojo.series').begin('daily', { { id = 'basics.join' } })")
  eq(h.wait(child, "require('gab.dojo').status() and require('gab.dojo').status().mode == 'daily'"), true)
  child.type_keys("~", "J")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  child.type_keys("<Esc>")
  eq(h.wait(child, "require('gab.dojo.series').current == nil"), true)
  has(text(), "Done for today")
  eq(child.lua_get("require('gab.dojo.progress').load().daily[require('gab.dojo.util').day()]"), true)
  child.type_keys("q")
end

T["stopping a practice early shows what is left"] = function()
  reset()
  child.lua("require('gab.dojo.series').begin('daily', { { id = 'basics.join' }, { id = 'basics.insert' } })")
  eq(h.wait(child, "require('gab.dojo').status() and require('gab.dojo').status().mode == 'daily'"), true)
  child.type_keys("~", "J")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  child.type_keys("q")
  eq(h.wait(child, "require('gab.dojo.series').current == nil"), true)
  has(text(), "not done")
  eq(child.lua_get("require('gab.dojo.progress').load().daily[require('gab.dojo.util').day()]"), vim.NIL)
  child.type_keys("q")
end

T["the cursor of the dashboard does not pass the exercise"] = function()
  child.lua("require('gab.dojo').start('motions.functions')")
  child.lua("require('gab.dojo').open()")
  child.lua("vim.api.nvim_win_set_cursor(0, { 10, 0 })")
  vim.uv.sleep(500)
  eq(child.lua_get("require('gab.dojo').status().done"), false)
  child.lua("require('gab.dojo').quit()")
end

T["the stats, the pickers and the lab open"] = function()
  child.cmd("Dojo stats")
  has(text(), "Chapters")
  has(text(), "Practice days")
  has(text(), "Weak spots")
  child.type_keys("q")
  child.cmd("Dojo start")
  eq(h.wait(child, "Snacks.picker.get({ source = 'dojo' })[1] ~= nil"), true)
  eq(h.wait(child, ("Snacks.picker.get({ source = 'dojo' })[1]:count() == %d"):format(#dojo.ids())), true)
  child.lua("Snacks.picker.get({ source = 'dojo' })[1]:close()")
  child.cmd("Dojo keys")
  eq(h.wait(child, "Snacks.picker.get({ source = 'dojo_keys' })[1] ~= nil"), true)
  eq(h.wait(child, "Snacks.picker.get({ source = 'dojo_keys' })[1]:count() > 100"), true)
  child.lua("Snacks.picker.get({ source = 'dojo_keys' })[1]:close()")
  child.cmd("Dojo lab")
  eq(child.lua_get("require('gab.dojo').status().mode"), "lab")
  eq(child.lua_get("#vim.fn.systemlist({ 'git', 'log', '--oneline' })"), 2)
  eq(child.lua_get("vim.fn.systemlist({ 'git', 'status', '--porcelain' })"), { " M lua/shop/cart.lua" })
  child.cmd("Dojo watch")
  eq(child.lua_get("require('gab.dojo').status().mode"), "lab")
  child.lua("require('gab.dojo').quit()")
  -- The lab has Lua files: its server stops with the lab.
  eq(
    h.wait(
      child,
      [[#vim.tbl_filter(function(c)
        return c.root_dir and vim.startswith(c.root_dir, require("gab.dojo.session").root) and not c:is_stopped()
      end, vim.lsp.get_clients()) == 0]]
    ),
    true
  )
  eq(h.errors(child), {})
end

T["the keys of the menu and of :Dojo do not count"] = function()
  child.lua("require('gab.dojo').start('basics.join')")
  child.type_keys(" ", "h")
  eq(h.wait(child, "Snacks.picker.get({ source = 'select' })[1] ~= nil"), true)
  child.lua("Snacks.picker.get({ source = 'select' })[1]:close()")
  eq(h.wait(child, "require('gab.dojo.session').current.paused == 0"), true)
  child.type_keys(":Dojo stats<CR>")
  has(text(), "Chapters")
  child.type_keys("q")
  -- The history keeps the line, not the keys.
  child.type_keys(":Dojo statx<BS>s<CR>")
  has(text(), "Chapters")
  child.type_keys("q")
  child.type_keys("~", "J")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  eq(child.lua_get("require('gab.dojo').status().keys"), 2)
  child.lua("require('gab.dojo').quit()")
end

T["an exercise gives back the quickfix list, the history and the registers"] = function()
  child.lua("vim.fn.setqflist({}, 'f'); vim.fn.histadd('search', 'mine'); vim.fn.setreg('a', 'mine')")
  child.lua("vim.v.searchforward = 0")
  child.lua("require('gab.dojo').start('basics.lines')")
  child.type_keys("q", "a", "d", "d", "q")
  eq(child.lua_get("vim.fn.getreg('a')"), "dd")
  child.type_keys(":let g:dojo_typed = 1<CR>")
  child.lua("require('gab.dojo').start('search.quickfix')")
  eq(child.lua_get("#vim.fn.getqflist()"), 3)
  child.lua("require('gab.dojo').start('search.search-history')")
  eq(child.lua_get("vim.fn.histget('search', -1)"), "floor")
  -- The entries of the user are not in the history pickers of the exercise.
  eq(child.lua_get("vim.fn.histget('search', -4)"), "")
  -- ShaDa saves the history of the user when Neovim quits in an exercise.
  -- Only the autocmd of the dojo: the ones of the plugins would turn them off.
  child.cmd("doautocmd gab_dojo_exit VimLeavePre")
  eq(child.lua_get("vim.fn.histget('search', -1)"), "mine")
  child.lua("require('gab.dojo').quit()")
  eq(child.lua_get("vim.fn.getqflist({ nr = '$' }).nr"), 0)
  eq(child.lua_get("vim.fn.histget('search', -1)"), "mine")
  eq(child.lua_get("vim.v.searchforward"), 0)
  eq(child.lua_get("vim.fn.getreg('a')"), "mine")
  no_eq(child.lua_get("vim.fn.histget('cmd', -1)"), "let g:dojo_typed = 1")
end

T["the tab of the user keeps its own registers during an exercise"] = function()
  child.lua("vim.fn.setreg('a', 'mine')")
  child.lua("require('gab.dojo').start('basics.lines')")
  child.type_keys("q", "a", "d", "d", "q")
  child.cmd("tabprevious")
  eq(child.lua_get("vim.fn.getreg('a')"), "mine")
  child.lua("vim.fn.setreg('a', 'changed')")
  child.cmd("tabnext")
  eq(child.lua_get("vim.fn.getreg('a')"), "dd")
  -- The help opens a tab of the user.
  child.cmd("Dojo help")
  eq(child.lua_get("vim.fn.getreg('a')"), "changed")
  child.cmd("tabclose")
  eq(child.lua_get("vim.fn.getreg('a')"), "dd")
  child.lua("require('gab.dojo').quit()")
  eq(child.lua_get("vim.fn.getreg('a')"), "changed")
end

T["the buffers of the user are not in the list of the exercise"] = function()
  child.lua("vim.cmd.edit(vim.fn.tempname())")
  local mine = child.lua_get("vim.api.nvim_get_current_buf()")
  local listed = "vim.bo[...].buflisted"
  child.lua("require('gab.dojo').start('basics.lines')")
  eq(child.lua_get(listed, { mine }), false)
  child.cmd("tabprevious")
  eq(child.lua_get(listed, { mine }), true)
  child.cmd("tabnext")
  eq(child.lua_get(listed, { mine }), false)
  -- A file of the user opened in the exercise stays in the list.
  child.lua("vim.cmd.edit(vim.fn.tempname())")
  local opened = child.lua_get("vim.api.nvim_get_current_buf()")
  child.lua("require('gab.dojo').quit()")
  eq(child.lua_get(listed, { mine }), true)
  eq(child.lua_get(listed, { opened }), true)
  eq(child.lua_get("#vim.fn.getbufinfo({ buflisted = 1 })"), 2)
  child.cmd("bwipeout! " .. mine .. " " .. opened)
end

T["the stop closes the shells of the exercise, not the terminals of plugins"] = function()
  child.lua("require('gab.dojo').start('basics.lines')")
  child.cmd("split | terminal")
  local shell = child.lua_get("vim.api.nvim_get_current_buf()")
  local plugin = child.lua_get("vim.api.nvim_create_buf(false, true)")
  local chan = child.lua_get("vim.api.nvim_open_term(...)", { plugin, {} })
  child.lua("require('gab.dojo').quit()")
  eq(child.lua_get("vim.api.nvim_buf_is_valid(...)", { shell }), false)
  eq(child.lua_get("pcall(vim.api.nvim_chan_send, ...)", { chan, "done" }), true)
  child.cmd("bwipeout! " .. plugin)
end

T["the explorer of the user stays in the project"] = function()
  local cwd = child.lua_get("vim.fn.getcwd()")
  child.lua("Snacks.explorer()")
  eq(h.wait(child, "Snacks.picker.get({ source = 'explorer' })[1] ~= nil"), true)
  child.lua("require('gab.dojo').start('basics.words')")
  eq(child.lua_get("Snacks.picker.get({ source = 'explorer', tab = false })[1]:cwd()"), cwd)
  -- An explorer of the exercise is not the picker to resume.
  child.lua("Snacks.explorer()")
  eq(h.wait(child, "#Snacks.picker.get({ source = 'explorer', tab = false }) == 2"), true)
  child.cmd("tabprevious")
  child.lua("require('gab.dojo').quit()")
  eq(child.lua_get("#Snacks.picker.get({ source = 'explorer', tab = false })"), 1)
  eq(child.lua_get("require('snacks.picker.resume').state.explorer == nil"), true)
  child.lua("Snacks.picker.get({ source = 'explorer' })[1]:close()")
end

T["a saved session does not keep the sandbox"] = function()
  child.lua("require('gab.dojo').start('basics.join')")
  child.cmd("doautocmd User PersistenceSavePre")
  eq(child.lua_get("require('gab.dojo').status() == nil"), true)
  local root = "require('gab.dojo.session').root"
  eq(child.lua_get(("vim.startswith(vim.fn.getcwd(), %s)"):format(root)), false)
  eq(
    child.lua_get(([[#vim.tbl_filter(function(buf)
      return vim.startswith(vim.api.nvim_buf_get_name(buf), %s)
    end, vim.api.nvim_list_bufs())]]):format(root)),
    0
  )
end

T["a progress file that is not valid stays for the user"] = function()
  reset()
  child.lua([[
    local path = vim.fn.stdpath("state") .. "/dojo.json"
    vim.fn.writefile({ '{"exercises": {' }, path)
    require("gab.dojo.progress").record("basics.insert", { stars = 3, keys = 7, par = 7, time = 1 })
  ]])
  eq(child.lua_get("vim.fn.readfile(vim.fn.stdpath('state') .. '/dojo.json.bad')"), { '{"exercises": {' })
  eq(child.lua_get("require('gab.dojo.progress').done('basics.insert')"), true)
  child.lua("os.remove(vim.fn.stdpath('state') .. '/dojo.json.bad')")
end

T["a run keeps the progress that another Neovim saved"] = function()
  reset()
  child.lua([[
    local progress = require("gab.dojo.progress")
    local path = vim.fn.stdpath("state") .. "/dojo.json"
    local other = vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
    other.exercises["basics.words"] = { done = true }
    vim.fn.writefile({ vim.json.encode(other) }, path)
    progress.record("basics.insert", { stars = 3, keys = 7, par = 7, time = 1, helped = false })
  ]])
  eq(child.lua_get("require('gab.dojo.progress').done('basics.words')"), true)
  eq(child.lua_get("require('gab.dojo.progress').done('basics.insert')"), true)
end

T["a :cd in the exercise does not take the tabs of the user"] = function()
  local cwd = child.lua_get("vim.fn.getcwd()")
  child.cmd("tabnew")
  local tabs = child.lua_get("#vim.api.nvim_list_tabpages()")
  child.lua("require('gab.dojo').start('basics.words')")
  child.cmd("cd " .. child.lua_get("require('gab.dojo.session').current.dir"))
  child.type_keys("i")
  child.lua("require('gab.dojo').quit()")
  eq(child.lua_get("#vim.api.nvim_list_tabpages()"), tabs)
  eq(child.lua_get("vim.fn.getcwd(-1, -1)"), cwd)
  eq(h.wait(child, "vim.api.nvim_get_mode().mode == 'n'"), true)
  child.cmd("tabonly")
end

T["quitting the only tab does not stay in the sandbox"] = function()
  local cwd = child.lua_get("vim.fn.getcwd()")
  child.lua("require('gab.dojo').start('basics.words')")
  child.cmd("tabonly")
  child.lua("require('gab.dojo').quit()")
  eq(child.lua_get("vim.fn.getcwd()"), cwd)
end

T["closing the exercise tab ends the exercise"] = function()
  child.lua("require('gab.dojo').start('basics.join')")
  -- :tabclose fails with E445 in any tab with another float while a noice popup shows, like the LSP
  -- progress of a test before: noice closes its windows while Neovim closes them.
  local noice = "vim.tbl_filter(function(w) return vim.bo[vim.api.nvim_win_get_buf(w)].filetype == 'noice' end, "
    .. "vim.api.nvim_tabpage_list_wins(0))"
  eq(h.wait(child, ("#%s == 0"):format(noice)), true)
  child.cmd("tabclose")
  eq(h.wait(child, "require('gab.dojo').status() == nil"), true)
  -- Also after the result.
  child.lua("require('gab.dojo').start('basics.join')")
  child.type_keys("~", "J")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  eq(h.wait(child, ("#%s == 0"):format(noice)), true)
  child.cmd("tabclose")
  eq(h.wait(child, "require('gab.dojo').status() == nil"), true)
end

-- DOJO_TEST_ONLY=code,git runs the solutions of these chapters only.
local only = vim.env.DOJO_TEST_ONLY and vim.split(vim.env.DOJO_TEST_ONLY, ",") or nil
local runs = {}
for _, id in ipairs(dojo.ids()) do
  local ex = dojo.get(id)
  if not only or vim.tbl_contains(only, ex.chapter.id) then
    runs[#runs + 1] = { id }
    if ex.vary then
      runs[#runs + 1] = { id, 1 }
      runs[#runs + 1] = { id, 2 }
    end
  end
end

T["every solution"] = MiniTest.new_set({ parametrize = runs })

T["every solution"]["reaches the goal within par"] = function(id, seed)
  local ex = dojo.get(id)
  -- Only the errors of this case: one failure must not fail the cases after it.
  local seen = h.mark(child)
  local function new_errors()
    return h.errors(child, seen)
  end
  child.lua("require('gab.dojo').start(...)", { id, { seed = seed } })
  if ex.lesson then
    child.cmd("Dojo done")
    eq(h.wait(child, ("require('gab.dojo.progress').done(%q)"):format(id)), true)
    child.lua("require('gab.dojo').quit()")
    eq(new_errors(), {})
    return
  end
  vim.uv.sleep(300)
  eq(child.lua_get("require('gab.dojo').status().done"), false)
  local status = solve_current(30000 + (ex.slow or 0) * 1000)
  if not (status and status ~= vim.NIL and status.done) then
    error("not done: " .. vim.inspect(child.lua_get(
      [[(function(seen)
        return {
          play = _G.dojo_play,
          messages = vim.fn.execute("messages"),
          notifications = vim.iter(Snacks.notifier.get_history())
            :filter(function(n)
              return not vim.list_contains(seen, n.id)
            end)
            :map(function(n)
              return n.level .. ": " .. n.msg
            end)
            :totable(),
          dap = package.loaded.dap and vim.tbl_map(function(d)
            local f = d.current_frame
            return { stopped = d.stopped_thread_id, frame = f and (f.name .. ":" .. f.line) }
          end, vim.tbl_values(require("dap").sessions())),
          neotest = package.loaded.neotest and { pcall(require("neotest").state.adapter_ids) },
          file = vim.api.nvim_buf_get_name(0),
          lines = vim.api.nvim_buf_get_lines(0, 0, -1, false),
          pickers = vim.tbl_map(function(p)
            local item = p:current()
            return { source = p.opts.source, cwd = p:cwd(), count = p:count(), current = item and item.file }
          end, Snacks.picker.get()),
        }
      end)(...)]],
      { seen }
    )))
  end
  local par = child.lua_get("require('gab.dojo.session').current.run.par")
  if status.keys > par then
    local typed = child.lua_get("require('gab.dojo.session').current.typed")
    error(("%d keys, par %d: %s"):format(status.keys, par, table.concat(typed, " ")))
  end
  eq(status.result.stars, 3)
  child.lua("require('gab.dojo').quit()")
  eq(new_errors(), {})
end

return T
