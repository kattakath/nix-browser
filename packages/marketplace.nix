# The lego's Claude Code marketplace: .claude-plugin/marketplace.json plus plugins/, as one store
# tree. flake.nix exports it as packages.<system>.marketplace, which a consumer registers as the
# `nix-browser` marketplace source, and programs.browser.opera.pluginDirs defaults to its
# plugins/opera-bookmarks and plugins/opera-pinboards. With the consumer's nixpkgs following this
# flake's, both are the same derivation, so the CLIs on PATH and the plugins Claude Code serves
# are one store path (one rev).
{ lib, runCommandLocal }:
let
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../.claude-plugin
      ../plugins
    ];
  };
in
runCommandLocal "nix-browser-marketplace" { } ''
  cp -R ${src} "$out"
''
