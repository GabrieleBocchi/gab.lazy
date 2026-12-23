-- Run through `scripts/pin`. It loads the config, so lazy.nvim has installed every plugin already.
local Config = require("lazy.core.config")
local Git = require("lazy.manage.git")
local pins = require("gab.pins")

local versions = vim.deepcopy(pins.versions)
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local file = root .. "/lua/gab/versions.lua"
local log = {} ---@type string[]

local function fail(msg)
  io.stderr:write(msg .. "\n")
  vim.cmd("cquit 1")
end

---@param url string
local function repo_of(url)
  return url:match("^https://github%.com/(.-)%.git$") or url:match("^https://github%.com/(.-)/?$")
end

-- Plugins: a new pin follows what LazyVim asks for, a release tag or the head of a branch.
local used = {} ---@type table<string, true>
for _, plugin in pairs(Config.plugins) do
  local repo = repo_of(plugin.url or "")
  if not repo then
    fail(("Plugin `%s` is not on GitHub: %s"):format(plugin.name, tostring(plugin.url)))
  end
  used[repo] = true
  if not versions.plugins[repo] then
    local info = Git.info(plugin.dir)
    local target = Git.get_target(plugin)
    if not info or not target then
      fail(("Plugin `%s` is not installed"):format(plugin.name))
    end
    ---@cast info -nil
    ---@cast target -nil
    local pin = target.tag and { tag = target.tag } or { branch = target.branch or info.branch }
    pin.commit = info.commit
    if plugin.name ~= repo:match("[^/]+$") then
      pin.name = plugin.name
    end
    versions.plugins[repo] = pin
    log[#log + 1] = ("+ plugin %s %s"):format(repo, pin.tag or pin.branch)
  end
end
for repo in pairs(versions.plugins) do
  if not used[repo] then
    versions.plugins[repo] = nil
    log[#log + 1] = "- plugin " .. repo
  end
end

-- Mason: loading these plugins runs every `mason_ensure` of the config.
require("lazy").load({ plugins = { "mason.nvim", "nvim-lspconfig", "nvim-dap" } })
pins.requested["tree-sitter-cli"] = true

local datasources = {
  github = "github-releases",
  npm = "npm",
  pypi = "pypi",
  golang = "go",
  cargo = "crate",
  gem = "rubygems",
  composer = "packagist",
  nuget = "nuget",
}

local mr = require("mason-registry")
local refreshed = false
mr.refresh(function()
  refreshed = true
end)
vim.wait(60000, function()
  return refreshed
end)

for name in pairs(pins.requested) do
  if not versions.mason[name] then
    local pkg = mr.get_package(name)
    local id = pkg.spec.source.id
    local kind, path, version = id:match("^pkg:([^/]+)/([^@]+)@([^?#]+)")
    if not kind then
      fail(("Cannot read the source of Mason package `%s`: %s"):format(name, id))
    end
    path = path:gsub("%%40", "@")
    local datasource = datasources[kind]
    if kind == "github" and not pkg.spec.source.asset then
      datasource = "github-tags"
    end
    if kind == "cargo" and id:find("repository_url=", 1, true) then
      datasource = nil
    end
    local entry = datasource and { datasource = datasource, package = path, version = version } or { version = version }
    -- Renovate cannot compare date versions like 2026-12-18 by default.
    if datasource and version:match("^%d%d%d%d%-%d%d%-%d%d$") then
      entry.versioning = "regex:^(?<major>[0-9]{4})-(?<minor>[0-9]{2})-(?<patch>[0-9]{2})$"
    end
    versions.mason[name] = entry
    log[#log + 1] = ("+ mason %s %s%s"):format(name, version, datasource and "" or " (not tracked by Renovate)")
  end
end
for name in pairs(versions.mason) do
  if not pins.requested[name] then
    versions.mason[name] = nil
    log[#log + 1] = "- mason " .. name
  end
end

---@param t table
local function sorted_keys(t)
  local keys = vim.tbl_keys(t)
  table.sort(keys, function(a, b)
    return a:lower() < b:lower()
  end)
  return keys
end

---@param fields string[]
---@param entry table<string, string>
local function line(key, fields, entry)
  local parts = {}
  for _, field in ipairs(fields) do
    if entry[field] then
      parts[#parts + 1] = ("%s = %q"):format(field, entry[field])
    end
  end
  return ("    [%q] = { %s },"):format(key, table.concat(parts, ", "))
end

local out = {
  "-- Pinned versions of every plugin and Mason package.",
  "-- Renovate updates them with the regexes in renovate.json: keep one entry per line and the key order.",
  "-- `scripts/pin` adds the entries that are missing.",
  "-- stylua: ignore start",
  "return {",
  ("  mason_registry = %q,"):format(versions.mason_registry),
  "  plugins = {",
}
for _, repo in ipairs(sorted_keys(versions.plugins)) do
  out[#out + 1] = line(repo, { "tag", "branch", "commit", "name" }, versions.plugins[repo])
end
out[#out + 1] = "  },"
out[#out + 1] = "  mason = {"
for _, name in ipairs(sorted_keys(versions.mason)) do
  out[#out + 1] = line(name, { "datasource", "package", "version", "versioning" }, versions.mason[name])
end
out[#out + 1] = "  },"
out[#out + 1] = "  -- Used only by the tests."
out[#out + 1] = "  tests = {"
for _, repo in ipairs(sorted_keys(versions.tests)) do
  out[#out + 1] = line(repo, { "tag", "branch", "commit" }, versions.tests[repo])
end
out[#out + 1] = "  },"
out[#out + 1] = "}"
out[#out + 1] = "-- stylua: ignore end"

vim.fn.writefile(out, file)
io.stdout:write((#log > 0 and table.concat(log, "\n") or "All pins are up to date") .. "\n")
vim.cmd("qall!")
