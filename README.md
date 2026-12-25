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
| ripgrep, fd                         | snacks picker, grug-far                           |
| fzf                                 | the LazyVim health check                          |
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

Optional: Xdebug, to debug PHP. `gh auth login`, for octo.nvim. The `claude`
or `opencode` CLI, for the AI keys under `<leader>a`.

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
  A package without a datasource (only `terraform-ls`) installs the version
  of the pinned registry, so it moves with the registry.
- The Mason registry release.

Renovate opens one PR a week with all the updates (see `renovate.json`).
lazy.nvim does not check for updates, and Mason reinstalls a package when its
version is not the pinned one.

After adding or removing a plugin or a language, run `scripts/pin`. It adds the
missing pins and removes the unused ones.

## Dojo

`:Dojo` (or `<leader>h`, or `d` on the dashboard) opens a trainer for the keys
of this config: short exercises in a sandbox, grouped in chapters from the
basic Vim keys to the LSP, git, tests and the debugger. Each exercise checks the
result while you type and counts the keys against a par. The result shows your
keys next to the best solution, and a coach gives tips for slow habits. Solved
exercises come back for review with a new text: soon after a poor run, later
after a fast run with three stars. Each belt needs the exams of its chapters,
from Yellow (basics) to Black (debug and langs).

| Command          | Action                                                |
| ---------------- | ----------------------------------------------------- |
| `:Dojo`          | Dashboard: the practice of the day, the chapters      |
| `:Dojo next`     | Next exercise                                         |
| `:Dojo start`    | Find an exercise, with a preview                      |
| `:Dojo practice` | Reviews, a new one, weak spots; then the rest of them |
| `:Dojo exam`     | Exam of a chapter: five exercises, against the clock  |
| `:Dojo ghost`    | Race against your best run of the exercise            |
| `:Dojo stats`    | Practice days, chapters, exam records, weak spots     |
| `:Dojo keys`     | Every key of the config, and what you know of it      |
| `:Dojo lab`      | A sandbox project to try anything, with no goal       |

In an exercise, `<leader>h` opens a menu: hint, watch the solution, help,
restart, dashboard and quit. The commands are `:Dojo hint`, `watch`, `help`,
`restart` and `quit`, and `:Dojo done` ends a lesson. A hint takes a star, and the
watched solution gets none. The exercise tab keeps its own
registers, histories, buffer list and quickfix lists, so your work stays as it
is.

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
