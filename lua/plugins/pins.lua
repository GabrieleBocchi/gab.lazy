-- Route every Mason install of LazyVim through the pinned versions of gab.versions.
local pins = require("gab.pins")

return {
  {
    "mason-org/mason.nvim",
    opts = {
      registries = { "github:mason-org/mason-registry@" .. pins.versions.mason_registry },
    },
    config = function(_, opts)
      require("mason").setup(opts)
      require("mason-registry"):on("package:install:success", function()
        vim.defer_fn(function()
          -- Starts the LSP server just installed for the current buffer.
          require("lazy.core.handler.event").trigger({ event = "FileType", buf = vim.api.nvim_get_current_buf() })
        end, 100)
      end)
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

  {
    "nvim-treesitter/nvim-treesitter",
    init = function()
      -- LazyVim installs the latest tree-sitter-cli when it is missing.
      LazyVim.treesitter.ensure_treesitter_cli = function(cb)
        pins.mason_ensure({ "tree-sitter-cli" }, function(ok)
          cb(ok, not ok and "Failed to install the pinned `tree-sitter-cli`" or nil)
        end)
      end
    end,
  },
}
