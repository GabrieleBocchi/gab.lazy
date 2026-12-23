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

T["Alt+Backspace deletes the word before the cursor"] = function()
  child.lua("vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'one two' })")
  child.type_keys("A", "<M-BS>", "<Esc>")
  eq(child.lua_get("vim.api.nvim_get_current_line()"), "one ")
end

T["LazyVim leader keymaps are there"] = function()
  local missing = vim.tbl_filter(function(lhs)
    return child.lua_get(("vim.fn.maparg(%q, 'n')"):format(lhs)) == ""
  end, { "<leader>e", "<leader>ff", "<leader>gg", "<leader>aa", "<leader>cf" })
  eq(missing, {})
end

return T
