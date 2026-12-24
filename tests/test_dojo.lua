local h = require("tests.helpers")
local eq = MiniTest.expect.equality

local child = h.child()
local T = MiniTest.new_set({
  hooks = {
    pre_once = function()
      child.setup()
    end,
    post_once = child.stop,
  },
})

T["the dojo loads only on its first use"] = function()
  eq(child.lua_get("package.loaded['gab.dojo'] == nil"), true)
  eq(child.fn.exists(":Dojo"), 2)
  eq(child.lua_get("vim.fn.maparg('<leader>h', 'n', false, true).desc"), "Dojo")
end

T["the dashboard lists every exercise"] = function()
  child.cmd("Dojo")
  local lines = child.lua_get("vim.api.nvim_buf_get_lines(0, 0, -1, false)")
  local text = table.concat(lines, "\n")
  for _, id in ipairs(require("gab.dojo").ids()) do
    local ex = require("gab.dojo").get(id)
    MiniTest.expect.no_equality(text:find(ex.title, 1, true), nil)
  end
  child.type_keys("q")
  MiniTest.expect.no_equality(child.lua_get("vim.bo.filetype"), "dojo")
end

T["the keys of the config that the exercises need exist"] = function()
  local missing = {}
  for _, id in ipairs(require("gab.dojo").ids()) do
    for _, spec in ipairs(require("gab.dojo").get(id).maps or {}) do
      local mode, lhs = spec:match("^(%a):(.+)$")
      mode, lhs = mode or "n", lhs or spec
      if child.fn.maparg(lhs, mode) == "" then
        missing[#missing + 1] = id .. ": " .. mode .. " " .. lhs
      end
    end
  end
  eq(missing, {})
end

T["a solved exercise saves the result and Enter opens the next one"] = function()
  child.lua("require('gab.dojo.progress').reset()")
  child.lua("require('gab.dojo').start('basics.insert')")
  child.type_keys("e", "a", ",", "<Esc>", "A", "!", "<Esc>")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  eq(child.lua_get("require('gab.dojo.progress').get('basics.insert').stars"), 3)
  child.type_keys("<CR>")
  eq(h.wait(child, "require('gab.dojo').status().id == 'basics.words'"), true)
  eq(child.lua_get("require('gab.dojo').available(require('gab.dojo').get('basics.line-ends'))"), false)
  child.lua("require('gab.dojo').quit()")
end

T["a hint costs the stars"] = function()
  child.lua("require('gab.dojo').start('basics.join')")
  child.lua("require('gab.dojo').hint()")
  child.type_keys("~", "J")
  eq(h.wait(child, "require('gab.dojo').status().done"), true)
  eq(child.lua_get("require('gab.dojo').status().result.stars"), 0)
  child.lua("require('gab.dojo').quit()")
end

T["closing the exercise tab ends the exercise"] = function()
  child.lua("require('gab.dojo').start('basics.join')")
  child.cmd("tabclose")
  eq(h.wait(child, "require('gab.dojo').status() == nil"), true)
end

T["every solution"] =
  MiniTest.new_set({ parametrize = vim.tbl_map(function(id)
    return { id }
  end, require("gab.dojo").ids()) })

T["every solution"]["reaches the goal within par"] = function(id)
  local ex = require("gab.dojo").get(id)
  child.lua("require('gab.dojo').start(...)", { id })
  vim.uv.sleep(300)
  eq(child.lua_get("require('gab.dojo').status().done"), false)
  child.lua(
    [[
    _G.dojo_play = nil
    require("gab.dojo.play").play(require("gab.dojo").get(...).solution, {
      done = function(ok, err) _G.dojo_play = { ok = ok, err = err } end,
    })
  ]],
    { id }
  )
  -- In the middle of a command the child waits for keys and refuses requests.
  local status
  vim.wait(30000, function()
    if child.is_blocked() then
      return false
    end
    status = child.lua_get("require('gab.dojo').status()")
    return status.done or child.lua_get("_G.dojo_play ~= nil and not _G.dojo_play.ok")
  end, 100)
  if not (status and status.done) then
    error("not done: " .. vim.inspect(child.lua_get([[{
      play = _G.dojo_play,
      file = vim.api.nvim_buf_get_name(0),
      lines = vim.api.nvim_buf_get_lines(0, 0, -1, false),
      pickers = vim.tbl_map(function(p)
        local item = p:current()
        return { source = p.opts.source, cwd = p:cwd(), count = p:count(), current = item and item.file }
      end, Snacks.picker.get()),
    }]])))
  end
  if status.keys > ex.par then
    error(("%d keys, par %d"):format(status.keys, ex.par))
  end
  eq(status.result.stars, 3)
  child.lua("require('gab.dojo').quit()")
  eq(h.errors(child), {})
end

return T
