-- neotest and the debugger (nvim-dap with delve), on a small Go program.
local function main_go(op)
  return table.concat({
    "package main",
    "",
    'import "fmt"',
    "",
    "func total(prices []int) int {",
    "\tsum := 0",
    "\tfor _, p := range prices {",
    "\t\tsum += p",
    "\t}",
    "\treturn sum",
    "}",
    "",
    "func average(prices []int) int {",
    ("\treturn total(prices) %s len(prices)"):format(op),
    "}",
    "",
    "func main() {",
    "\tprices := []int{3, 5, 7}",
    "\tt := total(prices)",
    '\tfmt.Println("total:", t, "average:", average(prices))',
    "}",
    "",
  }, "\n")
end

local main_test_go = table.concat({
  "package main",
  "",
  'import "testing"',
  "",
  "func TestTotal(t *testing.T) {",
  "\tif total([]int{3, 5}) != 8 {",
  '\t\tt.Fatal("total([3 5]) is not 8")',
  "\t}",
  "}",
  "",
  "func TestAverage(t *testing.T) {",
  "\tif average([]int{2, 4}) != 3 {",
  '\t\tt.Fatal("average([2 4]) is not 3")',
  "\t}",
  "}",
  "",
}, "\n")

local function project(op)
  return {
    -- An older go line than the toolchain: a newer one makes go download a toolchain.
    ["go.mod"] = "module example.com/shop\n\ngo 1.21\n",
    ["main.go"] = main_go(op),
    ["main_test.go"] = main_test_go,
  }
end

local stops = {} ---@type table<string, integer> stops of the debugger, by sandbox

-- The debug session of this exercise: the one of the exercise before can still be closing.
local function session(ctx)
  local s = package.loaded.dap and require("dap").session()
  return s and require("gab.dojo.session").debugs(s, ctx.dir) and s or nil
end

local function frame(ctx)
  local s = session(ctx)
  return s and s.current_frame
end

-- The frame where the program is: <leader>dk changes current_frame, not this one.
local function top(ctx)
  local s = session(ctx)
  local thread = s and s.stopped_thread_id and s.threads[s.stopped_thread_id]
  return thread and thread.frames and thread.frames[1]
end

local function breakpoints(ctx, rel)
  local buf = vim.fn.bufnr(ctx.path(rel))
  if buf == -1 or not package.loaded.dap then
    return {}
  end
  return require("dap.breakpoints").get(buf)[buf] or {}
end

-- The results of a file can go to the adapter of another root, one of an exercise before: look at all
-- of them. The paths of the exercise are new, so old results do not match.
local function results(ctx, rel, fn)
  local buf = vim.fn.bufnr(ctx.path(rel))
  if buf == -1 or not package.loaded.neotest then
    return false
  end
  local neotest = require("neotest")
  for _, id in ipairs(neotest.state.adapter_ids()) do
    local c = neotest.state.status_counts(id, { buffer = buf })
    if c and c.running == 0 and fn(c) then
      return true
    end
  end
  return false
end

local function window(ft)
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == ft then
      return win
    end
  end
end

---@class gab.dojo.DebugStart
---@field breakpoints? { line: integer, condition?: string }[]
---@field file? string the file of the breakpoints, main.go by default
---@field run? boolean start the Debug configuration

-- Sets the breakpoints and starts the program, when the file is open.
---@param opts? gab.dojo.DebugStart
local function prepare(opts)
  opts = opts or {}
  return function(ctx)
    local dap = require("dap")
    stops[ctx.dir] = 0
    dap.listeners.after.event_stopped.gab_dojo = function(s)
      if require("gab.dojo.session").debugs(s, ctx.dir) then
        stops[ctx.dir] = stops[ctx.dir] + 1
      end
    end
    ctx.on_stop(function()
      dap.listeners.after.event_stopped.gab_dojo = nil
    end)
    local buf = vim.fn.bufnr(ctx.path(opts.file or "main.go"))
    for _, bp in ipairs(opts.breakpoints or {}) do
      require("dap.breakpoints").set({ condition = bp.condition }, buf, bp.line)
    end
    if opts.run then
      for _, config in ipairs(dap.configurations.go or {}) do
        if config.name == "Debug" then
          return dap.run(config)
        end
      end
    end
  end
end

-- The program stops at line. With settle, the keys that follow move the cursor: wait for the jump of
-- nvim-dap to the stop, or for a short time when it does not jump.
local function stopped_at(line, settle)
  local since
  return {
    wait = function()
      local session_mod = require("gab.dojo.session")
      local f = frame(session_mod.context(session_mod.current))
      if not (f ~= nil and f.line == line) then
        since = nil
        return false
      end
      since = since or vim.uv.now()
      return not settle or vim.api.nvim_win_get_cursor(0)[1] == line or vim.uv.now() - since > 1000
    end,
    timeout = 30000,
  }
