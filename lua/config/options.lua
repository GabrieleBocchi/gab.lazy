vim.g.lazyvim_picker = "snacks"
vim.g.lazyvim_python_lsp = "basedpyright"
-- Prettier must not rewrite the YAML, JSON and Markdown of projects that do not use it.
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
  -- Podman quadlets outside containers/systemd/, where Neovim detects them already.
  extension = { container = "systemd", kube = "systemd", network = "systemd", volume = "systemd" },
  pattern = {
    -- nvim-ansible marks every tasks/*.yaml as Ansible, Tekton tasks too. The key differs from the
    -- one of nvim-ansible on purpose: the same key would replace it.
    [".*/tasks/.+%.ya?ml"] = {
      function(path, buf)
        if path:find("/templates/") then
          return "helm"
        end
        for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, 20, false)) do
          if line:match("^apiVersion:") then
            return "yaml"
          end
        end
      end,
      { priority = 10 },
    },
    -- The docker-compose LSP server attaches only to this filetype, which Neovim does not set. The
    -- priority wins over the patterns of nvim-ansible, which match paths like playbook-x/.
    [".*/docker%-compose[%w._-]*%.ya?ml"] = { "yaml.docker-compose", { priority = 20 } },
    [".*/compose%.ya?ml"] = { "yaml.docker-compose", { priority = 20 } },
    [".*/compose%.[%w._-]+%.ya?ml"] = { "yaml.docker-compose", { priority = 20 } },
  },
})
