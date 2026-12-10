# Font rendering for OLED monitors: grayscale antialiasing, no hinting, a slightly heavier UI font,
# and one set of families for fontconfig, GTK and websites.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.oledFonts;

  # CSS weight (100–900) -> fontconfig weight, same anchor points as FcWeightFromOpenType
  fcWeight =
    w:
    let
      pts = [
        [
          100
          0
        ]
        [
          200
          40
        ]
        [
          300
          50
        ]
        [
          350
          55
        ]
        [
          380
          75
        ]
        [
          400
          80
        ]
        [
          500
          100
        ]
        [
          600
          180
        ]
        [
          700
          200
        ]
        [
          800
          205
        ]
        [
          900
          210
        ]
      ];
      i = lib.max 1 (
        lib.lists.findFirstIndex (p: w <= builtins.elemAt p 0) (builtins.length pts - 1) pts
      );
      lo = builtins.elemAt pts (i - 1);
      hi = builtins.elemAt pts i;
      x0 = builtins.elemAt lo 0;
      y0 = builtins.elemAt lo 1;
      x1 = builtins.elemAt hi 0;
      y1 = builtins.elemAt hi 1;
    in
    y0 + (w - x0) * (y1 - y0) / (x1 - x0);

  # dedicated nixpkgs packages where they exist, otherwise the family from google-fonts
  # (which also ships the variable version needed for in-between weights such as 450)
  fontPackage =
    family:
    {
      "Atkinson Hyperlegible Next" = pkgs.atkinson-hyperlegible-next;
      "Atkinson Hyperlegible Mono" = pkgs.atkinson-hyperlegible-mono;
      "Literata" = pkgs.literata;
    }
    .${family} or (pkgs.google-fonts.override { fonts = [ family ]; });

  alias =
    binding: family: prefer:
    "<alias${
      lib.optionalString (binding != null) " binding=\"${binding}\""
    }><family>${family}</family><prefer><family>${prefer}</family></prefer></alias>";

  fontsConf = ''
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE fontconfig SYSTEM "fonts.dtd">
    <fontconfig>
      <!-- OLED subpixels are not an RGB stripe: grayscale antialiasing. No hinting (like macOS):
           glyphs keep their drawn shape and position instead of snapping to the pixel grid -->
      <match target="font">
        <edit mode="assign" name="antialias"><bool>true</bool></edit>
        <edit mode="assign" name="hinting"><bool>false</bool></edit>
        <edit mode="assign" name="hintstyle"><const>hintnone</const></edit>
        <edit mode="assign" name="rgba"><const>none</const></edit>
        <edit mode="assign" name="lcdfilter"><const>lcdnone</const></edit>
        <edit mode="assign" name="autohint"><bool>false</bool></edit>
      </match>
      ${lib.concatMapStrings (app: ''
        <!-- ${app} keeps slight hinting: monospaced text snaps cleanly to the cell grid -->
        <match target="font">
          <test name="prgname" compare="eq"><string>${app}</string></test>
          <edit mode="assign" name="hinting"><bool>true</bool></edit>
          <edit mode="assign" name="hintstyle"><const>hintslight</const></edit>
        </match>
      '') cfg.hintedApps}
      ${alias null "sans-serif" cfg.sans}
      <!-- system-ui needs a strong binding: fontconfig >= 2.18 records generic families in its cache
           (genericfamily), and a weak alias loses against e.g. Noto Sans CJK -->
      ${alias "same" "system-ui" cfg.sans}
      ${alias null "serif" cfg.serif}
      ${alias null "monospace" cfg.mono}

      <!-- macOS family names that websites ask for -->
      ${lib.concatMapStringsSep "\n  " (f: alias "same" f cfg.sans) [
        "-apple-system"
        "BlinkMacSystemFont"
        "Helvetica Neue"
        "Helvetica"
      ]}
      ${alias "same" "ui-serif" cfg.serif}
      ${lib.concatMapStringsSep "\n  " (f: alias "same" f cfg.mono) [
        "Menlo"
        "SFMono-Regular"
        "ui-monospace"
      ]}

      ${lib.optionalString (cfg.sansWeight != 400) ''
        <!-- after the aliases, so the UI font already heads the family list.
             Regular becomes weight ${toString cfg.sansWeight}. GTK/libadwaita drop weights from font names, so this lives here.
             variable=true: otherwise static instances of the same family win (fontconfig drops duplicates).
             qual="first": aliases append the UI font as a fallback to every request; without "first",
             requests for other families would get variable=true as well -->
        <match target="pattern">
          <test qual="first" name="family" compare="eq"><string>${cfg.sans}</string></test>
          <edit name="variable" mode="assign" binding="strong"><bool>true</bool></edit>
        </match>
        <match target="pattern">
          <test qual="first" name="family" compare="eq"><string>${cfg.sans}</string></test>
          <test name="weight" compare="eq"><const>regular</const></test>
          <edit name="weight" mode="assign" binding="strong"><int>${toString (fcWeight cfg.sansWeight)}</int></edit>
        </match>
      ''}
    </fontconfig>
  '';

  chromiumFonts = pkgs.writeText "chromium-fonts.py" ''
    import json, os, sys
    path, fonts = sys.argv[1], json.loads(sys.argv[2])
    with open(path) as f:
        prefs = json.load(f)
    target = prefs.setdefault("webkit", {}).setdefault("webprefs", {}).setdefault("fonts", {})
    changed = False
    for key, family in fonts.items():
        if target.get(key, {}).get("Zyyy") != family:
            target.setdefault(key, {})["Zyyy"] = family
            changed = True
    if changed:
        with open(path + ".tmp", "w") as f:
            json.dump(prefs, f, separators=(",", ":"))
        os.replace(path + ".tmp", path)
  '';
