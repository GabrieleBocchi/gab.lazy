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

T["Alt+Backspace deletes a word in the projects picker"] = function()
  local cwd = child.fn.getcwd()
  child.lua("Snacks.picker.projects()")
  -- The picker exists before its input has the focus.
  h.wait(child, "#Snacks.picker.get({ source = 'projects' }) > 0 and vim.fn.mode() == 'i'")
  child.type_keys("one two", "<M-BS>")
  eq(child.lua_get("Snacks.picker.get({ source = 'projects' })[1].input:get()"), "one ")
  eq(child.fn.getcwd(), cwd)
end

T["Neovim's LSP maps under gr are gone in normal mode only"] = function()
  eq(
    child.lua_get([[vim.tbl_map(function(map)
      return map.lhs
    end, vim.tbl_filter(function(map)
      return map.lhs:match("^gr.") ~= nil
    end, vim.api.nvim_get_keymap("n")))]]),
    {}
  )
  MiniTest.expect.no_equality(child.fn.maparg("gra", "x"), "")
end

T["LSP and git keymaps of a buffer"] = function()
  child.cmd("edit " .. h.fixtures .. "/go/main.go")
  eq(h.wait(child, "vim.fn.maparg('gr', 'n', false, true).nowait == 1", 30000), true)
  eq(h.wait(child, "vim.fn.maparg('<leader>cC', 'n', false, true).desc == 'Toggle Codelens'", 30000), true)
  eq(h.wait(child, "vim.b.gitsigns_status_dict ~= nil"), true)
  eq(h.wait(child, "vim.fn.maparg('<leader>ghs', 'n') ~= ''"), true)
  eq(child.fn.maparg("<leader>ghu", "n"), "")
end

T["LazyVim leader keymaps are there"] = function()
  local missing = vim.tbl_filter(function(lhs)
    return child.lua_get(("vim.fn.maparg(%q, 'n')"):format(lhs)) == ""
  end, { "<leader>e", "<leader>ff", "<leader>gg", "<leader>aa", "<leader>cf" })
  eq(missing, {})
end

return T
