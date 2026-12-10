{
  config,
  lib,
  pkgs,
  ...
}:

with lib;

let
  cfg = config.modules.networking;
in
{
  options.modules.networking = {
    enable = mkEnableOption "networking configuration";

    enableWireless = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to enable wireless networking";
    };

    enableVPN = mkOption {
      type = types.bool;
      default = false;
      description = "Whether to enable VPN support";
    };

    firewall = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to enable the firewall";
      };

      allowedTCPPorts = mkOption {
        type = types.listOf types.port;
        default = [ ];
        description = "List of allowed TCP ports";
      };

      allowedUDPPorts = mkOption {
        type = types.listOf types.port;
        default = [ ];
        description = "List of allowed UDP ports";
      };
    };

    wakeOnLan = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = "Whether to enable Wake-on-LAN support and tools";
      };

      interfaces = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "List of network interface names to enable Wake-on-LAN on";
      };
    };
  };

  config = mkMerge [
    (mkIf (cfg.enable && pkgs.stdenv.hostPlatform.isLinux) {
      # NixOS-specific networking configuration
      networking = {
        networkmanager = {
          enable = cfg.enableWireless;
          wifi.backend = "iwd";
          settings = mkIf cfg.wakeOnLan.enable {
            connection = {
              "ethernet.wake-on-lan" = "magic";
            };
          };
        };

        interfaces = mkIf cfg.wakeOnLan.enable (
          listToAttrs (
            map (iface: {
              name = iface;
              value = {
                wakeOnLan.enable = true;
              };
            }) cfg.wakeOnLan.interfaces
          )
        );

        wireless = {
          enable = !config.networking.networkmanager.enable && cfg.enableWireless;
          iwd.enable = config.networking.networkmanager.enable && cfg.enableWireless;
        };

        firewall = {
          enable = cfg.firewall.enable;
          allowedTCPPorts = cfg.firewall.allowedTCPPorts;
          allowedUDPPorts = cfg.firewall.allowedUDPPorts ++ optionals cfg.wakeOnLan.enable [ 7 9 ];
        };
      };

      # Systemd service to ensure ethtool sets Wake-on-LAN on specified interfaces
      systemd.services.wakeonlan = mkIf (cfg.wakeOnLan.enable && cfg.wakeOnLan.interfaces != [ ]) {
        description = "Enable Wake-on-LAN on network interfaces";
        after = [ "network-pre.target" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = pkgs.writeShellScript "enable-wakeonlan" ''
            for iface in ${concatStringsSep " " cfg.wakeOnLan.interfaces}; do
              if [ -d "/sys/class/net/$iface" ]; then
                echo "Enabling Wake-on-LAN on $iface"
                ${pkgs.ethtool}/sbin/ethtool -s "$iface" wol g || true
              fi
            done
          '';
          ExecStop = pkgs.writeShellScript "enable-wakeonlan-stop" ''
            for iface in ${concatStringsSep " " cfg.wakeOnLan.interfaces}; do
              if [ -d "/sys/class/net/$iface" ]; then
                echo "Re-arming Wake-on-LAN on $iface on shutdown"
                ${pkgs.ethtool}/sbin/ethtool -s "$iface" wol g || true
              fi
            done
          '';
        };
      };

      # Dedicated shutdown service to guarantee WOL is armed right before poweroff/halt
      systemd.services.wakeonlan-shutdown = mkIf (cfg.wakeOnLan.enable && cfg.wakeOnLan.interfaces != [ ]) {
        description = "Ensure Wake-on-LAN is armed before shutdown";
        unitConfig.DefaultDependencies = "no";
        before = [
          "shutdown.target"
          "reboot.target"
          "halt.target"
          "poweroff.target"
        ];
        wantedBy = [
          "shutdown.target"
          "reboot.target"
          "halt.target"
          "poweroff.target"
        ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = pkgs.writeShellScript "enable-wakeonlan-shutdown" ''
            for iface in ${concatStringsSep " " cfg.wakeOnLan.interfaces}; do
              if [ -d "/sys/class/net/$iface" ]; then
                echo "Re-arming Wake-on-LAN on $iface before poweroff"
                ${pkgs.ethtool}/sbin/ethtool -s "$iface" wol g || true
              fi
            done
          '';
        };
      };

      # VPN configuration (if enabled)
      # services.tailscale.enable = cfg.enableVPN;
      # services.openvpn.servers = mkIf cfg.enableVPN {
      #   myVPN = {
      #     config = "config /etc/openvpn/client/myVPN.conf";
      #     autoStart = false;
      #   };
      # };

      # Common networking packages
      environment.systemPackages =
        with pkgs;
        [
          dnsutils
          nmap
          wireshark
          iperf
          mtr
          ipcalc
        ]
        ++ optionals cfg.enableVPN [
          openvpn
        ]
        ++ optionals cfg.wakeOnLan.enable [
          wakeonlan
          wol
          ethtool
        ];
    })

    (mkIf (cfg.enable && pkgs.stdenv.hostPlatform.isDarwin) {
      # Darwin-specific networking configuration
      # this is an error: networking.dns = [ "1.1.1.1" "8.8.8.8" ];

      # Common networking packages for macOS
      environment.systemPackages =
        with pkgs;
        [
          dnsutils
          nmap
          wireshark
          iperf
          mtr
          ipcalc
        ]
        ++ optionals cfg.enableVPN [
          openvpn
        ]
        ++ optionals cfg.wakeOnLan.enable [
          wakeonlan
          wol
        ];
    })
  ];
}
