{
  description = "Opera and pinned Chrome for Testing, with their Claude plugins, as a lego";

  inputs = {
    repo-kit.url = "github:ismailkattakath/repo-kit";
    # One nixpkgs and one flake-parts for the whole fleet: follow the kit's.
    nixpkgs.follows = "repo-kit/nixpkgs";
    flake-parts.follows = "repo-kit/flake-parts";
    # Only the checks use it: a throwaway home-manager config for the module evaluations.
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    # The fleet's shared plugin code, which plugins/opera-bookmarks and plugins/opera-pinboards
    # carry as vendored copies: a plugin installs as its own subtree and cannot import a sibling.
    # Unpinned, like nix-torrent's copy of this input: checks.plugin-lib-parity holds the copies
    # byte-identical to the locked rev.
    plugin-lib = {
      url = "github:kattakath/plugin-lib";
      inputs.repo-kit.follows = "repo-kit";
    };
  };

  outputs =
    inputs@{
      flake-parts,
      repo-kit,
      home-manager,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } (
      { lib, ... }:
      {
        imports = [ repo-kit.flakeModules.default ];

        # Three home-manager modules, each a PLAIN PATH: a flake-parts `flake.modules.*`
        # deferredModule reorders definitions and changes the consumer's system derivation
        # (measured in nix-config). They use the consumer's pkgs; this flake's nixpkgs only
        # builds the checks. All three are macOS-only in practice (launchd, Opera's profile).
        # - opera: Opera's declared Preferences and User CSS, the CDP lease `opera-cdp`, and the
        #   Opera devtools rail (programs.browser.opera).
        # - opera-bookmarks: the opera-bookmarks and opera-pinboards plugins' Nix side, a
        #   schema-generated config.json and the two PATH wrappers
        #   (programs.browser.opera.bookmarks). Its options are generated from the plugin's
        #   schema in this repo, and its plugin trees default to this lego's marketplace.
        # - pinned-chrome: the pinned Chrome for Testing and the two agent browser-rail launchers
        #   (programs.browser.pinnedChrome).
        flake.homeModules.opera = ./modules/home/opera.nix;
        flake.homeModules.opera-bookmarks = ./modules/home/opera-bookmarks.nix;
        flake.homeModules.pinned-chrome = ./modules/home/pinned-chrome.nix;

        repoKit = {
          name = "nix-browser";
          license = {
            spdx = "MIT";
            year = "2027";
            holder = "Ismail Kattakath";
          };
          # .github/dependabot.yml is on by default; add ecosystems or directories through
          # repoKit.dependabot's other options BEFORE `nix run .#write-files`.
          gitignore.enable = true;
          # .claude/settings.json with the fleet's attribution block; add keys via claude.settings.
          claude.enable = true;
          # The repo-shape check: CLAUDE.md, the attribution block, LICENSE, the shared CI jobs
          # in .github/workflows, and kattakath/.github pins no more than one release behind.
          shape.enable = true;
          # The thin callers stay as `init` copied them: permissions, triggers, guards and secrets
          # match repo-kit's template; pins, comments and per-repo inputs may differ.
          shape.callers = [
            "arm-dependabot.yml"
            "status-labels.yml"
            "update-flake-lock.yml"
          ];
        };

        perSystem =
          { pkgs, system, ... }:
          let
            marketplace = pkgs.callPackage ./packages/marketplace.nix { };
            pluginChecks = import ./checks/plugins.nix {
              inherit lib pkgs marketplace;
              pluginLib = inputs.plugin-lib.packages.${system}.default;
              operaBookmarks = ./modules/home/opera-bookmarks.nix;
            };
            evalChecks = import ./checks/module-evaluations.nix {
              inherit
                lib
                pkgs
                home-manager
                marketplace
                ;
              opera = ./modules/home/opera.nix;
              operaBookmarks = ./modules/home/opera-bookmarks.nix;
              pinnedChrome = ./modules/home/pinned-chrome.nix;
            };
          in
          {
            # The lego's Claude Code marketplace (opera-bookmarks, opera-pinboards, page-tools), which
            # a consumer registers as the `nix-browser` marketplace source (the name
            # .claude-plugin/marketplace.json declares).
            packages.marketplace = marketplace;

            repoKit = {
              devPackages = [ pkgs.git ];
              requiredBins = [ "git" ];
            };

            checks = {
              # ---- opera-cdp: never relaunch Opera under a lease ----------------------------
              #
              # Against a stub Opera (packages/opera-cdp-test.sh): overlapping leases cause ONE
              # relaunch and the last lease out leaves the port open (the default); the opt-in
              # closeOnLastLease build closes on the last lease; a concurrent cold start opens
              # once; off and idle-close refuse under a lease; idle-close needs port AND user
              # idle; a dead-PID lease is pruned; exec passes its exit code and OPERA_CDP_URL.
              # The stub bypasses the real `ioreg | awk` idle read, so its SIGPIPE (an awk that
              # exits early, killing ioreg under pipefail: exit 141 on every idle-close tick until
              # 2026-12-21) is guarded by the text instead: no `exit` inside that awk program.
              #
              # Then the REAL probe (packages/opera-cdp-probe-test.sh), which the stub bypasses: a 4 MB
              # /json/version carrying OPR/ must read as up (`| grep -q` under pipefail read it as
              # down, and a false down makes `on`/`exec` relaunch Opera), and a body without OPR/ as
              # down. It runs only the read-only `status` verb, against a loopback stand-in server.
              opera-cdp =
                pkgs.runCommand "opera-cdp-check"
                  {
                    nativeBuildInputs = [
                      pkgs.shellcheck
                      pkgs.python3
                      pkgs.curl
                    ];
                    # the probe test's stand-in /json/version listens on 127.0.0.1 only
                    __darwinAllowLocalNetworking = true;
                  }
                  ''
                    if grep -nE "ioreg .*\| */usr/bin/awk '[^']*exit[^']*'" ${./packages/opera-cdp.nix}; then
                      echo "opera-cdp: the ioreg | awk idle read exits early (SIGPIPE -> 141 under pipefail)" >&2
                      exit 1
                    fi
                    shellcheck ${./packages/opera-cdp-test.sh}
                    bash ${./packages/opera-cdp-test.sh} \
                      ${pkgs.callPackage ./packages/opera-cdp.nix { }}/bin/opera-cdp \
                      ${
                        pkgs.callPackage ./packages/opera-cdp.nix { closeOnLastLease = true; }
                      }/bin/opera-cdp > "$out" 2>&1 \
                      || { cat "$out"; exit 1; }
                    shellcheck ${./packages/opera-cdp-probe-test.sh}
                    bash ${./packages/opera-cdp-probe-test.sh} \
                      ${
                        pkgs.callPackage ./packages/opera-cdp.nix { port = 39223; }
                      }/bin/opera-cdp 39223 >> "$out" 2>&1 \
                      || { cat "$out"; exit 1; }
                    cat "$out"
                  '';

              # ---- qwen-page-tools: install when missing, re-point a moved marketplace ------
              #
              # Against a stub qwen that logs its arguments (packages/qwen-page-tools-test.sh):
              # missing installs; a git install from another marketplace is uninstalled, then
              # installed from this one; this marketplace's install, a linked dev copy and a
              # directory without install metadata are left alone; a failed uninstall stops before any install.
              qwen-page-tools =
                let
                  stubQwen = pkgs.writeShellScript "stub-qwen" ''printf '%s\n' "$*" >> "$QWEN_LOG"; [ "''${QWEN_FAIL:-}" != "$2" ]'';
                in
                pkgs.runCommand "qwen-page-tools-check" { nativeBuildInputs = [ pkgs.shellcheck ]; } ''
                  shellcheck ${./packages/qwen-page-tools-test.sh}
                  bash ${./packages/qwen-page-tools-test.sh} \
                    ${
                      lib.getExe (pkgs.callPackage ./packages/qwen-page-tools.nix { qwenExe = stubQwen; })
                    } > "$out" 2>&1 || { cat "$out"; exit 1; }
                  cat "$out"
                '';

              # ---- opera-devtools-mcp: attach only, never relaunch Opera --------------------
              #
              # The launcher built with the stub-driven opera-cdp and a fake chrome-devtools-mcp
              # (packages/opera-devtools-mcp-test.sh): a closed port is never opened, an open one
              # is joined under one lease that ends with the process.
              opera-devtools-mcp =
                let
                  # answers each tools/call with the live lease count; "slow" answers after $FAKE_SLOW s
                  fake = pkgs.writeShellScriptBin "chrome-devtools-mcp" ''
                    echo "argv=$*" >> "$FAKE_LOG"
                    while IFS= read -r line; do
                      id=$(${lib.getExe pkgs.jq} -r 'select(.method == "tools/call") | .id' <<<"$line")
                      [ -n "$id" ] || continue
                      [ "$(${lib.getExe pkgs.jq} -r .params.name <<<"$line")" = slow ] && sleep "$FAKE_SLOW"
                      n=$(find "$XDG_STATE_HOME/opera-cdp/leases" -type f 2>/dev/null | wc -l | tr -d ' ')
                      printf '{"jsonrpc":"2.0","id":%s,"result":{"leases":%s}}\n' "$id" "$n"
                    done
                  '';
                  opera-cdp = pkgs.callPackage ./packages/opera-cdp.nix { };
                  launcher = pkgs.callPackage ./packages/opera-devtools-mcp.nix {
                    inherit opera-cdp;
                    chrome-devtools-mcp = fake;
                  };
                in
                pkgs.runCommand "opera-devtools-mcp-check" { nativeBuildInputs = [ pkgs.shellcheck ]; } ''
                  shellcheck ${./packages/opera-devtools-mcp-test.sh}
                  bash ${./packages/opera-devtools-mcp-test.sh} ${lib.getExe launcher} ${lib.getExe opera-cdp} > "$out" 2>&1 \
                    || { cat "$out"; exit 1; }
                  cat "$out"
                '';

              # The three plugins (checks/plugins.nix says what each one holds).
              browser-plugin-cases = pluginChecks.cases;
              browser-plugins-on-path = pluginChecks.on-path;
              opera-bookmarks-schema-parity = pluginChecks.schema-parity;
              inherit (pluginChecks) plugin-lib-parity;
            }
            # plugin-lib's shared marketplace checks: agent-description size, requires-fleet,
            # hook matcher names (plugin-shape), and every declared dependency met in-tree at a
            # version its range accepts (plugin-deps; opera-pinboards needs opera-bookmarks).
            // inputs.plugin-lib.lib.pluginChecks {
              inherit pkgs;
              root = marketplace;
            }
            # The modules are launchd agents and Opera's macOS profile: macOS only. Their
            # assertions run at evaluation, so CI's all-systems evaluation covers them on linux.
            // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
              browser-module = evalChecks.module;
              browser-off-switch = evalChecks.offSwitch;
            };
          };
      }
    );
}
