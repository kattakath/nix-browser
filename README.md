# nix-browser

**Opera and a pinned Chrome for Testing on macOS, with the Nix side of their Claude Code plugins,
as three home-manager modules.** Opera's CDP port is open only while something holds a lease, and
nothing here restarts Opera under a live lease.

- **opera** (`programs.browser.opera`): Opera's declared Preferences and User CSS (merged into the
  profile only while Opera is closed), the `opera-cdp` lease CLI with its idle-close agent, and the
  `opera-devtools-mcp` launcher that attaches the page-tools rail to that Opera.
- **opera-bookmarks** (`programs.browser.opera.bookmarks`): the opera-bookmarks and opera-pinboards
  plugins' CLIs on PATH, and a `config.json` whose options are generated from the plugin's own
  `config.schema.json`.
- **pinned-chrome** (`programs.browser.pinnedChrome`): a content-pinned Chrome for Testing for
  puppeteer, and the two agent browser-rail launchers (Playwright and chrome-devtools-mcp).

## Use it

```nix
# flake.nix
inputs.nix-browser = {
  url = "github:kattakath/nix-browser/stable";   # `stable` = the last green main
  inputs.nixpkgs.follows = "nixpkgs";
};

# a home-manager user on macOS
imports = with inputs.nix-browser.homeModules; [ opera opera-bookmarks pinned-chrome ];

programs.browser.opera = {
  enable = true;
  remoteDebugging.enable = true;             # 127.0.0.1:9222, on demand: `opera-cdp exec -- CMD`
  remoteDebugging.autoClose.enable = true;
  bookmarks.enable = true;
  pluginDirs = {                             # the plugin trees the two CLI wrappers run
    opera-bookmarks = "<store path of the opera-bookmarks plugin>";
    opera-pinboards = "<store path of the opera-pinboards plugin>";
  };
};
programs.browser.pinnedChrome = {
  enable = true;
  pageToolsMarketplace = "<git URL of the marketplace that serves page-tools>";
};
```

- **`kattakath-skills` module argument.** The opera-bookmarks module reads the plugin's
  `config.schema.json` from a `kattakath-skills` module argument (Home Manager's
  `extraSpecialArgs`), because its options are generated from that schema and an option cannot
  read `config`. It goes away when the plugins move into this repo.
- **Host pkgs.** The modules build from your `pkgs`. This flake's own nixpkgs only builds its
  checks.
- **Off means off.** With the three enable flags off the modules contribute no package, agent,
  session variable, activation step, seeded config or build-time check (`browser-off-switch`).

## Development

`nix develop` enters the dev shell (direnv loads it from `.envrc` automatically).
`nix flake check` runs every check, including the drift checks on the files repo-kit generates
(`nix run .#write-files` rewrites them). `opera-cdp` and `opera-devtools-mcp` run against stubs on
both systems and never start a browser. The module checks are darwin-only; CI's all-systems
evaluation runs their assertions on linux.

Where this came from: [docs/provenance.md](docs/provenance.md).

## License

See [LICENSE](LICENSE).
