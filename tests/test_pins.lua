local h = require("tests.helpers")
local eq = MiniTest.expect.equality

local child = h.child()
local T = MiniTest.new_set({
  hooks = {
    pre_once = function()
      child.setup()
      child.lua([[
        _G.repo_of = function(url)
          return url:match("^https://github%.com/(.-)%.git$") or url:match("^https://github%.com/(.-)/?$")
        end
      ]])
    end,
    post_once = child.stop,
  },
})

T["every plugin has a pin"] = function()
  eq(
    child.lua_get([[vim.tbl_filter(function(name)
      local p = require("lazy.core.config").plugins[name]
      return not require("gab.versions").plugins[repo_of(p.url)]
    end, vim.tbl_keys(require("lazy.core.config").plugins))]]),
    {}
  )
end

T["every pin is used"] = function()
  eq(
    child.lua_get([[vim.tbl_filter(function(repo)
      for _, p in pairs(require("lazy.core.config").plugins) do
        if repo_of(p.url) == repo then return false end
      end
      return true
    end, vim.tbl_keys(require("gab.versions").plugins))]]),
    {}
  )
end

T["every plugin is installed at its pinned commit"] = function()
  eq(
    child.lua_get([[vim.iter(require("lazy.core.config").plugins):map(function(name, p)
      local pin = require("gab.versions").plugins[repo_of(p.url)]
      local info = require("lazy.manage.git").info(p.dir)
      if not pin or not info or info.commit ~= pin.commit then return name end
    end):totable()]]),
    {}
  )
end

T["every tag pin has the commit of its tag"] = function()
  eq(
    child.lua_get([[vim.iter(require("lazy.core.config").plugins):map(function(name, p)
      local pin = require("gab.versions").plugins[repo_of(p.url)]
      if pin and pin.tag then
        local out = vim.fn.system({ "git", "-C", p.dir, "rev-parse", pin.tag .. "^{commit}" })
        if vim.trim(out) ~= pin.commit then return name end
      end
    end):totable()]]),
    {}
  )
end

T["every requested Mason package has a pin and the pinned version"] = function()
  child.lua([[require("lazy").load({ plugins = { "mason.nvim", "nvim-lspconfig", "nvim-dap" } })]])
  h.wait(child, "require('gab.pins').busy == 0", 60000)
  eq(
    child.lua_get([[vim.iter(vim.tbl_keys(require("gab.pins").requested)):filter(function(name)
      if name == "tree-sitter-cli" then return false end
      local pin = require("gab.versions").mason[name]
      return not pin or require("mason-registry").get_package(name):get_installed_version() ~= pin.version
    end):totable()]]),
    {}
  )
end

T["every Mason pin is requested"] = function()
  child.lua([[require("lazy").load({ plugins = { "mason.nvim", "nvim-lspconfig", "nvim-dap" } })]])
  eq(
    child.lua_get([[vim.tbl_filter(function(name)
      return name ~= "tree-sitter-cli" and not require("gab.pins").requested[name]
    end, vim.tbl_keys(require("gab.versions").mason))]]),
    {}
  )
end

-- Renovate finds the pins with the regexes of renovate.json, which need one entry per line.
T["versions.lua has one entry per line in the format of renovate.json"] = function()
  local versions = dofile(h.root .. "/lua/gab/versions.lua")
  local text = table.concat(vim.fn.readfile(h.root .. "/lua/gab/versions.lua"), "\n")
  local function count(pattern)
    local n = 0
    for _ in text:gmatch(pattern) do
      n = n + 1
    end
    return n
  end
  local tracked = vim.tbl_count(vim.tbl_filter(function(pin)
    return pin.datasource ~= nil
  end, versions.mason))
  local plugins = vim.tbl_count(versions.plugins) + vim.tbl_count(versions.tests)
  eq(
    count('%["[^"]+"%] = { tag = "[^"]+", commit = "%x+"') + count('%["[^"]+"%] = { branch = "[^"]+", commit = "%x+"'),
    plugins
  )
  eq(count('%["[^"]+"%] = { datasource = "[^"]+", package = "[^"]+", version = "[^"]+"'), tracked)
  eq(count('mason_registry = "[^"]+"'), 1)
end

return T
