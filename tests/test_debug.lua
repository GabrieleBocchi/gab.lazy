local h = require("tests.helpers")
local eq = MiniTest.expect.equality

local child = h.child()
local T = MiniTest.new_set({
  hooks = {
    pre_once = function()
      child.setup()
      child.lua([[require("lazy").load({ plugins = vim.tbl_keys(require("lazy.core.config").plugins) })]])
    end,
    post_once = child.stop,
  },
})

T["every DAP configuration has an adapter with its executable"] = function()
  eq(
    child.lua_get([[(function()
      local dap = require("dap")
      local ret = {}
      for _, ft in ipairs({ "c", "go", "javascript", "php", "python", "typescript" }) do
        local configs = dap.configurations[ft] or {}
        if #configs == 0 then
          ret[#ret + 1] = ft .. ": no configuration"
        end
        for _, config in ipairs(configs) do
          local adapter = dap.adapters[config.type]
          local cmd = type(adapter) == "table" and (adapter.command or adapter.executable and adapter.executable.command)
          if not adapter then
            ret[#ret + 1] = ("%s: no adapter %s"):format(ft, config.type)
          elseif cmd and vim.fn.executable(cmd) == 0 then
            ret[#ret + 1] = ("%s: %s not found"):format(ft, cmd)
          end
        end
      end
      return ret
    end)()]]),
    {}
  )
end

-- These adapters are functions that start the executable themselves.
T["the debuggers of Go and Python are installed"] = function()
  eq(child.fn.executable("dlv"), 1)
  eq(child.fn.executable("debugpy-adapter"), 1)
end

T["neotest has the adapters"] = function()
  local names = child.lua_get([[vim.tbl_map(function(a)
    return a.name
  end, require("neotest.config").adapters)]])
  table.sort(names)
  eq(names, { "neotest-golang", "neotest-phpunit", "neotest-python", "neotest-vitest", "rustaceanvim" })
end

return T
