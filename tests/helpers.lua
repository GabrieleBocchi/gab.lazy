local M = {}

M.root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
M.fixtures = M.root .. "/tests/fixtures"

function M.child()
  local child = MiniTest.new_child_neovim()
  function child.setup(args)
    -- MiniTest starts the child with --clean, which leaves the config directory out of runtimepath.
    local rtp = "set rtp^=" .. vim.fn.fnameescape(vim.fn.stdpath("config"))
    child.restart(vim.list_extend({ "--cmd", rtp, "-u", M.root .. "/init.lua" }, args or {}))
    -- A headless child has no UI, so lazy.nvim never fires VeryLazy, where LazyVim loads the
    -- keymaps and the UI plugins. UIEnter is what starts it in a real session.
    child.cmd("doautocmd UIEnter")
    M.wait(child, "package.loaded['config.keymaps'] ~= nil")
  end
  return child
end

function M.wait(child, expr, timeout)
  local value
  vim.wait(timeout or 10000, function()
    value = child.lua_get(expr)
    return value and value ~= vim.NIL
  end, 100)
  return value
end

-- Empties the messages, and returns the notifications so far: M.errors with it leaves them out.
-- A notification can change after this, like the one where noice puts a new message.
function M.mark(child)
  child.cmd("messages clear")
  return child.lua_get([[vim.tbl_map(function(n)
    return n.id
  end, _G.Snacks and Snacks.notifier and Snacks.notifier.get_history() or {})]])
end

---@param seen? (integer|string)[] the result of M.mark
function M.errors(child, seen)
  local errors = vim.tbl_filter(function(line)
    return line:find("E%d+:") or line:find("[Ee]rror")
  end, vim.split(child.cmd_capture("messages"), "\n"))
  local notified = child.lua_get(
    [[(function(seen)
      return vim.iter(_G.Snacks and Snacks.notifier and Snacks.notifier.get_history() or {})
        :filter(function(n)
          return n.level == "error" and not vim.list_contains(seen, n.id)
        end)
        :map(function(n)
          return n.msg
        end)
        :totable()
    end)(...)]],
    { seen or {} }
  )
  -- The test environment has no Copilot credentials.
  return vim.tbl_filter(function(msg)
    return not msg:find("You are not signed into GitHub", 1, true)
  end, vim.list_extend(errors, notified))
end

return M
