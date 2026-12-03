{
  cfg,
  lib,
  symlinkJoin,
  makeWrapper,
  writeText,
  writeShellApplication,
  jq,
  coreutils,
  util-linuxMinimal,
}: let
  unpackedExtensions = lib.filterAttrs (_: extension: extension.install && extension.path != null) cfg.extensions;
  extensionDirectory = name: builtins.hashString "sha256" name;
  preferences = writeText "helium-preferences.json" (builtins.toJSON cfg.preferences);
  prepareProfile = writeShellApplication {
    name = "helium-prepare-profile";
    runtimeInputs = [coreutils] ++ lib.optional (cfg.preferences != {}) jq;
    text = ''
      browser_dir="''${XDG_CONFIG_HOME:-$HOME/.config}/net.imput.helium"
      if [ -L "$browser_dir/SingletonLock" ]; then
        exit 0
      fi
      ${lib.optionalString (cfg.preferences != {}) ''
        prefs_dir="$browser_dir/Default"
        mkdir -p "$prefs_dir"
        prefs_file="$prefs_dir/Preferences"
        temporary=$(mktemp "$prefs_dir/.Preferences.XXXXXX")
        trap 'rm -f "$temporary"' EXIT
        if [ -s "$prefs_file" ]; then
          jq -s '.[0] as $old | ($old * .[1]) | select(. != $old)' "$prefs_file" ${preferences} > "$temporary"
        else
          cp ${preferences} "$temporary"
        fi
        if [ -s "$temporary" ]; then
          mv "$temporary" "$prefs_file"
        else
          rm -f "$temporary"
        fi
      ''}
      ${lib.optionalString (unpackedExtensions != {}) ''
        extension_root="''${XDG_DATA_HOME:-$HOME/.local/share}/helium/extensions"
        mkdir -p "$extension_root"
        exec 8<"$extension_root"
        ${lib.getExe' util-linuxMinimal "flock"} 8
        ${lib.concatMapAttrsStringSep "\n" (name: extension: let
            path = "${extension.path}";
          in ''
            extension_dir="$extension_root/${extensionDirectory name}"
            if [ "$(cat "$extension_dir/.nix-source" 2>/dev/null)" != ${lib.escapeShellArg path} ]; then
              temporary=$(mktemp -d "$extension_root/.extension.XXXXXX")
              trap 'rm -rf "$temporary"' EXIT
              cp -r ${lib.escapeShellArg "${path}/."} "$temporary/"
              chmod -R u+w "$temporary"
              printf '%s' ${lib.escapeShellArg path} > "$temporary/.nix-source"
              rm -rf "$extension_dir"
              mv -T "$temporary" "$extension_dir"
            fi
          '')
          unpackedExtensions}
      ''}
    '';
  };
  extensionDirectories = map (name: "$extension_root/${extensionDirectory name}") (lib.attrNames unpackedExtensions);
  wrapperArgs =
    [
      "--add-flags"
      (lib.escapeShellArgs cfg.flags)
      "--inherit-argv0"
    ]
    ++ lib.optionals (cfg.preferences != {} || unpackedExtensions != {}) [
      "--run"
      (lib.getExe prepareProfile)
    ]
    ++ lib.optionals (unpackedExtensions != {}) [
      "--run"
      ''extension_root="''${XDG_DATA_HOME:-$HOME/.local/share}/helium/extensions"''
      "--add-flags"
      ''"--load-extension=${lib.concatStringsSep "," extensionDirectories}"''
    ];
in
  if cfg.flags == [] && cfg.preferences == {} && unpackedExtensions == {}
  then cfg.package
  else
    symlinkJoin {
      name = "${cfg.package.name}-configured";
      paths = [cfg.package];
      nativeBuildInputs = [makeWrapper];
      postBuild = ''
        wrapProgram "$out/bin/helium" ${lib.escapeShellArgs wrapperArgs}
      '';
      meta = cfg.package.meta;
    }
