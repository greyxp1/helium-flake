{self}: {
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.programs.helium;
  jsonFormat = pkgs.formats.json {};
  option = type: default: description: lib.mkOption {inherit type default description;};
  extensions = lib.attrValues cfg.extensions;
  installedExtensions = lib.filter (extension: extension.install && extension.path == null) extensions;
  pinnedExtensions = lib.filter (extension: extension.pin) extensions;
  extensionPolicies =
    lib.optionalAttrs (installedExtensions != []) {
      ExtensionInstallForcelist = map (extension: extension.id) installedExtensions;
    }
    // lib.optionalAttrs (pinnedExtensions != []) {
      ExtensionSettings = builtins.listToAttrs (map (extension: {
          name = lib.head (lib.splitString ";" extension.id);
          value.toolbar_pin = "force_pinned";
        })
        pinnedExtensions);
    };
  defaults = lib.mapAttrsRecursive (_: lib.mkDefault);
in {
  config.programs.helium.extraPolicies = defaults {
    RestoreOnStartup = 1;
    HighEfficiencyModeEnabled = true;
    MemorySaverModeSavings = 2;
  };
  config.programs.helium.preferences = defaults {
    ntp.shortcust_visible = false;
    auto_pin_new_tab_groups = false;
    bookmark_bar.show_tab_groups = false;
    helium = {
      services.user_consented = true;
      browser = {
        layout = 2;
        mru_tab_cycling = true;
        show_avatar_button = false;
        rounded_frame = false;
        show_vertical_tabs_collapse_button = false;
      };
    };
  };

  options.programs.helium = {
    enable = lib.mkEnableOption "Helium browser";
    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
      defaultText = lib.literalExpression "inputs.helium.packages.\${pkgs.stdenv.hostPlatform.system}.default";
      description = "Helium package to use.";
    };
    flags = option (lib.types.listOf lib.types.str) []
      "Extra command-line flags passed to Helium.";
    extensions = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          id = option (lib.types.nullOr lib.types.str) null
            "Extension ID, optionally followed by a semicolon and update URL.";
          path = option (lib.types.nullOr lib.types.path) null
            "Unpacked extension directory copied to writable user data and loaded at startup.";
          install = option lib.types.bool true
            "Install the extension. Disable for extensions already built into Helium.";
          pin = option lib.types.bool false
            "Force-pin the extension to the toolbar.";
        };
      });
      apply = lib.mapAttrs (name: extension:
        if extension.id == null && (extension.pin || (extension.install && extension.path == null))
        then throw "Helium extension ${name} needs an id for store installation or pinning, or a path for unpacked installation"
        else extension);
      default = {};
      description = "Store, unpacked, and built-in extensions.";
    };
    extraPolicies = option (lib.types.attrsOf jsonFormat.type) {}
      "System-wide Chromium policies installed by the NixOS module.";
    defaultBrowser = option lib.types.bool false
      "Register Helium as the default browser.";
    preferences = option (lib.types.attrsOf jsonFormat.type) {}
      "Preferences merged into the user's Default profile before a cold start.";
    finalPolicyJson = lib.mkOption {
      type = lib.types.str;
      internal = true;
      readOnly = true;
      default = builtins.toJSON (lib.recursiveUpdate extensionPolicies cfg.extraPolicies);
    };
    finalPackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      description = "Helium with the configured flags, preferences and unpacked extensions.";
      default = pkgs.callPackage ./configured-package.nix {inherit cfg;};
    };
  };
}
