#!/usr/bin/env bash
# qwen-page-tools against a stub qwen that only logs its arguments to $QWEN_LOG.
# usage: qwen-page-tools-test.sh <qwen-page-tools binary built with the stub>
set -euo pipefail
bin=$1
url=https://github.com/kattakath/nix-browser
old=https://github.com/kattakath/skills
fail=0
case_() {
  local name=$1 want=$2 got
  got=$(cat "$QWEN_LOG")
  if [ "$got" = "$want" ]; then echo "ok   $name"; else
    echo "FAIL $name"; echo "  want: $want"; echo "  got:  $got"; fail=1
  fi
}
setup() {
  root=$(mktemp -d)
  export QWEN_LOG="$root/log"
  : >"$QWEN_LOG"
}
meta() { mkdir -p "$root/page-tools" && printf '{"type":"%s","source":"%s"}\n' "$1" "$2" >"$root/page-tools/.qwen-extension-install.json"; }
install="extensions install $url:page-tools --auto-update --consent"

setup; "$bin" "$root" "$url" >/dev/null
case_ "missing: installs" "$install"

setup; meta git "$url"; "$bin" "$root" "$url" >/dev/null
case_ "git from this marketplace: left alone" ""

setup; meta git "$old"; "$bin" "$root" "$url" >/dev/null
case_ "git from another marketplace: re-pointed" "extensions uninstall page-tools
$install"

setup; meta git "$old"; QWEN_FAIL=uninstall "$bin" "$root" "$url" >/dev/null
case_ "uninstall fails: stops, no install over the old copy" "extensions uninstall page-tools"

setup; meta link "$old"; "$bin" "$root" "$url" >/dev/null
case_ "a linked dev copy: left alone" ""

setup; mkdir -p "$root/page-tools"; "$bin" "$root" "$url" >/dev/null
case_ "no install metadata: left alone" ""

exit "$fail"
