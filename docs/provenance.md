# Provenance

This repository is the `browser` capsule of
[kattakath/nix-config](https://github.com/kattakath/nix-config), lifted out as a flake on
2027-01-01 (the lego-flakes Phase 2 plan, Task 7).

| Here | Was, in the capsule's directory |
|---|---|
| `modules/home/opera.nix` | `opera.nix` |
| `modules/home/opera-bookmarks.nix` | `opera-bookmarks.nix` |
| `modules/home/pinned-chrome.nix` | `pinned-chrome.nix` |
| `modules/home/opera-pinboard.css` | `opera-pinboard.css` |
| `packages/` | the same directory, byte for byte |
| `flake.nix` `homeModules` | `flake-module.nix` |
| `flake.nix` `checks` | nix-config's `checks.nix` (`opera-cdp`, `opera-devtools-mcp`) |

What changed in the lift:

- Import paths, for the new layout, and comments that named nix-config files.
- `browser-module` and `browser-off-switch` run over a throwaway home-manager fixture (until
  Task 9 with a schema of their own, so a bump of the skills pin could not turn them red).
- Two fixes landed in nix-config before the lift (same day), so the packages copied byte for
  byte:
  - `opera-cdp`'s probe read `curl | grep -q 'OPR/'` under pipefail. On a large
    `/json/version` body it read Opera's open port as down, which makes `on` and `exec`
    relaunch Opera. It now reads the whole body, and `opera-cdp-probe-test.sh` proves it
    against a loopback stand-in server.
  - Two comments dropped the capsule's old path.

What stayed in nix-config: the glue that sets `pluginDirs` and `pageToolsMarketplace`, the host
checks (the CLIs on macos's PATH, the User CSS drift, the off switch on the real host, the
rename shims), and the four checks that read the opera plugins from the skills pin (they moved
here with the plugins, below).

## The plugins (Phase 2 Task 9)

`plugins/opera-bookmarks`, `plugins/opera-pinboards` and `plugins/page-tools` came from
[kattakath/skills](https://github.com/kattakath/skills) `plugins/`, copied from the trees frozen
at opera-bookmarks 2.1.6, opera-pinboards 1.8.4 and page-tools 3.1.2. What changed on the way in:

- The version above skills' (2.2.0, 1.9.0, 3.2.0: minor, so opera-pinboards' `opera-bookmarks
  ^2.1.0` still holds), `homepage`, `repository` and the schemas' `$id`, and the install and
  launcher lines that named kattakath/skills or nix-config.
- repo-shape's pipefail rule, which skills' CI did not run: 15 `| grep -qF` assertions in
  opera-bookmarks' tests read all input now (`grep -cF … >/dev/null`), and the one deliberate
  early reader (pipe-drain's EPIPE test) is marked `# pipefail-ok`.

Their checks came with them, into `checks/plugins.nix`:

| Here | Was |
|---|---|
| `browser-plugin-cases` | the three plugins' test suites from skills' validate.yml, and nix-config's `opera-bookmarks` |
| `browser-plugin-dependencies` | skills' `check-deps.py`, for these plugins |
| `browser-plugins-on-path` | nix-config's `opera-bookmarks-on-path` and `opera-pinboards-on-path` (the wrappers run) |
| `opera-bookmarks-schema-parity` | nix-config's check of that name, less its macos leg |
| `plugin-lib-parity` | skills' check of that name, for these two plugins |

The schema fixture under `checks/fixtures/` went with the `kattakath-skills` module argument: the
module reads the plugin's own schema now.

Not carried over yet: skills' manifest validation (`claude plugin validate --strict`), its
version-bump and plugin-shape guards, the hook `tsc` type-check and the `node --check` /
`bash -n` parse pass. They return as one shared plugin-lib check that every lego with plugins
calls, rather than a copy here.

## Before the lift

nix-config's own history keeps the commits before the lift; the decision records are the
lego-flakes design and the operator decisions cited in each module's header.
