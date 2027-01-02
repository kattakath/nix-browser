# The three home modules, evaluated in a throwaway Home Manager config with fixture inputs.
#
# - module: everything on, as nix-config's macos profile sets it. Every kind the modules contribute
#   (package, launchd agent, session variable, activation step, seeded config, build-time check,
#   agy MCP server)
#   is present, with the exact names, so a dropped or renamed piece fails here.
# - offSwitch: the three enable flags off. The modules contribute nothing of any kind. The bookmarks
#   module gates on its own flag, not opera's, so "off" names all three.
#
# The schema fixture (fixtures/kattakath-skills) is this check's own, not the skills pin's (a pin
# bump must not turn it RED): one leaf per option type the generator maps, and the `cdp` leaves the
# module's assertions read.
{
  lib,
  pkgs,
  home-manager,
  opera,
  operaBookmarks,
  pinnedChrome,
}:
let
  # A stand-in for the kattakath/skills tree: only the file the module reads. It is the module's
  # "${kattakath-skills}/…" that reads it at evaluation, so it must already be in the store when
  # `nix flake check --no-build` (CI) runs: never a derivation (import from derivation), and never a
  # path value (the interpolation would copy it to a NEW store path, which --no-build never adds:
  # "path … is not valid"). toString names it inside this flake's own source, already in the store.
  skills = toString ./fixtures/kattakath-skills;

  eval =
    on:
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      extraSpecialArgs.kattakath-skills = skills;
      modules = [
        opera
        operaBookmarks
        pinnedChrome
        (
          { config, ... }:
          {
            home.username = "tester";
            home.homeDirectory = "/Users/tester";
            home.stateVersion = "24.05";
            programs.browser.opera = {
              enable = on;
              remoteDebugging.enable = true;
              remoteDebugging.autoClose.enable = true;
              bookmarks.enable = on;
              # One non-default setting (still loopback), so a config.json is seeded and the
              # check covers that kind too.
              bookmarks.settings.cdp.bind = "::1";
              pluginDirs = {
                opera-bookmarks = "${pkgs.emptyDirectory}";
                opera-pinboards = "${pkgs.emptyDirectory}";
              };
              preferences.ui.dark_skin = true;
              userStyles = [
                {
                  id = "pinboard-thumbwall";
                  domain = "pinboard.opera.com";
                  matches = [ "https://pinboard.opera.com/*" ];
                  file = config.programs.browser.opera.pinboardThumbwallCss;
                }
              ];
            };
            programs.browser.pinnedChrome = {
              enable = on;
              pageToolsMarketplace = "https://example.invalid/marketplace.git";
            };
          }
        )
      ];
    }).config;

  # The same kinds nix-config's browser-off-switch check picks, read from the modules alone.
  pick = h: {
    packages = lib.sort lib.lessThan (
      lib.filter (
        n:
        lib.hasPrefix "opera-" n
        || lib.elem n [
          "playwright-chrome-mcp"
          "chrome-devtools-cft-mcp"
        ]
      ) (map (p: p.pname or p.name or "") h.home.packages)
    );
    agents = lib.sort lib.lessThan (
      lib.filter (lib.hasPrefix "opera-") (lib.attrNames h.launchd.agents)
    );
    sessionVariables = lib.sort lib.lessThan (
      lib.filter (n: lib.hasPrefix "OPERA_" n || n == "PUPPETEER_EXECUTABLE_PATH") (
        lib.attrNames h.home.sessionVariables
      )
    );
    activation = lib.sort lib.lessThan (
      lib.filter (
        n:
        lib.elem n [
          "operaPreferences"
          "qwenPageTools"
        ]
      ) (lib.attrNames h.home.activation)
    );
    configs = lib.filter (lib.hasPrefix "opera-bookmarks/") (lib.attrNames h.xdg.configFile);
    extraDependencies = lib.filter (n: n == "pinned-chrome-layout-check") (
      map (d: d.pname or d.name or "") h.home.extraDependencies
    );
    # agy's MCP servers (pinned-chrome writes them through programs.antigravity-cli).
    agyServers = lib.sort lib.lessThan (
      lib.filter (
        n:
        lib.elem n [
          "playwright"
          "chrome-devtools"
        ]
      ) (lib.attrNames (h.programs.antigravity-cli.mcpServers or { }))
    );
  };
  on = pick (eval true);
  off = pick (eval false);

  # Measured 2027-01-01 from the modules as lifted from nix-config (identical to its capsule).
  expectedOn = {
    activation = [
      "operaPreferences"
      "qwenPageTools"
    ];
    agents = [ "opera-cdp-idle" ];
    agyServers = [
      "chrome-devtools"
      "playwright"
    ];
    configs = [ "opera-bookmarks/config.json" ];
    extraDependencies = [ "pinned-chrome-layout-check" ];
    packages = [
      "chrome-devtools-cft-mcp"
      "opera-bookmarks"
      "opera-cdp"
      "opera-devtools-mcp"
      "opera-pinboard-check"
      "opera-pinboards"
      "opera-prefs-apply"
      "opera-prefs-drift"
      "playwright-chrome-mcp"
    ];
    sessionVariables = [
      "OPERA_BOOKMARKS_NODE"
      "OPERA_CDP_PORT"
      "OPERA_PINBOARDS_NODE"
      "OPERA_PINBOARDS_THUMB_HIDE"
      "PUPPETEER_EXECUTABLE_PATH"
    ];
  };
in
{
  inherit on off;
  module =
    assert lib.assertMsg (
      on == expectedOn
    ) "browser-module: the modules' contributions changed: ${builtins.toJSON on}";
    pkgs.runCommand "browser-module" { }
      "echo 'browser on: ${toString (lib.length on.packages)} packages, ${toString (lib.length on.agents)} agent, ${toString (lib.length on.sessionVariables)} session variables, every kind present' > $out";
  offSwitch =
    assert lib.assertMsg (lib.all (v: v != [ ]) (lib.attrValues on))
      "browser-off-switch: the ON fixture lacks a kind, so OFF would pass vacuously: ${builtins.toJSON on}";
    assert lib.assertMsg (lib.all (v: v == [ ]) (lib.attrValues off))
      "browser-off-switch: with all three enable flags off the modules still contribute: ${builtins.toJSON off}";
    pkgs.runCommand "browser-off-switch" { }
      "echo 'browser off: 0 packages, 0 agents, 0 session variables, 0 activation steps, 0 seeded configs, 0 build-time checks' > $out";
}
