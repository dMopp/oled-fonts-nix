{
  description = "NixOS module: font rendering for OLED monitors (grayscale, no hinting, heavier UI font)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      example = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          self.nixosModules.default
          {
            oledFonts.enable = true;
            boot.loader.grub.enable = false;
            fileSystems."/".device = "none";
            system.stateVersion = "26.05";
          }
        ];
      };
      cfg = example.config;
    in
    {
      nixosModules.default = import ./module.nix;
      nixosModules.oled-fonts = self.nixosModules.default;

      # resolves the generic families against the rules and fonts the module installs
      checks.${system}.fontconfig =
        pkgs.runCommand "oled-fonts-check" { nativeBuildInputs = [ pkgs.fontconfig ]; }
          ''
            export HOME=$TMPDIR XDG_CONFIG_HOME=$TMPDIR
            # the module's rules load as 51-local.conf, like on NixOS: before 60-latin and friends
            mkdir conf.d
            for f in ${pkgs.fontconfig.out}/etc/fonts/conf.d/*; do
              case ''${f##*/} in 50-user.conf|51-local.conf) ;; *) ln -s "$f" conf.d/ ;; esac
            done
            ln -s ${pkgs.writeText "local.conf" cfg.fonts.fontconfig.localConf} conf.d/51-local.conf
            cat > fonts.conf <<EOF
            <?xml version="1.0"?>
            <!DOCTYPE fontconfig SYSTEM "fonts.dtd">
            <fontconfig>
              ${pkgs.lib.concatMapStrings (p: "<dir>${p}</dir>") cfg.fonts.packages}
              <cachedir>$TMPDIR/cache</cachedir>
              <include>$PWD/conf.d</include>
            </fontconfig>
            EOF
            export FONTCONFIG_FILE=$PWD/fonts.conf
            check() {
              got=$(fc-match -f '%{family[0]}|%{weight}|%{variable}' "$1")
              echo "$1 -> $got"
              [ "$got" = "$2" ] || { echo "expected $2"; exit 1; }
            }
            for f in 'sans\-serif' 'system\-ui' '\-apple\-system' 'BlinkMacSystemFont' 'Helvetica'; do
              check "$f:weight=regular" "${cfg.oledFonts.sans}|90|True"
            done
            check 'serif' "${cfg.oledFonts.serif}|80|False"
            check 'monospace' "${cfg.oledFonts.mono}|80|False"
            touch $out
          '';

      formatter.${system} = pkgs.nixfmt-tree;
    };
}
