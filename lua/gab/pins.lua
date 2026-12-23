local M = {}

M.versions = require("gab.versions")

-- Mason packages that the config asked for in this session, for `scripts/pin` and the tests.
---@type table<string, true>
M.requested = {}

-- Number of `mason_ensure` calls still running, so a headless sync can wait for them.
M.busy = 0

local function notify(msg, level)
  vim.schedule(function()
    vim.notify(msg, level or vim.log.levels.INFO, { title = "Pins" })
  end)
end

---@param repo string
function M.url(repo)
  return "https://github.com/" .. repo .. ".git"
end

-- Clones lazy.nvim at its pinned commit, so not even the plugin manager follows a branch.
function M.bootstrap()
  local pin = M.versions.plugins["folke/lazy.nvim"]
  local path = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
  if not vim.uv.fs_stat(path) then
    local out = vim.fn.system({ "git", "clone", "--filter=blob:none", M.url("folke/lazy.nvim"), path })
    if vim.v.shell_error == 0 then
      out = vim.fn.system({ "git", "-C", path, "checkout", "--quiet", pin.commit })
    end
    if vim.v.shell_error ~= 0 then
      vim.fn.delete(path, "rf")
      vim.api.nvim_echo({ { "Failed to clone lazy.nvim:\n", "ErrorMsg" }, { out, "WarningMsg" } }, true, {})
      os.exit(1)
    end
  end
  vim.opt.rtp:prepend(path)
end

-- Spec fragments that set the pinned commit. They come last in the spec, so they win over the
-- `version` and `branch` of LazyVim, and they are optional: a pin alone does not add a plugin.
---@return LazyPluginSpec[]
function M.spec()
  local specs = {}
  for repo, pin in pairs(M.versions.plugins) do
    specs[#specs + 1] = {
      repo,
      name = pin.name,
      optional = true,
      branch = pin.branch,
      tag = pin.tag,
      commit = pin.commit,
      version = false,
    }
  end
  return specs
end

---@param pkg Package
---@param version string
---@param cb fun(ok: boolean)
local function install(pkg, version, cb)
  if pkg:is_installing() then
    pkg:once("install:success", function()
      cb(true)
    end)
    pkg:once("install:failed", function()
      cb(false)
    end)
    return
  end
  notify(("Installing `%s@%s`"):format(pkg.name, version))
  pkg:install({ version = version }, function(ok, err)
    if not ok then
      notify(("Failed to install `%s@%s`: %s"):format(pkg.name, version, tostring(err)), vim.log.levels.ERROR)
    end
    cb(ok)
  end)
end

-- Installs Mason packages at their pinned version, and reinstalls them when the pin changes.
-- A package without a pin is not installed: `scripts/pin` adds it.
---@param names string[]
---@param cb? fun(ok: boolean)
function M.mason_ensure(names, cb)
  for _, name in ipairs(names) do
    M.requested[name] = true
  end
  if vim.g.gab_pins_dry_run then
    return
  end
  cb = cb and vim.schedule_wrap(cb) or function() end
  M.busy = M.busy + 1
  local mr = require("mason-registry")
  mr.refresh(function()
    local pending, all_ok = 1, true
    local function done(ok)
      all_ok = all_ok and ok
      pending = pending - 1
      if pending == 0 then
        M.busy = M.busy - 1
        M.ok = M.ok ~= false and all_ok
        cb(all_ok)
      end
    end
    for _, name in ipairs(names) do
      local pin = M.versions.mason[name]
      local found, pkg = pcall(mr.get_package, name)
      if not pin then
        notify(("Mason package `%s` has no pin: run `scripts/pin`"):format(name), vim.log.levels.WARN)
        all_ok = false
      elseif not found then
        notify(("Mason package `%s` is not in the registry"):format(name), vim.log.levels.ERROR)
        all_ok = false
      elseif pkg:get_installed_version() ~= pin.version then
        pending = pending + 1
        install(pkg, pin.version, done)
      end
    end
    done(true)
  end)
end

-- Makes `setup()` of a mason-* bridge install its `ensure_installed` at the pinned versions,
-- instead of letting the bridge install the latest ones.
---@param module string
---@param mapping fun(): table<string, string> bridge name to Mason package name
function M.wrap_setup(module, mapping)
  local mod = require(module)
  local setup = mod.setup
  mod.setup = function(opts)
    opts = opts or {}
    local packages = mapping()
    M.mason_ensure(vim.tbl_map(function(name)
      return packages[name] or name
    end, opts.ensure_installed or {}))
    opts.ensure_installed = {}
    return setup(opts)
  end
end

-- Installs everything at the pinned versions and waits: plugins, Mason packages and treesitter parsers.
-- For headless runs: `nvim --headless "+lua require('gab.pins').sync()"`. It exits with 1 on failure.
function M.sync()
  local timeout = 30 * 60 * 1000
  require("lazy").sync({ wait = true, show = false })
  require("lazy").load({ plugins = { "mason.nvim", "nvim-lspconfig", "nvim-dap" } })
  local ok = vim.wait(timeout, function()
    return M.busy == 0
  end, 200)
  ok = ok and M.ok ~= false

  -- Packages that lost their pin, e.g. after an extra was removed.
  for _, pkg in ipairs(require("mason-registry").get_installed_packages()) do
    if not M.versions.mason[pkg.name] then
      pkg:uninstall()
    end
  end

  local done, ts_ok = false, false
  LazyVim.treesitter.ensure_treesitter_cli(function(cli_ok)
    if not cli_ok then
      done = true
      return
    end
    local TS = require("nvim-treesitter")
    TS.install(LazyVim.opts("nvim-treesitter").ensure_installed or {}, { summary = true }):await(function(err)
      TS.update(nil, { summary = true }):await(function(err2)
        ts_ok = not err and not err2
        done = true
      end)
    end)
  end)
  ok = vim.wait(timeout, function()
    return done
  end, 200) and ts_ok and ok

  vim.cmd(ok and "qall!" or "cquit 1")
end

return M
