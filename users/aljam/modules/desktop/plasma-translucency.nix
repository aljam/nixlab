{
  ...
}:

{
  programs.plasma.panels = [
    {
      location = "bottom";
      height = 44;
      opacity = "translucent";
      floating = true;
    }
  ];

  programs.plasma.windowRules = [
    {
      match = {
        windowClass = {
          value = "(kitty|alacritty|foot|wezterm|konsole)";
          type = "regex";
        };
      };

      windowRules = {
        opacityActive = 0.90;
        opacityInactive = 0.80;
      };
    }
  ];

  programs.plasma.configFile = {
    "kwinrc"."Plugins/blurEnabled".value = true;
    "kwinrc"."Effect-blur/BlurStrength".value = 8;
    "kwinrc"."Effect-blur/NoiseStrength".value = 3;
  };
}
