local h = require("tests.helpers")
local eq = MiniTest.expect.equality

-- File, expected filetype, LSP servers that must attach. Each server must also have its parser.
local cases = {
  { "python/main.py", "python", { "basedpyright", "ruff" } },
  { "lua/init.lua", "lua", { "lua_ls" } },
  { "yaml/config.yaml", "yaml", { "yamlls" } },
  { "ansible/roles/web/tasks/main.yml", "yaml.ansible", { "ansiblels" } },
  { "json/data.json", "json", { "jsonls" } },
  { "toml/config.toml", "toml", { "tombi" } },
  { "tekton/tasks/build.yaml", "yaml", { "yamlls" } },
  { "shell/run.sh", "sh", { "bashls" } },
  { "docker/Dockerfile", "dockerfile", { "dockerls" } },
  { "go/main.go", "go", { "gopls" } },
  { "rust/src/main.rs", "rust", { "rust-analyzer" } },
  { "typescript/index.ts", "typescript", { "vtsls" } },
  { "vue/App.vue", "vue", { "vue_ls" } },
  { "php/index.php", "php", { "phpactor" } },
  { "markdown/README.md", "markdown", { "marksman" } },
  { "terraform/main.tf", "terraform", { "terraformls" } },
  { "helm/chart/templates/configmap.yaml", "helm", { "helm_ls" } },
  { "c/main.c", "c", { "clangd" } },
  { "spec/fixture.spec", "spec", { "rpmspec" } },
  { "quadlet/web.container", "systemd", { "systemd_lsp" } },
  { "just/justfile", "just", { "just" } },
  { "compose/compose.yaml", "yaml.docker-compose", { "docker_compose_language_service", "yamlls" } },
  { "typst/main.typ", "typst", { "tinymist" } },
}

-- Filetypes without a treesitter parser: Vim syntax highlights them.
local no_parser = { spec = true, systemd = true }

local child = h.child()
local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      child.setup()
    end,
    post_once = child.stop,
  },
})

for _, case in ipairs(cases) do
  local file, ft, servers = case[1], case[2], case[3]
  T[file] = function()
    child.cmd("edit " .. h.fixtures .. "/" .. file)
    eq(child.bo.filetype, ft)
    if not no_parser[ft] then
      eq(h.wait(child, "vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil"), true)
    end
    for _, server in ipairs(servers) do
      local expr = ("#vim.lsp.get_clients({ bufnr = 0, name = %q }) > 0"):format(server)
      if not h.wait(child, expr, 30000) then
        error(("LSP server `%s` did not attach to %s"):format(server, file))
      end
    end
    eq(h.errors(child), {})
  end
end

T["Copilot attaches to code but not to secret files"] = function()
  child.cmd("edit " .. h.fixtures .. "/python/main.py")
  eq(h.wait(child, "#vim.lsp.get_clients({ bufnr = 0, name = 'copilot' }) > 0", 30000), true)
  child.cmd("edit " .. h.fixtures .. "/python/.env")
  vim.wait(3000)
  eq(child.lua_get("#vim.lsp.get_clients({ bufnr = 0, name = 'copilot' })"), 0)
end

-- `git commit` with commit.verbose opens a buffer with a diff, where mismatched queries used to fail.
T["gitcommit with a verbose diff"] = function()
  child.cmd("edit " .. h.fixtures .. "/gitcommit/COMMIT_EDITMSG")
  eq(child.bo.filetype, "gitcommit")
  eq(h.wait(child, "vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil"), true)
  child.cmd("redraw")
  eq(h.errors(child), {})
end

return T
