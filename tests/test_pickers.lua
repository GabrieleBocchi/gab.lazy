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

T["the explorer opens the selected file and closes"] = function()
  child.cmd("cd " .. vim.fn.fnameescape(h.fixtures .. "/python"))
  child.lua("Snacks.explorer()")
  local found = h.wait(
    child,
    [[(function()
    local picker = Snacks.picker.get({ source = "explorer" })[1]
    for i, item in ipairs(picker and picker:items() or {}) do
      if item.file and vim.fs.basename(item.file) == "main.py" then
        return i
      end
    end
  end)()]]
  )
  eq(type(found), "number")
  child.lua(([[local picker = Snacks.picker.get({ source = "explorer" })[1]
    picker.list:move(%d, true)
    picker:action("confirm")]]):format(found))
  h.wait(child, "vim.fs.basename(vim.api.nvim_buf_get_name(0)) == 'main.py'")
  eq(vim.fs.basename(child.lua_get("vim.api.nvim_buf_get_name(0)")), "main.py")
  eq(h.wait(child, "#Snacks.picker.get({ source = 'explorer' }) == 0"), true)
  eq(h.errors(child), {})
end

return T
