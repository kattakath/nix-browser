# `qwen-page-tools <extensions-dir> <marketplace-url>`: keeps qwen's page-tools extension installed
# from the configured marketplace. qwen's extension store is qwen's own state, so this is a guard:
#   - missing                                  -> install, with --auto-update so a page-tools
#                                                 release reaches it without Nix;
#   - a git install from ANOTHER marketplace   -> uninstall, then install from this one (a
#                                                 marketplace move, e.g. kattakath/skills ->
#                                                 nix-browser, would otherwise never reach qwen);
#   - a git install from this marketplace, or
#     any other install type (a `link`ed dev copy) -> left alone.
# It never fails activation: a network error leaves the old state for the next activation.
# upstream-first: pinned home-manager/modules has no qwen-code module, and no community tool
# owns installing a qwen extension; qwen's own `extensions install`/`uninstall` are the tools.
{
  lib,
  writeShellApplication,
  jq,
  git,
  qwen-code,
  qwenExe ? lib.getExe qwen-code,
}:
writeShellApplication {
  name = "qwen-page-tools";
  runtimeInputs = [
    jq
    git
  ];
  text = ''
    dir="$1/page-tools"
    url="$2"
    if [ -d "$dir" ]; then
      meta="$dir/.qwen-extension-install.json"
      type=$(jq -r '.type // empty' "$meta" 2>/dev/null || true)
      src=$(jq -r '.source // empty' "$meta" 2>/dev/null || true)
      if [ "$type" != git ] || [ "$src" = "$url" ]; then
        exit 0
      fi
      echo "qwen-page-tools: page-tools comes from $src; re-pointing it to $url"
      ${qwenExe} extensions uninstall page-tools 2>&1 || exit 0
    fi
    ${qwenExe} extensions install "$url:page-tools" --auto-update --consent 2>&1 || true
  '';
}
