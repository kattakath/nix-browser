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
- `browser-module` and `browser-off-switch` run over a throwaway home-manager fixture with a
  schema of their own, so a bump of the skills pin cannot turn them red.
- Two fixes landed in nix-config before the lift (same day), so the packages copied byte for
  byte:
  - `opera-cdp`'s probe read `curl | grep -q 'OPR/'` under pipefail. On a large
    `/json/version` body it read Opera's open port as down, which makes `on` and `exec`
    relaunch Opera. It now reads the whole body, and `opera-cdp-probe-test.sh` proves it
    against a loopback stand-in server.
  - Two comments dropped the capsule's old path.

What stayed in nix-config: the glue that sets `pluginDirs` and `pageToolsMarketplace`, the host
checks (the CLIs on macos's PATH, the User CSS drift, the off switch on the real host, the
rename shims), and the three checks that read the opera-bookmarks plugin from the skills pin
(they move here with the plugins, Phase 2 Task 9).

## Before the lift

nix-config's own history keeps the commits before the lift; the decision records are the
lego-flakes design and the operator decisions cited in each module's header.
