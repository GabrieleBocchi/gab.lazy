# gab.lazy

My Neovim config, based on [LazyVim](https://www.lazyvim.org/). Every plugin,
Mason package and treesitter parser is pinned to an exact version, and Renovate
updates them.

## Requirements

Neovim 0.12 or later (CI uses the version in `.github/workflows/tests.yaml`).

Mason installs the LSP servers, formatters, linters, debug adapters and the
tree-sitter CLI. These must come from the system:

| Tool                                | Used by                                           |
| ----------------------------------- | ------------------------------------------------- |
| git, curl, wget, unzip, tar, gzip   | lazy.nvim and Mason downloads                     |
| C compiler (gcc)                    | treesitter parsers                                |
| ripgrep, fd, fzf                    | snacks picker, grug-far                           |
| lazygit                             | `<leader>gg`                                      |
| gh                                  | octo.nvim, PR links in gitsigns blame             |
| Node.js and npm                     | npm Mason packages, Copilot                       |
| Python 3 with `venv`                | pypi Mason packages (basedpyright, debugpy …)     |
| Python `rpm` module (`python3-rpm`) | rpmspec LSP                                       |
| Go                                  | go Mason packages, gopls                          |
| rustup with `rust-analyzer`         | Rust: `rustup component add rust-analyzer`        |
| PHP CLI with the posix extension    | phpactor, phpstan (Fedora: `php-cli php-process`) |
| SQLite library (`libsqlite3.so.0`)  | frecency and history of the snacks picker         |
| Terraform                           | `terraform fmt` for `.tf` files                   |
| wl-clipboard (or xclip)             | system clipboard                                  |
| A Nerd Font                         | icons                                             |

Optional: Xdebug, to debug PHP. `gh auth login`, for octo.nvim.

## Install

```sh
git clone https://github.com/GabrieleBocchi/gab.lazy ~/.config/nvim
nvim --headless "+lua require('gab.pins').sync()"
```

`sync()` installs the pinned plugins, Mason packages and parsers, waits for
them, and exits with 1 on failure. Run it again after each update of the config.

## Pins

`lua/gab/versions.lua` holds every pin, one entry per line:

- Plugins: a commit, with the release tag or the branch it comes from. LazyVim
  and the plugins that LazyVim takes from releases follow tags; the others
  follow their branch.
- Mason packages: a version, and the Renovate datasource that updates it.
  Packages without a datasource (only `terraform-ls`) need a manual update.
- The Mason registry release.

Renovate opens one PR a week with all the updates (see `renovate.json`).
lazy.nvim does not check for updates, and Mason reinstalls a package when its
version is not the pinned one.

After adding or removing a plugin or a language, run `scripts/pin`. It adds the
missing pins and removes the unused ones.

## Dojo

`:Dojo` (or `<leader>h`, or `d` on the dashboard) opens a trainer for the keys
of this config: short exercises in a sandbox, grouped in chapters. Each
exercise checks the result while you type and counts the keys against a par.
Solved exercises come back for review after a few days.

| Command         | Action                                       |
| --------------- | -------------------------------------------- |
| `:Dojo`         | Dashboard with the chapters and the progress |
| `:Dojo next`    | Next exercise, or a due review               |
| `:Dojo review`  | Due reviews only                             |
| `:Dojo hint`    | A hint (the exercise then gives no stars)    |
| `:Dojo watch`   | Watch the solution                           |
| `:Dojo restart` | Start the exercise again                     |
| `:Dojo quit`    | Close the exercise                           |

In an exercise, `<leader>h` opens a menu with the same actions.

## Tests

```sh
scripts/test            # install the pins, then run the tests
scripts/test --no-sync  # run the tests only
scripts/test --no-sync tests/test_pickers.lua  # run one test file
```

The tests use [mini.test](https://github.com/nvim-mini/mini.test). They run in
`.tests/`, so they do not touch your Neovim data. They check:

- startup with no errors, the health checks with no warnings, the startup time;
- the pins: complete, used, installed, and in the format that Renovate reads;
- for each language: filetype, treesitter highlighting and the LSP servers;
- the custom keymaps;
- every Dojo solution reaches its goal within par.

`scripts/nvim` starts Neovim in the same environment, for manual checks.
