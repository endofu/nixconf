{
  inputs,
  config,
  lib,
  pkgs,
  options,
  ...
}:

with lib;

let
  cfg = config.modules.linear;
in
{
  options.modules.linear = {
    enable = mkEnableOption "Linear desktop app (Darwin) and linear-cli";
  };

  config = mkIf cfg.enable (mkMerge [
    # Linux (NixOS): install linear-cli from the upstream flake
    (mkIf pkgs.stdenv.hostPlatform.isLinux {
      environment.systemPackages = [
        inputs.linear-cli.packages.${pkgs.stdenv.hostPlatform.system}.linear
      ];
    })

    # Darwin (macOS): Linear desktop app and CLI via Homebrew
    (optionalAttrs (options ? homebrew) {
      homebrew = {
        casks = [ "linear" ];
        taps = [
          {
            name = "schpet/tap";
            trusted = true;
          }
        ];
        brews = [
          "schpet/tap/linear"
        ];
      };
    })
  ]);
}