end

-- delve resets the connection when it exits with requests that it did not read, and nvim-dap shows
-- ECONNRESET as an error: terminate when dap-ui got all its answers for a while, or after some time
-- when a request gets no answer.
local function idle()
  local id, first, since
  return {
    timeout = 30000,
    wait = function()
      local s = require("dap").session()
      if not s then
        return false
      end
      local now = vim.uv.now()
      if s.id ~= id then
        id, first, since = s.id, now, nil
      end
      if next(s.message_callbacks) ~= nil then
        since = nil
        return now - first > 5000
      end
      since = since or now
      return now - since > 500
    end,
  }
end

-- snacks.scroll moves the cursor step by step after a jump: the next keys must wait for the end.
local function at(row)
  return {
    wait = function()
      return vim.api.nvim_win_get_cursor(0)[1] == row
    end,
  }
end

local function tests_done(rel, fn)
  return {
    wait = function()
      local session_mod = require("gab.dojo.session")
      return results(session_mod.context(session_mod.current), rel, fn)
    end,
    timeout = 60000,
  }
end

-- neotest knows the tests of rel: a run before that finds no test. The first run starts neotest, and
-- that run waits for the tests.
local function discovered(rel)
  return {
    wait = function()
      local session_mod = require("gab.dojo.session")
      local buf = vim.fn.bufnr(session_mod.current.dir .. "/" .. rel)
      local neotest = require("neotest")
      local ids = neotest.state.adapter_ids()
      if #ids == 0 then
        return true
      end
      for _, id in ipairs(ids) do
        if buf ~= -1 and neotest.state.positions(id, { buffer = buf }) then
          return true
        end
      end
      return false
    end,
    timeout = 30000,
  }
end

local select_open = {
  wait = function()
    local p = _G.Snacks and Snacks.picker.get({ source = "select" })[1]
    return p ~= nil and not p:is_active() and p:count() > 0
  end,
}

local function failed(c)
  return c.failed > 0
end

