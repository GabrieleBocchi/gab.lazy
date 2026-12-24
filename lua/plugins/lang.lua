return {
  {
    "nvim-treesitter/nvim-treesitter",
    opts = {
      ensure_installed = {
        "editorconfig",
        "ini",
        "jinja",
        "jinja_inline",
        "just",
        "make",
        "phpdoc",
        "requirements",
        "rst",
      },
    },
  },

  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        -- Without the filetypes that Neovim does not know (c.doxygen, javascript.jsx, yaml.gitlab …).
        clangd = { filetypes = { "c", "cpp", "objc", "objcpp", "cuda" } },
        vtsls = { filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact", "vue" } },
        yamlls = {
          filetypes = { "yaml", "yaml.docker-compose", "yaml.helm-values" },
          -- The schema of Ansible task files matches **/tasks/*.yml, and Tekton tasks too.
          before_init = function(_, config)
            config.settings.yaml.schemas = vim.tbl_deep_extend(
              "force",
              config.settings.yaml.schemas or {},
              require("schemastore").yaml.schemas({ ignore = { "Ansible Tasks File" } })
            )
          end,
          settings = { yaml = { format = { enable = false } } },
        },
        basedpyright = {
          settings = {
            basedpyright = {
              -- ruff organizes the imports.
              disableOrganizeImports = true,
              analysis = {
                -- For files without a pyproject config; the default "recommended" is noisy.
                typeCheckingMode = "standard",
                inlayHints = { variableTypes = false, genericTypes = false },
              },
            },
          },
        },
        gopls = {
          settings = {
            gopls = {
              hints = {
                assignVariableTypes = false,
                compositeLiteralFields = false,
                compositeLiteralTypes = false,
                rangeVariableTypes = false,
              },
            },
          },
        },
        -- Like YAML: format JSON only with the formatter of the project, so the diffs stay small.
        jsonls = { settings = { json = { format = { enable = false } } } },
        -- taplo is deprecated in favour of tombi.
        taplo = { enabled = false },
        tombi = {},
        ["*"] = {
          keys = {
            -- LazyVim maps it to vim.lsp.codelens.refresh, deprecated in Neovim 0.13.
            {
              "<leader>cC",
              function()
                vim.lsp.codelens.enable(not vim.lsp.codelens.is_enabled({ bufnr = 0 }), { bufnr = 0 })
              end,
              desc = "Toggle Codelens",
              has = "codeLens",
            },
          },
        },
        just = {},
        rpmspec = {},
        systemd_lsp = {},
      },
    },
  },

  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      -- Tools that LazyVim configures but does not install: grug-far uses ast-grep, the dap configs run
      -- debugpy and php-debug-adapter, typst uses typstyle. tree-sitter-cli also for scripts/pin, which
      -- does not load nvim-treesitter. The others are for the formatters and linters below.
      vim.list_extend(opts.ensure_installed, {
        "actionlint",
        "ast-grep",
        "codespell",
        "debugpy",
        "hclfmt",
        "php-debug-adapter",
        "phpstan",
        "tree-sitter-cli",
        "typstyle",
        "yamllint",
      })
      -- Nothing runs them: phpstan replaces phpcs, and no linter uses tflint.
      opts.ensure_installed = vim.tbl_filter(function(name)
        return name ~= "phpcs" and name ~= "tflint"
      end, opts.ensure_installed)
    end,
  },

  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        -- terragrunt.hcl and root.hcl, with a pinned formatter instead of the packer of the system.
        hcl = { "hcl" },
        -- fish is not installed.
        fish = vim.NIL,
      },
      formatters = {
        -- Without a project config it would apply @PSR12 to code that does not follow it.
        php_cs_fixer = {
          condition = function(_, ctx)
            return vim.fs.root(ctx.filename, { ".php-cs-fixer.php", ".php-cs-fixer.dist.php" }) ~= nil
          end,
        },
      },
    },
  },

  {
    "mfussenegger/nvim-lint",
    opts = {
      linters_by_ft = {
        php = { "phpstan" },
        yaml = { "actionlint", "yamllint" },
        -- ansible-lint, through ansiblels, runs the yamllint rules already.
        ["yaml.ansible"] = {},
        -- terraform-ls validates; terraform validate fails on modules that are not initialized.
        terraform = vim.NIL,
        tf = vim.NIL,
        -- fish is not installed.
        fish = vim.NIL,
        ["*"] = { "codespell" },
      },
      linters = {
        -- Not on terminals, help pages and plugin buffers.
        codespell = {
          condition = function()
            return vim.bo.buftype == ""
          end,
        },
        actionlint = {
          condition = function(ctx)
            return ctx.filename:find("/%.github/workflows/") ~= nil
          end,
        },
        yamllint = {
          condition = function(ctx)
            return vim.fs.root(ctx.filename, { ".yamllint", ".yamllint.yaml", ".yamllint.yml" }) ~= nil
          end,
        },
        phpstan = {
          condition = function(ctx)
            return vim.fs.root(ctx.filename, { "phpstan.neon", "phpstan.neon.dist" }) ~= nil
          end,
        },
      },
    },
  },

  -- Math rendering needs utftex or latex2text, and the Markdown here has no LaTeX.
  { "MeanderingProgrammer/render-markdown.nvim", opts = { latex = { enabled = false } } },

  -- The extra has no opts, so lazy.nvim never calls setup(). Concealing templates is experimental.
  { "qvalentin/helm-ls.nvim", opts = { conceal_templates = { enabled = false } } },

  -- Its ftdetect sets yaml.ansible, so the ft = "yaml" of the extra never loads it on playbooks.
  { "mfussenegger/nvim-ansible", ft = { "yaml.ansible" } },

  -- Removed upstream, but the clangd extra still passes it.
  {
    "p00f/clangd_extensions.nvim",
    opts = function(_, opts)
      opts.inlay_hints = nil
    end,
  },
}
