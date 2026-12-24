local pins = require("gab.pins")

-- LazyVim installs the latest tree-sitter-cli when it is missing. Set here and not in init: lazy.nvim
-- runs the build of a new nvim-treesitter before any init. LazyVim is nil until lazy.nvim installs it.
if _G.LazyVim then
  LazyVim.treesitter.ensure_treesitter_cli = function(cb)
    pins.mason_ensure({ "tree-sitter-cli" }, function(ok)
      cb(ok, not ok and "Failed to install the pinned `tree-sitter-cli`" or nil)
    end)
  end
end

return {
  {
    "mason-org/mason.nvim",
    opts = {
      registries = { "github:mason-org/mason-registry@" .. pins.versions.mason_registry },
      -- The registry is pinned: Mason downloads it again when the pin changes.
      registry_cache = { duration = 365 * 24 * 60 * 60 },
    },
    config = function(_, opts)
      require("mason").setup(opts)
      -- Enabling the server again starts it in the open buffers, now that its executable is there.
      require("mason-registry"):on(
        "package:install:success",
        vim.schedule_wrap(function(pkg)
          local server = require("mason-lspconfig.mappings").get_mason_map().package_to_lspconfig[pkg.name]
          if server and vim.lsp.is_enabled(server) then
            vim.lsp.enable(server)
          end
        end)
      )
      pins.mason_ensure(opts.ensure_installed or {})
    end,
  },

  {
    "mason-org/mason-lspconfig.nvim",
    config = function()
      pins.wrap_setup("mason-lspconfig", function()
        return require("mason-lspconfig.mappings").get_mason_map().lspconfig_to_package
      end)
    end,
  },
}
