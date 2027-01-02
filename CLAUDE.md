# CLAUDE.md

Project instructions for Claude Code in this repository. Keep it short: what a new session
cannot learn from the code. README.md says what the repository is.

## Commands

- `nix develop` (or direnv): the dev shell.
- `nix flake check`: every check, including the drift checks on the files repo-kit generates
  and the `repo-shape` check.
- `nix run .#write-files`: regenerate LICENSE, .envrc, .editorconfig, .gitignore,
  .devcontainer/devcontainer.json, .github/dependabot.yml and .claude/settings.json from the
  `repoKit` options in flake.nix. Edit the options, never those files.
- `nix fmt`: format.

## Conventions

- `homeModules.opera`, `homeModules.opera-bookmarks` and `homeModules.pinned-chrome` are plain
  paths and build from the consumer's `pkgs`. A module never reaches into its consumer: what it
  cannot know is an option with no default (`pinnedChrome.pageToolsMarketplace`), which the checks
  set as a fixture. `opera.pluginDirs` defaults to this lego's own marketplace.
- **The plugins live here** (`plugins/`, served as the `nix-browser` marketplace,
  `packages.marketplace`): opera-bookmarks, opera-pinboards and page-tools. opera-bookmarks'
  options are generated from its `config.schema.json`, read by path literal. The vendored
  plugin-lib files stay byte-identical to the locked `plugin-lib` (`plugin-lib-parity`).
- **Nothing here launches, focuses or relaunches Opera**, in a check or by hand. The package
  tests run against stubs; the probe test runs only the read-only `opera-cdp status` against a
  loopback stand-in. A relaunch under a live lease kills that caller's CDP targets, and a relaunch
  can lose tabs, which is why every relaunch carries the tab snapshot in `opera-cdp`.
- `packages/` files are copied into the store whole, so a comment there is part of a
  derivation: edit them as code.

- `.claude/rules/` files carry only this repository's delta plus a pointer to the global rule
  they refine (`.claude/rules/repo-rules.md`).
- Commits and PRs carry no AI attribution (.claude/settings.json sets it; CI's no-ai-trailer
  step enforces it).