in
{
  options.oledFonts = with lib; {
    enable = mkEnableOption "OLED font rendering (grayscale, no hinting) with one set of system fonts";
    sans = mkOption {
      type = types.str;
      default = "Instrument Sans";
      description = "UI and sans-serif font.";
    };
    serif = mkOption {
      type = types.str;
      default = "Literata";
      description = "Serif font.";
    };
    mono = mkOption {
      type = types.str;
      default = "Atkinson Hyperlegible Mono";
      description = "Monospace font.";
    };
    sansWeight = mkOption {
      type = types.ints.between 100 900;
      default = 450;
      description = ''
        Base weight of the UI font (CSS value). Without hinting, strokes render thinner;
        450 brings them back to the weight hinted text had. Needs a variable font for in-between values.
      '';
    };
    size = mkOption {
      type = types.number;
      default = 11;
      description = "UI font size in points (GTK).";
    };
    hintedApps = mkOption {
      type = types.listOf types.str;
      default = [ "kitty" ];
      description = "Programs (fontconfig prgname) that keep slight hinting, e.g. terminals.";
    };
    stemDarkening = mkOption {
      type = types.bool;
      default = true;
      description = "Set FREETYPE_PROPERTIES for macOS-like stem darkening (mainly affects CFF/.otf fonts).";
    };
    chromiumProfiles = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [
        "BraveSoftware/Brave-Browser"
        "chromium"
        "google-chrome"
      ];
      description = ''
        Chromium-based browser config dirs (relative to ~/.config) whose default fonts are set to these
        families on activation. Skipped while the browser is running.
      '';
    };
    flatpak = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Copy the fontconfig rules to ~/.config/fontconfig/fonts.conf (overwrites that file) so Flatpak apps
        see them. Also run once: flatpak override --user --filesystem=xdg-config/fontconfig:ro
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    fonts.packages = map fontPackage (
      lib.unique [
        cfg.sans
        cfg.serif
        cfg.mono
      ]
    );
    # needed besides the aliases: 52-nixos-default-fonts.conf loads after local.conf and wins
    fonts.fontconfig.defaultFonts = {
      sansSerif = [ cfg.sans ];
      serif = [ cfg.serif ];
      monospace = [ cfg.mono ];
    };
    fonts.fontconfig.localConf = fontsConf;

    environment.sessionVariables = lib.mkIf cfg.stemDarkening {
      FREETYPE_PROPERTIES = "cff:no-stem-darkening=0 autofitter:no-stem-darkening=0 type1:no-stem-darkening=0 t1cid:no-stem-darkening=0";
    };

    programs.dconf.profiles.user.databases = [
      {
        settings."org/gnome/desktop/interface" = {
          font-name = "${cfg.sans} ${toString cfg.size}";
          document-font-name = "${cfg.sans} ${toString cfg.size}";
          monospace-font-name = "${cfg.mono} ${toString cfg.size}";
          font-antialiasing = "grayscale";
          font-hinting = "none";
          # GTK4 only follows font-hinting with "manual"; "automatic" decides on its own
          font-rendering = "manual";
        };
      }
    ];

    system.userActivationScripts.oled-fonts = lib.mkIf (cfg.chromiumProfiles != [ ] || cfg.flatpak) (
      lib.optionalString cfg.flatpak ''
        install -D -m 644 ${pkgs.writeText "fonts.conf" fontsConf} "''${XDG_CONFIG_HOME:-$HOME/.config}/fontconfig/fonts.conf"
      ''
      + lib.concatMapStrings (dir: ''
        d="''${XDG_CONFIG_HOME:-$HOME/.config}/${dir}"
        if [ -f "$d/Default/Preferences" ] && [ ! -L "$d/SingletonLock" ]; then
          ${pkgs.python3}/bin/python3 -I ${chromiumFonts} "$d/Default/Preferences" ${
            lib.escapeShellArg (
              builtins.toJSON {
                standard = cfg.sans;
                sansserif = cfg.sans;
                serif = cfg.serif;
                fixed = cfg.mono;
              }
            )
          }
        fi
      '') cfg.chromiumProfiles
    );
  };
}
