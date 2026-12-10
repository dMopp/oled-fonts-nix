# oled-fonts-nix

A NixOS module for font rendering on OLED monitors: grayscale antialiasing, no hinting, a slightly heavier
UI font, and one set of font families for fontconfig, GTK and websites.

## Why

- **Grayscale instead of subpixel antialiasing.** OLED panels don't use an RGB stripe layout, so subpixel
  rendering produces colour fringes. Grayscale keeps edges neutral.
- **No hinting, like macOS.** Glyphs keep their drawn shape and spacing instead of being snapped to the pixel
  grid. GTK 4 only follows this with `font-rendering = manual`, which the module sets.
- **Weight 450 for the UI font.** Unhinted text renders thinner. A variable font at 450 brings strokes back to
  the weight hinted text had. GTK/libadwaita ignore weights in font names, so a fontconfig rule maps Regular to
  450 instead.
- **Terminals stay hinted.** `kitty` keeps slight hinting so monospaced text snaps cleanly to its cell grid
  (`hintedApps`).
- **Websites get the system font.** `system-ui`, `-apple-system`, `BlinkMacSystemFont`, `Helvetica` and
  `Helvetica Neue` resolve to the UI font. `Menlo`, `SFMono-Regular` and `ui-monospace` resolve to the monospace
  font. `system-ui` needs a strong binding, because fontconfig 2.18 records generic families in its cache and a
  weak alias loses against fonts like Noto Sans CJK.

## Defaults

| | Font | |
|---|---|---|
| UI / sans-serif | Instrument Sans | 11 pt, weight 450 |
| Serif | Literata | |
| Monospace | Atkinson Hyperlegible Mono | |

These came out of a comparison of about 430 fonts on a 5120×2160 OLED at 4/3 fractional scaling, with no
supersampling. The final round compared light and dark mode on Wikipedia, GitHub, the Bootstrap docs, a GTK
window and a desktop shell. Families with a dedicated nixpkgs package use it. Any other family is taken from
`google-fonts`, which ships the variable version needed for in-between weights.

## Usage

```nix
{
  inputs.oled-fonts.url = "github:dMopp/oled-fonts-nix";

  outputs = { nixpkgs, oled-fonts, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      modules = [
        oled-fonts.nixosModules.default
        {
          oledFonts.enable = true;
          # optional:
          # oledFonts.sans = "Inter";
          # oledFonts.chromiumProfiles = [ "BraveSoftware/Brave-Browser" "chromium" ];
          # oledFonts.flatpak = true;
        }
      ];
    };
  };
}
```

## Options

| Option | Default | |
|---|---|---|
| `oledFonts.enable` | `false` | Turn the module on. |
| `oledFonts.sans` / `serif` / `mono` | see above | Font families. They are installed automatically. |
| `oledFonts.sansWeight` | `450` | Base weight of the UI font (CSS value). |
| `oledFonts.size` | `11` | UI font size in points (GTK). |
| `oledFonts.hintedApps` | `[ "kitty" ]` | Programs (fontconfig `prgname`) that keep slight hinting. |
| `oledFonts.stemDarkening` | `true` | Sets `FREETYPE_PROPERTIES` for stem darkening (mainly affects `.otf` fonts). |
| `oledFonts.chromiumProfiles` | `[ ]` | Config dirs under `~/.config` of Chromium-based browsers whose default fonts are set on activation. Skipped while the browser runs. |
| `oledFonts.flatpak` | `false` | Copies the rules to `~/.config/fontconfig/fonts.conf` (overwrites it). Also run `flatpak override --user --filesystem=xdg-config/fontconfig:ro` once. |

GTK settings go into the system dconf database as defaults: a value set in GNOME Settings or dconf-editor
still wins. Qt follows fontconfig. With qt5ct/qt6ct, set the font there.

## Checking

```bash
fc-match 'sans\-serif:weight=regular' -f '%{family} %{weight} %{variable}\n'   # Instrument Sans 90 True
fc-match 'system\-ui:weight=regular' -f '%{family}\n'
```

Escape the `-` in family names: fontconfig reads `sans-serif` as family `sans` at size `serif`. Applications
and desktop shells read fontconfig only at startup, so restart them after switching. `nix flake check` runs
the same checks against the generated rules.

## License

MIT
