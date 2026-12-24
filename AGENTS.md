# AGENTS.md

Neovim config based on LazyVim. Every plugin, Mason package and treesitter
parser is pinned. This file tells coding agents how to work in this
repository; README.md is for people.

## Layout

| Path                     | Content                                                   |
| ------------------------ | --------------------------------------------------------- |
| `init.lua`               | Entry point, loads `config.lazy`                          |
| `lua/config/lazy.lua`    | lazy.nvim bootstrap, LazyVim extras (one per line), pins  |
| `lua/config/*.lua`       | `options`, `keymaps`: loaded by LazyVim                   |
| `lua/plugins/*.lua`      | Specs that change LazyVim, one file per area              |
| `lua/gab/versions.lua`   | Pins: plugins, Mason packages and registry, test plugins  |
| `lua/gab/pins.lua`       | Applies the pins: bootstrap, spec fragments, Mason, sync  |
| `lua/plugins/pins.lua`   | Routes the Mason installs of LazyVim through `gab.pins`   |
| `lua/gab/dojo/`          | The Dojo: exercises for the keys of this config (`:Dojo`) |
| `lua/gab/dojo/chapters/` | One file per chapter: exercises and their solutions       |
| `scripts/nvim`           | Neovim with this config and all its data under `.tests/`  |
| `scripts/pin`            | Adds the missing pins and removes the unused ones         |
| `scripts/test`           | Installs the pins, then runs the tests                    |
| `tests/test_*.lua`       | mini.test suites                                          |
| `tests/fixtures/`        | One small sample project per language                     |

## Commands

```sh
scripts/test             # install the pins, then run all the tests
scripts/test --no-sync   # tests only, when .tests/ is installed
scripts/test --no-sync tests/test_pickers.lua   # one test file
scripts/pin              # after a change to plugins, extras or Mason tools
scripts/nvim             # manual checks in the isolated environment
prek run --all-files     # pre-commit hooks, as CI runs them
```

The first `scripts/test` takes several minutes: it installs everything.
Never run plugins or Mason against the user's `~/.local/share/nvim`: use
`scripts/nvim`.

## Rules

- Keep the LazyVim defaults unless a change has a clear reason. Write the
  reason in a short comment.
- Before you set an option, read the docs and the source of the plugin at the
  pinned commit, in `.tests/data/nvim/lazy/<plugin>/`. Options change between
  versions: do not trust memory.
- Every plugin and every Mason package must have a pin. Run `scripts/pin`; do
  not write commits by hand. Install nothing outside `gab.pins`.
- Renovate reads `lua/gab/versions.lua` with regexes: one entry per line, keys
  in the order that `scripts/pin` writes. Do not reformat it.
- Add only maintained plugins: check the last commit and the archive state on
  GitHub first.
- A new language needs a fixture in `tests/fixtures/` and a case in
  `tests/test_filetypes.lua`.
- The health test fails on any warning or error. Fix the cause. Add an entry
  to `accepted` in `tests/test_health.lua` only when no config can remove it,
  with the reason.
- A tool that Mason cannot install goes in the requirements table of
  README.md, in `.github/workflows/tests.yaml`, and in the dotfiles repository
  (GabrieleBocchi/.dotfiles, `home/.chezmoidata/system.yaml`).
- The Dojo teaches this config. A change to keymaps, plugins, extras or
  options can break an exercise or make it wrong: update the exercises in
  `lua/gab/dojo/chapters/`. `tests/test_dojo.lua` plays every solution, also
  with the texts of two seeds when an exercise has `vary`, and fails when it
  does not reach the goal within par. A new `<leader>` key needs an exercise,
  or an entry with the reason in `M.skip` of `lua/gab/dojo/coverage.lua`.
- The Dojo loads only on its first use. Do not require `gab.dojo` at startup.
- An exercise changes only its own tab. When its setup must change the state
  of the user, like an option of a plugin, it undoes the change with
  `ctx.on_stop`. The session gives back the registers, the command and search
  histories, the quickfix lists and the picker to resume. Notifications are fine.
- `DOJO_TEST_ONLY=code,git scripts/test --no-sync tests/test_dojo.lua` plays
  the solutions of these chapters only.
- Lua style: StyLua (`stylua.toml`), 2 spaces, 120 columns. Comments explain
  why, not what.

## Temporary workarounds

Each entry tells where the workaround is and when to remove it. Add an entry
for each new temporary workaround. Before you change a pin, read this list.

| Where                                              | Remove when                                    |
| -------------------------------------------------- | ---------------------------------------------- |
| `spec.md` seed in `.github/workflows/tests.yaml`   | `rpm-spec-language-server` is newer than 0.0.2 |
| `<leader>cC` in `lua/plugins/lang.lua`             | LazyVim maps `vim.lsp.codelens.enable`         |
| `<leader>ghu` delete in `lua/plugins/git.lua`      | LazyVim does not map `undo_stage_hunk`         |
| `clangd_extensions.nvim` in `lua/plugins/lang.lua` | The clangd extra does not pass `inlay_hints`   |

## Commits and pull requests

- Use Conventional Commits for commit messages and PR titles. CI checks the
  title.
- Renovate opens the dependency PRs. Do not change pins in other PRs, except
  the ones that `scripts/pin` adds or removes.
- `scripts/test` and `prek run --all-files` must pass before a PR.
