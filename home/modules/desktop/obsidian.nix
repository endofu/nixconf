{
  config,
  lib,
  pkgs,
  ...
}:

with lib;

let
  cfg = config.modules.desktop.obsidian;
in
{
  options.modules.desktop.obsidian = {
    enable = mkEnableOption "obsidian configuration";

    headless = {
      enable = mkEnableOption "obsidian-headless continuous sync service";
      vaultPath = mkOption {
        type = types.str;
        default = "${config.home.homeDirectory}/Documents/sdmnt.sync";
        description = "Absolute path to the synced Obsidian vault directory";
      };
    };
  };

  config = mkMerge [
    (mkIf cfg.enable {
      programs = {
        obsidian = {
          enable = true;
        };
      };
    })

    (mkIf cfg.headless.enable {
      home.packages = [ pkgs.obsidian-headless ];

      systemd.user.services.obsidian-sync = mkIf pkgs.stdenv.isLinux {
        Unit = {
          Description = "Obsidian Headless Sync Service";
          After = [ "network-online.target" ];
          Wants = [ "network-online.target" ];
          ConditionPathExists = cfg.headless.vaultPath;
        };
        Service = {
          ExecStart = "${pkgs.obsidian-headless}/bin/ob sync --continuous";
          WorkingDirectory = cfg.headless.vaultPath;
          Restart = "on-failure";
          RestartSec = "10s";
        };
        Install = {
          WantedBy = [ "default.target" ];
        };
      };
    })
  ];
}
