let
  mocha = import ./catppuccin-mocha.nix;
  neutral = {
    crust = "#131318";
    scrim = "#080711";
    mantle = "#15161b";
    base = "#19191f";
    surface0 = "#24252a";
    surface1 = "#35353c";
    surface2 = "#414149";
    overlay0 = "#81818e";
    overlay1 = "#9b9ca8";
    overlay2 = "#ababba";
    subtext0 = "#dbdce5";
    subtext1 = "#b6b6c2";
    text = "#f5f5f9";
    companion = "#2b2b31";
    track = "#484851";
    bar = "#19191e";
  };
  chromatic = mocha.palette.chromatic // {
    selection = "#383644";
    accentHover = "#e9e6ff";
    accentPressed = "#bbb2ec";
    dangerFill = "#422b30";
    red = "#ff9995";
    peach = "#ffb4a2";
    yellow = "#ffdaa2";
    green = "#b2e6d0";
    blue = "#dcd7ff";
    lavender = "#e3defb";
  };
  theme = import ./compile.nix (
    mocha
    // {
      identity = {
        id = "stillsuit.duet";
        name = "Duet";
        mode = "dark";
        description = "Graphite panels with lavender controls and warm status lights.";
      };
      palette = { inherit neutral chromatic; };
      typography = mocha.typography // {
        bodyFamily = "Inter Variable";
        letterSpacing = -0.15;
        headingLetterSpacing = -0.32;
        weightRegular = 445;
        captionSize = 12;
        headingSize = 16;
        weightBold = 570;
      };
      metrics = mocha.metrics // {
        barHeight = 36;
        barInnerGap = 9;
        iconSmall = 17;
        panelWidth = 354;
        radiusSmall = 6;
        radiusMedium = 9;
        radiusLarge = 17;
        rowHeight = 39;
      };
      effects = mocha.effects // {
        surfaceOpacity = 0.98;
      };
    }
  );
in
theme
// {
  semantic = theme.semantic // {
    signal = theme.semantic.signal // {
      audio = chromatic.blue;
      microphone = chromatic.blue;
    };
    surface = theme.semantic.surface // {
      inherit (neutral) bar;
    };
  };
  component = theme.component // {
    bar = theme.component.bar // {
      background = neutral.bar;
      clusterText = neutral.subtext0;
      workspaceActive = chromatic.lavender;
      workspaceIdle = neutral.overlay2;
    };
    panel = theme.component.panel // {
      section = neutral.companion;
      shadow = neutral.scrim;
    };
    osd = theme.component.osd // {
      inherit (neutral) track;
    };
  };
}
