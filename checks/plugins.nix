# The three plugins' checks, moved here with the plugins (lego-flakes P2 T9):
# - cases: the plugins' own suites, as kattakath/skills' validate.yml ran them (opera-bookmarks
#   and opera-pinboards tests/run.sh, page-tools tests/opera-focus-guard.sh). Hermetic: the CDP
#   and Pinboards stand-ins listen on 127.0.0.1, and opera-pinboards' live suite skips without
#   OPERA_PINBOARDS_LIVE=1, so no check reaches Opera or the Pinboards service.
# - plugin-lib-parity: the files opera-bookmarks and opera-pinboards vendor from
#   kattakath/plugin-lib equal the locked rev.
# - on-path: both CLI wrappers run the lego's plugins (`version` prints a semver). That the module
#   puts them in home.packages is browser-module's assertion (./module-evaluations.nix).
# - schema-parity: programs.browser.opera.bookmarks.settings is generated 1:1 from the plugin's
#   config.schema.json, and the module's two assertions fire and stay quiet where they should.
# - dependencies: every plugin's declared dependency is in this marketplace at a version its range
#   accepts. The rest of skills' plugin CI (manifest validation, version-bump and shape guards, the
#   parse pass) comes back as one shared plugin-lib check for every lego, not a copy here.
# The schema is read from a PATH LITERAL (builtins.readFile ../…), never from a string into a
# copied tree: that would be import from derivation under `--no-build`.
{
  lib,
  pkgs,
  marketplace,
  pluginLib,
  operaBookmarks,
}:
let
  plugins = "${marketplace}/plugins";
  # The files each plugin carries from kattakath/plugin-lib, at the same relative path
  # (settings-doc.js requires ../lib/config.js, so the layout is part of the interface).
  pluginLibVendored =
    lib.concatMap
      (
        p:
        map (f: "${p}/${f}") [
          "lib/config.js"
          "scripts/shell-split.js"
          "scripts/settings-doc.js"
        ]
      )
      [
        "opera-bookmarks"
        "opera-pinboards"
      ];
  bookmarksFor = src: pkgs.callPackage ../packages/opera-bookmarks.nix { inherit src; };
  pinboardsFor =
    dir:
    pkgs.callPackage ../packages/opera-pinboards.nix {
      opera-bookmarks = bookmarksFor "${dir}/opera-bookmarks";
      src = "${dir}/opera-pinboards";
      bookmarksSrc = "${dir}/opera-bookmarks";
    };

  # Every plugin's declared dependencies, read from the marketplace manifest and plugin.json files
  # by path literal (no import from derivation). Only caret ranges are declared today; any other
  # range form fails here rather than passing unread.
  manifest = builtins.fromJSON (builtins.readFile ../.claude-plugin/marketplace.json);
  pluginJson =
    p: builtins.fromJSON (builtins.readFile (../plugins + "/${p}/.claude-plugin/plugin.json"));
  names = map (e: e.name) manifest.plugins;
  # "^X.Y.Z": the same major (the same minor while X is 0) and at least X.Y.Z (npm semver caret).
  caret =
    range: v:
    let
      want = builtins.splitVersion (lib.removePrefix "^" range);
      got = builtins.splitVersion v;
      lead = if builtins.head want == "0" then 2 else 1;
    in
    lib.hasPrefix "^" range
    && lib.take lead want == lib.take lead got
    && lib.versionAtLeast v (lib.removePrefix "^" range);
  depLegs = lib.concatMap (
    p:
    map (d: {
      name = "${p} needs ${d.name} ${d.version}";
      ok = lib.elem d.name names && caret d.version (pluginJson d.name).version;
    }) ((pluginJson p).dependencies or [ ])
  ) names;
