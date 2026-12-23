vim.g.lazyvim_picker = "snacks"
vim.g.lazyvim_python_lsp = "basedpyright"
-- Most repos do not use prettier: it must not rewrite their YAML, JSON and Markdown on save.
vim.g.lazyvim_prettier_needs_config = true

-- Same default as the .editorconfig of the projects; a project .editorconfig overrides it.
vim.opt.shiftwidth = 4
vim.opt.tabstop = 4
-- Follows textwidth, which .editorconfig sets from max_line_length.
vim.opt.colorcolumn = "+1"

-- No plugin uses the remote plugin providers.
vim.g.loaded_node_provider = 0
vim.g.loaded_perl_provider = 0
vim.g.loaded_python3_provider = 0
vim.g.loaded_ruby_provider = 0

vim.filetype.add({
  -- Podman quadlet units, which Neovim does not detect.
  extension = { container = "systemd", kube = "systemd", network = "systemd", pod = "systemd", volume = "systemd" },
  -- The docker-compose LSP server attaches only to this filetype, which Neovim does not set.
  pattern = {
    -- nvim-ansible marks every tasks/*.yaml as Ansible, Tekton tasks too. A different key on
    -- purpose: the same key would replace the entry of nvim-ansible.
    [".*/tasks/[^/]+%.ya?ml"] = {
      function(_, buf)
        for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, 20, false)) do
          if line:match("^apiVersion:") then
            return "yaml"
          end
        end
      end,
      { priority = 10 },
    },
  },
  filename = {
    ["compose.yaml"] = "yaml.docker-compose",
    ["compose.yml"] = "yaml.docker-compose",
    ["docker-compose.yaml"] = "yaml.docker-compose",
    ["docker-compose.yml"] = "yaml.docker-compose",
  },
})
vim.treesitter.language.register("yaml", "yaml.docker-compose")
