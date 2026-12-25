local M = {}

M.versions = require("gab.versions")

-- Mason packages that the config asks for, even in a dry run: scripts/pin reads them.
M.requested = {}

-- sync() waits until busy is 0, then fails when ok is false.
M.busy = 0

local function notify(msg, level)
  vim.schedule(function()
    -- Headless, as in sync(), nothing shows the notifications.
    if #vim.api.nvim_list_uis() == 0 and (level or 0) >= vim.log.levels.WARN then
      io.stderr:write(msg .. "\n")
    end
    vim.notify(msg, level or vim.log.levels.INFO, { title = "Pins" })
  end)
end

function M.url(repo)
  return "https://github.com/" .. repo .. ".git"
end

function M.repo_of(url)
  return url:match("^https://github%.com/(.-)%.git$") or url:match("^https://github%.com/(.-)/?$")
end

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
      vim.api.nvim_echo({
        { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
        { out, "WarningMsg" },
        { "\nPress any key to exit..." },
      }, true, {})
      if #vim.api.nvim_list_uis() > 0 then
        vim.fn.getchar()
      end
      os.exit(1)
    end
  end
  vim.opt.rtp:prepend(path)
end

-- Last in the spec, so they win over the version and branch of LazyVim. Optional: a pin alone does not
-- add a plugin.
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

-- A package that Renovate cannot track installs the version of the pinned registry.
function M.mason_version(pkg, pin)
  if pin.registry then
    return pkg:get_latest_version()
  end
  return assert(pin.version, ("%s has no version"):format(pkg.name))
end

local function install(pkg, version, cb)
  if pkg:is_installing() then
    local fired = false
    local function once(ok)
      if fired then
        return
      end
      fired = true
      -- Another caller installed a different version.
      if ok and pkg:get_installed_version() ~= version then
        local started, err = pcall(install, pkg, version, cb)
        if not started then
          notify(("Failed to install `%s@%s`: %s"):format(pkg.name, version, err), vim.log.levels.ERROR)
          cb(false)
        end
      else
        cb(ok)
      end
    end
    pkg:once(
      "install:success",
      vim.schedule_wrap(function()
        once(true)
      end)
    )
    pkg:once(
      "install:failed",
      vim.schedule_wrap(function()
        once(false)
      end)
    )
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

-- A Python upgrade breaks the venvs of the pypi packages, which link the system python3.
local function venv_ok(pkg)
  local venv = pkg:get_install_path() .. "/venv"
  local cfg = vim.uv.fs_stat(venv .. "/pyvenv.cfg") and vim.fn.readfile(venv .. "/pyvenv.cfg") or {}
  local version, executable
  for _, line in ipairs(cfg) do
    version = version or line:match("^version%s*=%s*(%d+%.%d+)")
    executable = executable or line:match("^executable%s*=%s*(.-)%s*$")
  end
  if not version then
    return true
  end
  if executable and not vim.uv.fs_stat(executable) then
    return false
  end
  local python = vim.uv.fs_realpath(venv .. "/bin/python3")
  local found = python and vim.fs.basename(python):match("^python(%d+%.%d+)$")
  return python ~= nil and (not found or found == version)
end

function M.mason_ensure(names, cb)
  for _, name in ipairs(names) do
    M.requested[name] = true
  end
  if vim.g.gab_pins_dry_run then
    return
  end
  cb = cb and vim.schedule_wrap(cb) or function() end
  M.busy = M.busy + 1
  -- The registry has the pinned source only after the setup of mason.nvim.
  require("lazy").load({ plugins = { "mason.nvim" } })
  local mr = require("mason-registry")
  mr.refresh(vim.schedule_wrap(function(refreshed, result)
    if not refreshed then
      local reason = type(result) == "table" and table.concat(vim.tbl_map(tostring, result), "; ") or tostring(result)
      notify("Failed to refresh the Mason registry: " .. reason, vim.log.levels.ERROR)
      M.busy = M.busy - 1
      M.ok = false
      return cb(false)
    end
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
      else
        local version = M.mason_version(pkg, pin)
        if pkg:get_installed_version() ~= version or not venv_ok(pkg) then
          pending = pending + 1
          local started, err = pcall(install, pkg, version, done)
          if not started then
            notify(("Failed to install `%s@%s`: %s"):format(name, version, err), vim.log.levels.ERROR)
            done(false)
          end
        end
      end
    end
    done(true)
  end))
end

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

function M.run(fn)
  local ok = xpcall(fn, function(err)
    io.stderr:write(debug.traceback(tostring(err), 2) .. "\n")
  end)
  if not ok then
    vim.cmd("cquit 1")
  end
end

local function commits()
  local Git = require("lazy.manage.git")
  local ret = {}
  for name, plugin in pairs(require("lazy.core.config").plugins) do
    local info = Git.info(plugin.dir)
    ret[name] = info and info.commit
  end
  return ret
end

local function wait(cond, minutes)
  return vim.wait((minutes or 30) * 60 * 1000, cond, 200)
end

local function sync_plugins()
  local before = commits()
  -- sync_treesitter installs the parsers after the restart: the build of nvim-treesitter would race with it.
  -- LazyVim is nil when its first clone failed: lazy.sync installs it, and the restart loads it.
  local ts = _G.LazyVim and LazyVim.treesitter
  local build = ts and ts.build
  if ts then
    ts.build = function() end
  end
  require("lazy").sync({ wait = true, show = false })
  if ts then
    ts.build = build
  end
  for name, plugin in pairs(require("lazy.core.config").plugins) do
    for _, task in ipairs(plugin._.tasks or {}) do
      if task.name ~= "fetch" and task:has_errors() then
        error(("The %s of the plugin `%s` failed: see the lazy.nvim log above"):format(task.name, name), 0)
      end
    end
  end
  local after = commits()
  if not vim.deep_equal(before, after) then
    return true
  end
  -- A failed fetch is fine when the plugin is at its pin already, for example offline.
  for name, plugin in pairs(require("lazy.core.config").plugins) do
    local pin = M.versions.plugins[M.repo_of(plugin.url or "") or ""]
    if not after[name] or (pin and after[name] ~= pin.commit) then
      error(("The plugin `%s` is not at its pin: see the lazy.nvim log above"):format(name), 0)
    end
  end
  return false
end

-- An updated plugin can change the spec that this process has loaded already.
local function restart()
  if vim.g.gab_pins_restarted then
    error("The plugins changed again after the restart", 0)
  end
  wait(function()
    return M.busy == 0
  end)
  local code, signal
  local args = vim.list_extend(vim.list_slice(vim.v.argv, 2), { "--cmd", "let g:gab_pins_restarted = 1" })
  local handle, err = vim.uv.spawn(vim.v.progpath, { args = args, stdio = { 0, 1, 2 } }, function(c, s)
    code, signal = c, s
  end)
  if not handle then
    error("Failed to restart Neovim: " .. tostring(err), 0)
  end
  if not wait(function()
    return code ~= nil
  end, 120) then
    handle:kill("sigterm")
    error("The restarted Neovim did not finish", 0)
  end
  vim.cmd(code == 0 and signal == 0 and "qall!" or "cquit 1")
end

-- Mason cannot uninstall a package that the registry dropped: remove it and its dangling links.
local function remove_unknown(name)
  local root = vim.env.MASON
  vim.fn.delete(root .. "/packages/" .. name, "rf")
  for _, sub in ipairs({ "bin", "share", "opt" }) do
    local dir = root .. "/" .. sub
    if vim.uv.fs_stat(dir) then
      for path, type in vim.fs.dir(dir, { depth = 10 }) do
        local full = dir .. "/" .. path
        if type == "link" and not vim.uv.fs_stat(full) then
          os.remove(full)
        end
      end
    end
  end
  notify(("Removed `%s`: it is not in the registry"):format(name), vim.log.levels.WARN)
end

local function sync_mason()
  require("lazy").load({ plugins = { "mason.nvim", "nvim-lspconfig", "nvim-dap" } })
  local function idle()
    return M.busy == 0
  end
  wait(idle)
  -- Checks every package again: the plugins can be loaded already, and an early failure can be over.
  M.ok = nil
  M.mason_ensure(vim.tbl_keys(M.requested))
  local ok = wait(idle) and M.ok ~= false
  local mr = require("mason-registry")
  -- Without a loaded registry every package looks unknown: keep them all.
  if not ok or #mr.get_all_package_names() == 0 then
    return false
  end
  local pending = 0
  for _, name in ipairs(mr.get_installed_package_names()) do
    local found, pkg = pcall(mr.get_package, name)
    if not found then
      remove_unknown(name)
    elseif not M.versions.mason[name] then
      pending = pending + 1
      pkg:uninstall({}, function(success)
        ok = ok and success
        pending = pending - 1
      end)
    end
  end
  return wait(function()
    return pending == 0
  end) and ok
end

local function sync_treesitter()
  local cli_ok
  LazyVim.treesitter.ensure_treesitter_cli(function(ok)
    cli_ok = ok
  end)
  if not wait(function()
    return cli_ok ~= nil
  end) or not cli_ok then
    return false
  end
  local TS = require("nvim-treesitter")
  local timeout = 30 * 60 * 1000
  local ok, installed = TS.install(LazyVim.opts("nvim-treesitter").ensure_installed or {}, { summary = true })
    :pwait(timeout)
  local ok2, updated = TS.update(nil, { summary = true }):pwait(timeout)
  for _, err in ipairs({ not ok and installed, not ok2 and updated }) do
    if err then
      io.stderr:write(tostring(err) .. "\n")
    end
  end
  return ok and installed == true and ok2 and updated == true
end

function M.sync()
  M.run(function()
    if sync_plugins() then
      return restart()
    end
    local ok = sync_mason()
    ok = sync_treesitter() and ok
    vim.cmd(ok and "qall!" or "cquit 1")
  end)
end

return M
