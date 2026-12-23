local h = require("tests.helpers")
local eq = MiniTest.expect.equality

-- The only accepted problems: they depend on the test environment, or they are notices that no
-- config can remove. Each entry is { "check/section", Lua pattern of the line, reason }, where
-- check/section is a Lua pattern too.
local accepted = {
  { "vim.health/.*", "Graphics protocol", "the headless child has no terminal" },
  { "snacks/Snacks.dashboard", "dashboard did not open", "the child is headless" },
  { "octo/.*", "gh auth status", "the test environment has its own config dir, without gh credentials" },
  { "blink%.cmp/Sources", "may show up as", "blink.cmp prints this notice always" },
  { "conform/.*", "unavailable: Condition failed", "the conditions check the current buffer, here the health one" },
  { "mason/.*%[Languages%]", "luarocks: not available", "no pinned package needs luarocks" },
  { "mason/.*%[Languages%]", "Composer: not available", "no pinned package needs Composer" },
  { "mason/.*%[Languages%]", "javac: not available", "no pinned package needs Java" },
  { "mason/.*%[Languages%]", "julia: not available", "no pinned package needs Julia" },
  { "neotest%-golang/Requirements", "No go.mod file found", "the test cwd is not a Go module" },
  -- Prefix maps that wait for an optional suffix, by design.
  { "which%-key/.*", "In mode `n`, <gc> overlaps with ", "gc and gcc are default mappings of Neovim" },
  { "which%-key/.*", "<gs%a> overlaps with <gs%a[ln]>", "mini.surround: suffixes l and n search last and next" },
  { "which%-key/.*", "In mode `[xo]`, <[ai]> overlaps with ", "mini.ai: a and i take the textobject id" },
  -- snacks.image needs terminal graphics, which tmux blocks without allow-passthrough.
  { "snacks/Snacks.image", "", "snacks.image is disabled" },
}

-- The AI CLIs come from the dotfiles. CI does not install them, because it does not test them.
if vim.env.CI then
  vim.list_extend(accepted, {
    { "sidekick/Sidekick AI CLI Tools", "`claude` is not installed", "CI has no AI CLI" },
    { "sidekick/Sidekick AI CLI Tools", "`opencode` is not installed", "CI has no AI CLI" },
  })
end

local function is_accepted(where, line)
  for _, a in ipairs(accepted) do
    if where:match("^" .. a[1] .. "$") and line:find(a[2]) then
      return true
    end
  end
  return false
end

local child = h.child()
local T = MiniTest.new_set({
  hooks = {
    pre_once = function()
      child.setup()
    end,
    post_once = child.stop,
  },
})

-- Every plugin is loaded first, so the health checks of the lazy-loaded ones run too.
T["every health check passes with no warnings"] = function()
  child.lua([[require("lazy").load({ plugins = vim.tbl_keys(require("lazy.core.config").plugins) })]])
  h.wait(child, "require('gab.pins').busy == 0", 60000)
  child.cmd("checkhealth")
  -- The checks fill the buffer asynchronously: wait until it stops growing.
  local count, stable = -1, 0
  vim.wait(120000, function()
    local n = child.lua_get("vim.api.nvim_buf_line_count(0)")
    stable = n == count and stable + 1 or 0
    count = n
    return stable >= 10
  end, 500)
  local lines = child.lua_get("vim.api.nvim_buf_get_lines(0, 0, -1, false)")
  local problems, check, section = {}, "?", ""
  for i, line in ipairs(lines) do
    if i > 1 and lines[i - 1]:match("^=+$") then
      check, section = line:match("^(%S+):") or "?", ""
    elseif line:match("^%S.* ~$") then
      section = line:sub(1, -3)
    elseif line:match("^%s*%- ⚠️ WARNING") or line:match("^%s*%- ❌ ERROR") then
      local where = check .. "/" .. section
      if not is_accepted(where, line) then
        problems[#problems + 1] = ("%s: %s"):format(where, vim.trim(line))
      end
    end
  end
  eq(problems, {})
end

return T