return {
  title = "Debug",
  about = "tests and the debugger",
  exercises = {
    {
      id = "nearest",
      title = "Run one test",
      goal = "Run only the test under the cursor, TestTotal.",
      keys = { "<leader>tr" },
      help = "neotest.run.run()",
      maps = { "<leader>tr" },
      files = project("/"),
      open = { "main_test.go" },
      cursor = { 6, 1 },
      check = function(ctx)
        return results(ctx, "main_test.go", function(c)
          return c.passed == 1 and c.failed == 0
        end)
      end,
      par = 3,
      slow = 20,
      hints = { "Space t starts the test keys. r runs the nearest test.", "<Space> t r" },
      solution = { discovered("main_test.go"), "<leader>tr" },
    },
    {
      id = "file",
      title = "Run the file",
      goal = "Run every test of main_test.go, then open the summary of the tests.",
      keys = { "<leader>tt", "<leader>ts" },
      help = "neotest.summary",
      maps = { "<leader>tt", "<leader>ts" },
      files = project("/"),
      open = { "main_test.go" },
      check = function(ctx)
        return window("neotest-summary") ~= nil
          and results(ctx, "main_test.go", function(c)
            return c.passed == 2
          end)
      end,
      par = 6,
      slow = 20,
      hints = {
        "t runs the tests of the file, s toggles the summary: a tree of the tests.",
        "<Space> t t <Space> t s",
      },
      solution = {
        discovered("main_test.go"),
        "<leader>tt",
        tests_done("main_test.go", function(c)
          return c.passed == 2
        end),
        "<leader>ts",
      },
    },
    {
      id = "output",
      title = "Read the output",
      goal = "Run the tests of main_test.go: TestAverage fails. Open the output panel to read why.",
      keys = { "<leader>tt", "<leader>tO" },
      help = "neotest.output_panel",
      maps = { "<leader>tt", "<leader>tO" },
      files = project("*"),
      open = { "main_test.go" },
      check = function(ctx)
        return window("neotest-output-panel") ~= nil and results(ctx, "main_test.go", failed)
      end,
      par = 6,
      slow = 20,
      hints = {
        "O toggles a panel with the output of every run. o shows the output of the test under the cursor.",
        "<Space> t t <Space> t O",
      },
      solution = { discovered("main_test.go"), "<leader>tt", tests_done("main_test.go", failed), "<leader>tO" },
    },
    {
      id = "fix",
      title = "Fix and run all",
      goal = "average uses * where it needs /. Fix it, save, then run every test of the project.",
      keys = { "<leader>tT" },
      help = "neotest.run.run()",
      maps = { "<leader>tT" },
      files = project("*"),
      open = { "main_test.go", "main.go" },
      cursor = { 14, 22 },
      check = function(ctx)
        return (ctx.read("main.go") or ""):find("total(prices) / len(prices)", 1, true) ~= nil
          and results(ctx, "main_test.go", function(c)
            return c.passed == 2 and c.failed == 0
          end)
      end,
      par = 6,
      slow = 20,
      hints = {
        "T runs the tests of every file in the project, t only the current file.",
        "r / <C-s> <Space> t T",
      },
      solution = { "r/<C-s>", discovered("main_test.go"), "<leader>tT" },
    },
    {
      id = "start",
      title = "Break and start",
      goal = "Put a breakpoint on line 19, the call of total. Then start the program with the Debug configuration: it stops there.",
      keys = { "<leader>db", "<leader>dc" },
      maps = { "<leader>db", "<leader>dc" },
      help = "dap.toggle_breakpoint()",
      files = project("/"),
      open = { "main.go" },
      after = prepare(),
      check = function(ctx)
        local bps = breakpoints(ctx, "main.go")
        local f = top(ctx)
        return #bps == 1 and bps[1].line == 19 and f ~= nil and f.line == 19
      end,
      par = 10,
      slow = 20,
      hints = {
        "Space d starts the debug keys. b toggles a breakpoint on the line. c starts the program, or continues it to the next breakpoint: pick a configuration from the list.",
        "1 9 G <Space> d b <Space> d c <CR>",
      },
      solution = { "19G", at(19), "<leader>db<leader>dc", select_open, "<CR>" },
    },
    {
      id = "condition",
      title = "Break on a condition",
      goal = "Put a breakpoint on line 10, return sum, that stops only when sum is more than 10.",
      keys = { "<leader>dB" },
      maps = { "<leader>dB" },
      help = "dap.set_breakpoint()",
      files = project("/"),
      open = { "main.go" },
      check = function(ctx)
        local bps = breakpoints(ctx, "main.go")
        return #bps == 1 and bps[1].line == 10 and (bps[1].condition or ""):find("^%s*sum%s*>%s*10%s*$") ~= nil
      end,
      par = 12,
      slow = 10,
      hints = {
        "B asks for a condition in the language of the program, then puts a breakpoint on the line. The program stops there only when the condition is true.",
        "9 j <Space> d B s u m > 1 0 <CR>",
      },
      solution = { "9j", at(10), "<leader>dBsum>10<CR>" },
    },
    {
      id = "step",
      title = "Step over and into",
      goal = "The program stops on line 18. Step over this line, then step into total.",
      keys = { "<leader>dO", "<leader>di" },
      maps = { "<leader>dO", "<leader>di" },
      help = "dap.step_into()",
      files = project("/"),
      open = { "main.go" },
      after = prepare({ breakpoints = { { line = 18 } }, run = true }),
      check = function(ctx)
        local f = top(ctx)
        return f ~= nil and f.name == "main.total"
      end,
      par = 6,
      slow = 20,
      hints = { "O steps over a line, i steps into the function on the line.", "<Space> d O <Space> d i" },
      solution = { stopped_at(18), "<leader>dO", stopped_at(19), "<leader>di" },
    },
    {
      id = "out",
      title = "Step out",
      goal = "The program stops on line 10, in total. Step out of total, back to main.",
      keys = { "<leader>do" },
      maps = { "<leader>do" },
      help = "dap.step_out()",
      files = project("/"),
      open = { "main.go" },
      after = prepare({ breakpoints = { { line = 10 } }, run = true }),
      check = function(ctx)
        local f = top(ctx)
        return f ~= nil and f.name == "main.main"
      end,
      par = 3,
      slow = 20,
      hints = {
        "o runs to the end of the function. k and j only look at the frames up and down the stack.",
        "<Space> d o",
      },
      solution = { stopped_at(10), "<leader>do" },
    },
    {
      id = "cursor",
      title = "Run to the cursor",
      goal = "The program stops on line 6. Run to line 10, return sum, with no new breakpoint.",
      keys = { "<leader>dC" },
      maps = { "<leader>dC" },
      help = "dap.run_to_cursor()",
      files = project("/"),
      open = { "main.go" },
      -- dap-ui makes the window smaller, and splitkeep moves the cursor: a jump by count depends on it.
      after = prepare({ breakpoints = { { line = 6 } }, run = true }),
      check = function(ctx)
        local f = top(ctx)
        return f ~= nil and f.line == 10 and #breakpoints(ctx, "main.go") == 1
      end,
      par = 6,
      slow = 20,
      hints = { "C runs the program to the line of the cursor, like a breakpoint for one stop.", "1 0 G <Space> d C" },
      solution = { stopped_at(6, true), "10G", at(10), "<leader>dC" },
    },
    {
      id = "eval",
      title = "Look at a value",
      goal = "The program stops on line 10. Show the value of sum.",
      keys = { "<leader>de" },
      maps = { "<leader>de" },
      help = "dapui.eval()",
      files = project("/"),
      open = { "main.go" },
      -- dap-ui makes the window smaller, and splitkeep moves the cursor: it is not always on the stop.
      after = prepare({ breakpoints = { { line = 10 } }, run = true }),
      check = function()
        local win = window("dapui_hover")
        local lines = win and vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false) or {}
        return (lines[1] or ""):find("^sum") ~= nil
      end,
      par = 7,
      slow = 20,
      hints = {
        "e shows the value of the expression under the cursor, or of the selection.",
        "1 0 G $ <Space> d e",
      },
      solution = { stopped_at(10, true), "10G", at(10), "$<leader>de" },
    },
    {
      id = "test",
      title = "Debug a test",
      goal = "Line 6 of the test has a breakpoint. Debug TestTotal, the test under the cursor.",
      keys = { "<leader>td" },
      help = "neotest.run.run()",
      maps = { "<leader>td" },
      files = project("/"),
      open = { "main_test.go" },
      cursor = { 6, 1 },
      after = prepare({ file = "main_test.go", breakpoints = { { line = 6 } } }),
      check = function(ctx)
        local f = top(ctx)
        return f ~= nil and f.line == 6 and f.name:find("TestTotal$") ~= nil
      end,
      par = 3,
      slow = 30,
      hints = { "In the test keys, d runs the nearest test in the debugger.", "<Space> t d" },
      solution = { "<leader>td" },
    },
    {
      id = "stop",
      title = "End the session",
      goal = "The program stops on line 18. End the debug session.",
      keys = { "<leader>dt" },
      maps = { "<leader>dt" },
      help = "dap.terminate()",
      files = project("/"),
      open = { "main.go" },
      after = prepare({ breakpoints = { { line = 18 } }, run = true }),
      check = function(ctx)
        return (stops[ctx.dir] or 0) > 0 and session(ctx) == nil
      end,
      par = 3,
      slow = 20,
      hints = { "t terminates the program and closes the debug windows.", "<Space> d t" },
      solution = { stopped_at(18), idle(), "<leader>dt" },
    },
    {
      id = "more",
      title = "More test and debug keys",
      goal = "Try these on a real project. Tests: <leader>tl runs the last test again, <leader>tw watches a file "
        .. "and runs its tests on each save, <leader>to shows the output of one test, <leader>ta attaches to a "
        .. "running test, <leader>tS stops it. Debug: <leader>du opens or closes the debug windows, <leader>dw "
        .. "the widgets, <leader>dr the REPL. <leader>dk and <leader>dj move up and down the stack, <leader>dl "
        .. "runs the last configuration again, <leader>da asks for arguments, <leader>dP pauses, <leader>dg "
        .. "jumps to a line without running it, <leader>ds lists the sessions. <leader>dpp, <leader>dph and "
        .. "<leader>dps profile Neovim itself.",
      keys = {
        "<leader>tl",
        "<leader>tw",
        "<leader>to",
        "<leader>ta",
        "<leader>tS",
        "<leader>du",
        "<leader>dw",
        "<leader>dr",
        "<leader>dk",
        "<leader>dj",
        "<leader>dl",
        "<leader>da",
        "<leader>dP",
        "<leader>dg",
        "<leader>ds",
        "<leader>dpp",
        "<leader>dph",
        "<leader>dps",
      },
      maps = { "<leader>tl", "<leader>du", "<leader>dpp" },
      help = "dap.repl.toggle()",
      lesson = true,
      par = 0,
    },
    {
      id = "challenge",
      title = "Only when p is 7",
      goal = "Stop the program on line 8, sum += p, only in the loop pass where p is 7.",
      keys = { "<leader>dB", "<leader>dc" },
      maps = { "<leader>dB", "<leader>dc" },
      help = "dap.set_breakpoint()",
      files = project("/"),
      open = { "main.go" },
      after = prepare(),
      check = function(ctx)
        local f, bps = top(ctx), breakpoints(ctx, "main.go")
        return f ~= nil
          and f.line == 8
          and stops[ctx.dir] == 1
          and #bps == 1
          and (bps[1].condition or ""):find("^%s*p%s*==%s*7%s*$") ~= nil
      end,
      par = 14,
      slow = 30,
      challenge = true,
      solution = { "8G", at(8), "<leader>dBp==7<CR><leader>dc", select_open, "<CR>" },
    },
  },
}
