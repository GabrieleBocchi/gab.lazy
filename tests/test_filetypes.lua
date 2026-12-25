local h = require("tests.helpers")
local eq = MiniTest.expect.equality

-- File, expected filetype, LSP servers that must attach. Each filetype outside no_parser must have a parser.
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
  { "sql/query.sql", "sql", {} },
}

local no_parser = { spec = true, systemd = true }

-- The formatters and linters that would run on the buffer, without their executable.
local function missing_tools(child)
  return child.lua_get([[(function()
    local ret = {}
    local conform = require("conform")
    for _, name in ipairs(conform.list_formatters_for_buffer(0)) do
      local info = conform.get_formatter_info(name, 0)
      if not info.available and info.available_msg ~= "Condition failed" then
        ret[#ret + 1] = name .. ": " .. tostring(info.available_msg)
      end
    end
    local lint = require("lint")
    local names = vim.list_extend({}, lint._resolve_linter_by_ft(vim.bo.filetype))
    vim.list_extend(names, lint.linters_by_ft["*"] or {})
    local ctx = { filename = vim.api.nvim_buf_get_name(0) }
    ctx.dirname = vim.fs.dirname(ctx.filename)
    for _, name in ipairs(names) do
      local linter = lint.linters[name]
      if type(linter) == "function" then
        linter = linter()
      end
      if not linter then
        ret[#ret + 1] = name .. ": not found"
      elseif not (linter.condition and not linter.condition(ctx)) then
        local cmd = type(linter.cmd) == "function" and linter.cmd() or linter.cmd
        if vim.fn.executable(cmd) == 0 then
          ret[#ret + 1] = name .. ": " .. tostring(cmd) .. " not found"
        end
      end
    end
    return ret
  end)()]])
end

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
    eq(missing_tools(child), {})
    eq(h.errors(child), {})
  end
end

-- The servers whose filetypes lang.lua sets: they must not miss a known filetype of the upstream list.
T["LSP filetype lists miss no upstream filetype"] = function()
  child.lua([[require("lazy").load({ plugins = { "nvim-lspconfig" } })]])
  eq(
    child.lua_get([[vim.iter({ "clangd", "vtsls", "yamlls" }):fold({}, function(acc, server)
      local file = vim.iter(vim.api.nvim_get_runtime_file("lsp/" .. server .. ".lua", true)):find(function(f)
        return f:find("/nvim%-lspconfig/")
      end)
      local known = vim.filetype._get_known_filetypes()
      for _, ft in ipairs(dofile(file).filetypes) do
        if known[ft] and not vim.list_contains(vim.lsp.config[server].filetypes, ft) then
          acc[#acc + 1] = server .. ": " .. ft
        end
      end
      return acc
    end)]]),
    {}
  )
end

T["filetype detection"] = function()
  local cases = {
    ["/p/docker-compose.yml"] = "yaml.docker-compose",
    ["/p/docker-compose.prod.yaml"] = "yaml.docker-compose",
    ["/p/compose.override.yml"] = "yaml.docker-compose",
    ["/p/composer.yaml"] = "yaml",
    ["/p/compose.yml"] = "yaml.docker-compose",
    ["/r/playbook-infra/docker-compose.yml"] = "yaml.docker-compose",
    ["/r/playbook-infra/compose.override.yml"] = "yaml.docker-compose",
    ["/x/tasks/docker-compose.yml"] = "yaml.docker-compose",
    ["/r/conf/systemd/glpi.container"] = "systemd",
    ["/p/chart/templates/tasks/build.yaml"] = "helm",
    ["/p/doc.pod"] = "pod",
    ["/h/.config/containers/systemd/web.pod"] = "systemd",
    ["/h/.config/containers/systemd/web.volume"] = "systemd",
  }
  local got = child.lua_get(
    [[vim.iter(...):fold({}, function(acc, name)
    acc[name] = vim.filetype.match({ filename = name }) or "none"
    return acc
  end)]],
    { vim.tbl_keys(cases) }
  )
  eq(got, cases)
end

T["Tekton tasks in subdirectories are YAML"] = function()
  local file = vim.fn.tempname() .. "/tasks/build/task.yaml"
  vim.fn.mkdir(vim.fs.dirname(file), "p")
  vim.fn.writefile({ "apiVersion: tekton.dev/v1", "kind: Task" }, file)
  child.cmd("edit " .. file)
  eq(child.bo.filetype, "yaml")
end

T["Copilot does not attach to secret files"] = function()
  local secrets = {
    "/h/.ssh/id_ed25519",
    "/h/.aws/credentials",
    "/h/.kube/config",
    "/p/prod.kubeconfig",
    "/h/.config/gh/hosts.yml",
    "/h/.config/gcloud/legacy_credentials/u/adc.json",
    "/h/.config/sops/age/keys.txt",
    "/h/.local/share/opencode/account.json",
    "/h/.netrc",
    "/h/.git-credentials",
    "/h/.claude/.credentials.json",
    "/h/.s3cfg",
    "/h/.my.cnf",
    "/p/.env",
    "/p/.env.local",
    "/p/prod.env",
    "/p/docker/db.env",
    "/p/.secrets/db.txt",
    "/p/secrets.json",
    "/p/.streamlit/secrets.toml",
    "/p/k8s/db-secret.yaml",
    "/p/application_default_credentials.json",
    "/p/client_secret_123.json",
    "/p/tls.pem",
    "/p/tls.key",
    "/p/store.jks",
    "/p/prod.tfvars",
    "/p/prod.tfvars.json",
    "/p/terraform.tfstate.backup",
    "/h/.config/containers/auth.json",
    "/h/.azure/accessTokens.json",
    "/h/.config/chezmoi/key.txt",
    "/p/.vault_pass",
    "/h/.terraformrc",
    "/h/.dotfiles/home/private_dot_config/app.toml",
    "/h/.dotfiles/home/dot_config/private_app.toml",
    "/h/.local/share/chezmoi/private_dot_netrc",
    "/h/.dotfiles/home/exact_private_dot_ssh/config",
    "/h/.dotfiles/home/dot_config/encrypted_private_token.age",
    "/p/kubeconfig",
    "/p/prod.kubeconfig.yaml",
    "/p/.envrc",
    "/p/.dev.vars",
    "/p/values.secret.yaml",
    "/h/.cargo/credentials.toml",
    "/h/.terraform.d/credentials.tfrc.json",
    "/etc/wireguard/wg0.conf",
    "/h/.ssh/config.example",
  }
  local code = {
    "/p/main.py",
    "/p/id_generator.py",
    "/p/bin/id_lookup",
    "/p/keyboard.lua",
    "/p/environment.ts",
    "/p/src/private_api.go",
    "/p/lib/encrypted_field.py",
    "/p/i18n/authors.json",
    "/p/botocore/credentials.py",
    "/p/oauth2/google/credentials.go",
    "/p/pkg/secrets/store.go",
    "/p/pkg/secret.go",
    "/p/pkg/gcloud/client.go",
    "/p/.github/workflows/detect-secrets.yml",
    "/p/.env.example",
    "/p/packages/opencode/package.json",
    "/p/pkg/kubeconfig/kubeconfig.go",
    "/p/internal/kubeconfig_test.go",
    "/p/docs/kubeconfig.md",
    "/p/id_rsa_parser.go",
    "/p/x.tfstate_reader.go",
    "/p/cmd/get-credentials",
    "/p/scripts/rotate_credentials",
    "/h/.dotfiles/scripts/check_private_ip.sh",
    "/p/templates/monitoring-kubeconfig.yaml.j2",
    "/p/src/i18n/en/auth.json",
    "/p/chart/templates/secret.yaml",
  }
  child.lua([[require("lazy").load({ plugins = { "nvim-lspconfig" } })]])
  local attached = child.lua_get(
    [[vim.iter(...):fold({}, function(acc, name)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_name(buf, name)
    vim.lsp.config.copilot.root_dir(buf, function()
      acc[#acc + 1] = name
    end)
    return acc
  end)]],
    { vim.list_extend(vim.list_slice(secrets), code) }
  )
  eq(attached, code)
end

T["Copilot skips files that only the owner can read, and has no workspace outside git"] = function()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  local private, public = dir .. "/private.py", dir .. "/public.py"
  vim.fn.writefile({ "x = 1" }, private)
  vim.fn.writefile({ "x = 1" }, public)
  vim.uv.fs_chmod(private, tonumber("600", 8))
  child.cmd("edit " .. public)
  eq(h.wait(child, "#vim.lsp.get_clients({ bufnr = 0, name = 'copilot' }) > 0", 30000), true)
  eq(child.lua_get("vim.lsp.get_clients({ bufnr = 0, name = 'copilot' })[1].workspace_folders"), vim.NIL)
  local attached = child.lua_get(
    [[(function(name)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_name(buf, name)
    local ok = false
    vim.lsp.config.copilot.root_dir(buf, function()
      ok = true
    end)
    return ok
  end)(...)]],
    { private }
  )
  eq(attached, false)
end

T["Copilot detaches when a buffer gets a secret name, and keeps its sign-in command"] = function()
  child.cmd("edit " .. h.fixtures .. "/python/main.py")
  eq(h.wait(child, "#vim.lsp.get_clients({ bufnr = 0, name = 'copilot' }) > 0", 30000), true)
  eq(child.fn.exists(":LspCopilotSignIn"), 2)
  child.cmd("file " .. vim.fn.tempname() .. "/.env")
  eq(h.wait(child, "#vim.lsp.get_clients({ bufnr = 0, name = 'copilot' }) == 0"), true)
end

T["Copilot attaches to code but not to secret files"] = function()
  child.cmd("edit " .. h.fixtures .. "/python/main.py")
  eq(h.wait(child, "#vim.lsp.get_clients({ bufnr = 0, name = 'copilot' }) > 0", 30000), true)
  -- root_dir runs in the FileType event, and only on_dir would start the server later.
  child.cmd("edit " .. h.fixtures .. "/python/.env")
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