in
{
  # GOES RED WHEN: a plugin's declared dependency is missing from this marketplace or its version
  # falls outside the declared range (opera-pinboards needs opera-bookmarks: an unmet range leaves
  # it disabled at install), a range is not a caret range, or there is no dependency to check.
  dependencies =
    let
      bad = map (l: l.name) (builtins.filter (l: !l.ok) depLegs);
    in
    assert lib.assertMsg (
      depLegs != [ ]
    ) "plugin dependencies: no plugin declares one, so the check proves nothing";
    assert lib.assertMsg (
      bad == [ ]
    ) "plugin dependencies unmet in the nix-browser marketplace: ${lib.concatStringsSep "; " bad}";
    pkgs.runCommandLocal "browser-plugin-dependencies" { } ''
      echo "dependencies: ${lib.concatMapStringsSep ", " (l: l.name) depLegs}, met" | tee "$out"
    '';

  # GOES RED WHEN: any suite fails: opera-bookmarks' file mode, doctor and audit log, pipe drain,
  # pinboard token masking, launcher Node choice, live verbs against a stub CDP server, guard
  # golden cases and README settings table; opera-pinboards' verbs against a stub Pinboards API,
  # guard cases and settings table; page-tools' Opera focus guard cases.
  cases =
    pkgs.runCommand "browser-plugin-cases"
      {
        nativeBuildInputs = [
          pkgs.nodejs_22
          pkgs.bash
          pkgs.coreutils
          pkgs.gnused
          pkgs.gnugrep
          pkgs.jq
        ];
        # The stub CDP and Pinboards servers bind loopback.
        __darwinAllowLocalNetworking = true;
      }
      ''
        export HOME="$TMPDIR"
        cp -R ${plugins} plugins
        chmod -R u+w plugins
        patchShebangs plugins >/dev/null
        rc=0
        for suite in opera-bookmarks/tests/run.sh opera-pinboards/tests/run.sh page-tools/tests/opera-focus-guard.sh; do
          echo "== $suite" >> log
          bash "plugins/$suite" >> log 2>&1 || { echo "FAILED: $suite" >> log; rc=1; }
        done
        cat log
        [ "$rc" = 0 ] || exit 1
        cp log "$out"
      '';

  # GOES RED WHEN: a vendored file differs from plugin-lib's at the locked rev (every drift is
  # listed), or a copy with one byte appended passes. To change one: land it in plugin-lib,
  # `nix flake update plugin-lib`, copy the file to both plugins, and bump their patch versions.
  plugin-lib-parity = pkgs.runCommandLocal "plugin-lib-parity" { } ''
    fail=0
    ${lib.concatMapStrings (
      pf:
      let
        f = lib.concatStringsSep "/" (lib.drop 1 (lib.splitString "/" pf));
      in
      ''
        if ! cmp -s ${plugins}/${pf} ${pluginLib}/${f}; then
          echo "plugin-lib drift: plugins/${pf} differs from plugin-lib's ${f}" >&2
          fail=1
        fi
        { cat ${plugins}/${pf}; echo '#'; } > mutated
        if cmp -s mutated ${pluginLib}/${f}; then
          echo "plugin-lib-parity: a mutated ${pf} passed" >&2; exit 1
        fi
      ''
    ) pluginLibVendored}
    [ "$fail" = 0 ] || exit 1
    echo "plugin-lib-parity: ${toString (builtins.length pluginLibVendored)} vendored file(s) equal" | tee "$out"
  '';

  # GOES RED WHEN: either wrapper stops running the lego's plugin on its pinned Node (the sandbox
  # has no `node` on PATH, so it works only through OPERA_*_NODE, which the wrappers set).
  on-path = pkgs.runCommand "browser-plugins-on-path" { } ''
    export HOME="$TMPDIR"
    for cli in ${bookmarksFor "${plugins}/opera-bookmarks"}/bin/opera-bookmarks ${pinboardsFor plugins}/bin/opera-pinboards; do
      v="$("$cli" version)"
      grep -qE '^[0-9]+\.[0-9]+\.[0-9]+' <<<"$v" || { echo "$cli version printed: $v"; exit 1; }
      echo "ok $(basename "$cli") $v" >> "$out"
    done
    cat "$out"
  '';

  # GOES RED WHEN: the schema stops parsing or loses a leaf's type/default/description/x-env, a
  # generated option leaf or default stops matching the schema, a loopback assertion stops firing
  # (or fires on a loopback value), cdp.port stops following remoteDebugging.port, defaults alone
  # seed a config.json, or one non-default value renders anything but that value.
  schema-parity =
    let
      schema = builtins.fromJSON (builtins.readFile ../plugins/opera-bookmarks/config.schema.json);
      leaves =
        prefix: node:
        lib.concatLists (
          lib.mapAttrsToList (
            k: v: if v.type == "object" then leaves (prefix ++ [ k ]) v else [ (prefix ++ [ k ]) ]
          ) node.properties
        );
      schemaLeaves = leaves [ ] schema;
      leafAt =
        p:
        lib.attrByPath (lib.concatMap (k: [
          "properties"
          k
        ]) p) null schema;
      key = lib.concatStringsSep ".";
      # The REAL module under plain lib.evalModules, with stubs for the options it writes or
      # reads from outside. Not homeManagerConfiguration: that throws on the first failed
      # assertion, and these legs must READ the assertions.
      hmWith =
        extra:
        lib.evalModules {
          specialArgs = { inherit pkgs; };
          modules = [
            operaBookmarks
            {
              options = {
                programs.browser.opera.remoteDebugging = {
                  enable = lib.mkEnableOption "stub";
                  port = lib.mkOption {
                    type = lib.types.port;
                    default = 9222;
                  };
                };
                programs.browser.opera.pinboardStyle = lib.mkOption {
                  type = lib.types.nullOr lib.types.attrs;
                  default = null;
                };
                home.sessionVariables = lib.mkOption {
                  type = lib.types.attrsOf lib.types.str;
                  default = { };
                };
                home.packages = lib.mkOption {
                  type = lib.types.listOf lib.types.package;
                  default = [ ];
                };
                xdg.configFile = lib.mkOption {
                  type = lib.types.attrsOf (
                    lib.types.submodule { options.source = lib.mkOption { type = lib.types.path; }; }
                  );
                  default = { };
                };
                assertions = lib.mkOption {
                  type = lib.types.listOf lib.types.unspecified;
                  default = [ ];
                };
              };
              config.programs.browser.opera.bookmarks.enable = true;
            }
            extra
          ];
        };
      opts = (hmWith { }).options.programs.browser.opera.bookmarks.settings;
      optLeaves = map (lib.splitString ".") (
        lib.collect builtins.isString (lib.mapAttrsRecursiveCond (a: !(lib.isOption a)) (p: _: key p) opts)
      );
      failing =
        extra: map (a: a.message) (builtins.filter (a: !a.assertion) (hmWith extra).config.assertions);
      mentions = needle: extra: lib.any (lib.hasInfix needle) (failing extra);
      legs = [
        {
          name = "the schema parses and has leaves (${toString (builtins.length schemaLeaves)})";
          ok = schemaLeaves != [ ];
        }
        {
          name = "every schema leaf carries type, default, description and x-env";
          ok = lib.all (
            p:
            let
              l = leafAt p;
            in
            l ? type && l ? default && l ? description && l ? x-env
          ) schemaLeaves;
        }
        {
          name = "generated option leaves == schema leaves (both directions)";
          ok = lib.sort lib.lessThan (map key optLeaves) == lib.sort lib.lessThan (map key schemaLeaves);
        }
        {
          name = "every generated option default == its schema default";
          ok = lib.all (p: (lib.getAttrFromPath p opts).default == (leafAt p).default) schemaLeaves;
        }
        {
          name = "assertion fires: cdp.bind 0.0.0.0 without allowRemote";
          ok = mentions "is not loopback" { programs.browser.opera.bookmarks.settings.cdp.bind = "0.0.0.0"; };
        }
        {
          name = "assertion quiet: cdp.bind 0.0.0.0 WITH allowRemote";
          ok =
            !mentions "is not loopback" {
              programs.browser.opera.bookmarks.settings.cdp = {
                bind = "0.0.0.0";
                allowRemote = true;
              };
            };
        }
        # cdp.url overrides bind, so its host gets the same rule. These legs run only while the
        # schema still has a url leaf.
        {
          name = "assertion fires: cdp.url host 0.0.0.0 (url overrides bind)";
          ok =
            !(opts.cdp ? url)
            || mentions "points at host" {
              programs.browser.opera.bookmarks.settings.cdp.url = "http://0.0.0.0:9222";
            };
        }
        {
          name = "assertion quiet: cdp.url http://127.0.0.1:9222 and http://[::1]:9222";
          ok =
            !(opts.cdp ? url)
            || (
              !mentions "points at host" {
                programs.browser.opera.bookmarks.settings.cdp.url = "http://127.0.0.1:9222";
              }
              && !mentions "points at host" {
                programs.browser.opera.bookmarks.settings.cdp.url = "http://[::1]:9222";
              }
            );
        }
        {
          name = "assertion fires: cdp.url that does not parse (treated as its own host)";
          ok =
            !(opts.cdp ? url)
            || mentions "points at host" { programs.browser.opera.bookmarks.settings.cdp.url = "not a url"; };
        }
        {
          name = "assertion fires: cdp.port disagrees with remoteDebugging.port";
          ok = mentions "disagrees with programs.browser.opera.remoteDebugging.port" {
            programs.browser.opera.remoteDebugging = {
              enable = true;
              port = 9333;
            };
            programs.browser.opera.bookmarks.settings.cdp.port = 9444;
          };
        }
        {
          name = "cdp.port FOLLOWS remoteDebugging.port when not set by hand";
          ok =
            (hmWith {
              programs.browser.opera.remoteDebugging = {
                enable = true;
                port = 9333;
              };
            }).config.programs.browser.opera.bookmarks.settings.cdp.port == 9333;
        }
        {
          name = "every value at its default seeds NO config.json";
          ok = !((hmWith { }).config.xdg.configFile ? "opera-bookmarks/config.json");
        }
      ];
      bad = map (l: l.name) (builtins.filter (l: !l.ok) legs);
      rendered =
        (hmWith { programs.browser.opera.bookmarks.settings.guard.previewThreshold = 9; })
        .config.xdg.configFile."opera-bookmarks/config.json".source;
    in
    assert lib.assertMsg (bad == [ ])
      "opera-bookmarks-schema-parity: failing legs: ${lib.concatStringsSep "; " bad}. A RED leg after a schema change means the schema changed shape: map the new type in modules/home/opera-bookmarks.nix's typeOf, or fix the plugin.";
    pkgs.runCommand "opera-bookmarks-schema-parity" { nativeBuildInputs = [ pkgs.jq ]; } ''
      # check-jsonschema already ran when `rendered` was built; this pins its content.
      [ "$(jq -cS . ${rendered})" = '{"guard":{"previewThreshold":9}}' ] \
        || { echo "rendered config.json is not exactly the one non-default value:" >&2; cat ${rendered} >&2; exit 1; }
      echo "schema-parity: ${toString (builtins.length legs)} legs hold; the rendered config.json is only the non-default value, schema-valid" | tee "$out"
    '';
}
