-- Folders that hold only secrets: they win over the template names below.
local secret_dirs = {
  "/%.secrets?/",
  "/%.ssh/",
  "/%.gnupg/",
  "/%.aws/",
  "/%.kube/",
  "/%.terraform%.d/",
  "/%.azure/",
  "/%.config/chezmoi/",
  "/%.config/gcloud/",
  "/%.config/sops/",
  "/%.local/share/opencode/",
  "/Bitwarden CLI/",
  "/etc/wireguard/",
}

local secret_files = {
  "/%.env%.[^/]+$",
  "%.env$",
  "/%.envrc$",
  "/%.dev%.vars$",
  "/secrets?%.ya?ml$",
  "/secrets?%.json$",
  "/secrets?%.toml$",
  "%.secrets?%.ya?ml$",
  "/[^/]*%-secret%.ya?ml$",
  "/credentials$",
  "/%.git%-credentials$",
  "/[^/]*credentials%.json$",
  "/[^/]*credentials%.toml$",
  "/[^/]*client_secret[^/]*%.json$",
  "/kubeconfig$",
  "kubeconfig%.ya?ml$",
  "%.kubeconfig$",
  "/%.docker/config%.json$",
  "/gh/hosts%.yml$",
  "/opencode/opencode%-local%.json$",
  "/%.netrc$",
  "/%.npmrc$",
  "/%.yarnrc%.yml$",
  "/%.pypirc$",
  "/%.pgpass$",
  "/%.my%.cnf$",
  "/%.s3cfg$",
  "/%.htpasswd$",
  "/%.vault%-token$",
  "/%.m2/settings%.xml$",
  "/rclone%.conf$",
  "/id_rsa$",
  "/id_ecdsa$",
  "/id_ed25519$",
  "/containers/auth%.json$",
  "/composer/auth%.json$",
  "/%.vault[_-]pass[^/]*$",
  "/%.terraformrc$",
  "%.pem$",
  "%.key$",
  "%.p12$",
  "%.pfx$",
  "%.jks$",
  "%.age$",
  "%.tfvars$",
  "%.tfvars%.json$",
  "%.tfstate$",
  "%.tfstate%.backup$",
}

-- Templates of secret files hold no secrets.
local templates = { "%.example$", "%.sample$", "%.template$", "%.dist$", "%.j2$", "/templates/[^/]+%.ya?ml$" }

local function matches(name, patterns)
  for _, pattern in ipairs(patterns) do
    if name:find(pattern) then
      return true
    end
  end
  return false
end

-- chezmoi source entries with the private_ attribute, after the attributes that come before it.
local function chezmoi_private(name)
  if not (name:find("/%.dotfiles/") or name:find("/chezmoi/")) then
    return false
  end
  for part in name:gmatch("[^/]+") do
    local rest = part
    repeat
      local prev = rest
      for _, attr in ipairs({ "create_", "modify_", "encrypted_", "remove_", "external_", "exact_" }) do
        if vim.startswith(rest, attr) then
          rest = rest:sub(#attr + 1)
        end
      end
    until rest == prev
    if vim.startswith(rest, "private_") then
      return true
    end
  end
  return false
end

-- Files that only the owner can read: decrypted temp files of pass, sops and sudoedit, private dotfiles.
local function owner_only(name)
  local stat = vim.uv.fs_stat(name)
  return stat ~= nil and stat.type == "file" and bit.band(stat.mode, 63) == 0
end

local function is_secret(name)
  if vim.fs.basename(name) == "auth.json" and vim.uv.fs_stat(vim.fs.dirname(name) .. "/composer.json") then
    return true
  end
  return matches(name, secret_dirs)
    or chezmoi_private(name)
    or owner_only(name)
    or (not matches(name, templates) and matches(name, secret_files))
end

-- root_dir does not run again for an attached client when its buffer gets a new name.
vim.api.nvim_create_autocmd("BufFilePost", {
  group = vim.api.nvim_create_augroup("gab_copilot_secrets", { clear = true }),
  callback = function(ev)
    if is_secret(vim.api.nvim_buf_get_name(ev.buf)) then
      for _, client in ipairs(vim.lsp.get_clients({ bufnr = ev.buf, name = "copilot" })) do
        vim.lsp.buf_detach_client(ev.buf, client.id)
      end
    end
  end,
})

return {
  {
    "folke/sidekick.nvim",
    keys = {
      {
        "<leader>ac",
        function()
          require("sidekick.cli").toggle({ name = "claude", focus = true })
        end,
        desc = "Sidekick Claude",
      },
    },
    config = function(_, opts)
      require("sidekick").setup(opts)
      -- The health check warns for every listed CLI that is not installed. `false` in opts does not
      -- remove a tool: sidekick merges it.
      local tools = require("sidekick.config").cli.tools
      for name in pairs(tools) do
        if name ~= "claude" and name ~= "opencode" then
          tools[name] = nil
        end
      end
    end,
  },

  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        copilot = {
          -- Keeps secrets away from Copilot: the server does not attach when on_dir is not called.
          root_dir = function(bufnr, on_dir)
            if is_secret(vim.api.nvim_buf_get_name(bufnr)) then
              return
            end
            -- Outside a git repo the server gets no workspace, as upstream: the cwd can be $HOME.
            on_dir(vim.fs.root(bufnr, ".git"))
          end,
        },
      },
    },
  },
}
