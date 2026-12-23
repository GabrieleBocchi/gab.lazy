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
      -- The defaults list 12 CLIs, and the health check warns for each one that is not installed.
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
            local name = vim.api.nvim_buf_get_name(bufnr)
            for _, pattern in ipairs({ "/%.env[^/]*$", "/%.?secrets/", "/private_", "/%.ssh/", "/%.gnupg/" }) do
              if name:find(pattern) then
                return
              end
            end
            on_dir(vim.fs.root(bufnr, ".git") or vim.uv.cwd())
          end,
        },
      },
    },
  },
}
