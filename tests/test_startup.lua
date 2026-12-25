local h = require("tests.helpers")
local eq = MiniTest.expect.equality

local child = h.child()
local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      child.setup()
    end,
    post_once = child.stop,
  },
})

T["starts without errors"] = function()
  eq(h.wait(child, "package.loaded['lualine'] ~= nil"), true)
  eq(h.errors(child), {})
  eq(child.lua_get("vim.v.errmsg"), "")
end

T["uses tokyonight moon"] = function()
  eq(child.lua_get("vim.g.colors_name"), "tokyonight-moon")
end

T["has no errors in the lazy.nvim health check"] = function()
  child.cmd("checkhealth lazy")
  eq(h.wait(child, "vim.bo.filetype == 'checkhealth'", 30000), true)
  local lines = child.lua_get("vim.api.nvim_buf_get_lines(0, 0, -1, false)")
  eq(lines[2]:match("^lazy:") ~= nil, true)
  eq(
    vim.tbl_filter(function(line)
      return line:find("ERROR")
    end, lines),
    {}
  )
end

local function startuptime(args)
  local file = vim.fn.tempname()
  local cmd = vim.list_extend({ vim.v.progpath, "--headless", "--startuptime", file }, args)
  vim.list_extend(cmd, { "+qa!" })
  vim.system(cmd):wait()
  local lines = vim.fn.readfile(file)
  vim.fn.delete(file)
  for i = #lines, 1, -1 do
    if lines[i]:find("NVIM STARTED", 1, true) then
      return tonumber(lines[i]:match("^(%d+%.%d+)"))
    end
  end
end

local budget = 150

-- The best of three runs: a busy CI runner can slow down one of them.
local function best(args)
  local ms
  for _ = 1, 3 do
    local run = startuptime(args)
    ms = run and math.min(ms or run, run) or ms
  end
  return ms
end

T["starts in less than the budget"] = function()
  local ms = best({})
  MiniTest.expect.no_equality(ms, nil)
  if ms > budget then
    error(("startup took %.1f ms, budget %d ms"):format(ms, budget))
  end
end

T["opens a file in less than the budget"] = function()
  local ms = best({ h.fixtures .. "/python/main.py" })
  if ms > budget * 2 then
    error(("opening a file took %.1f ms, budget %d ms"):format(ms, budget * 2))
  end
end

return T
