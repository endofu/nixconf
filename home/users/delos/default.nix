{
  config,
  pkgs,
  inputs,
  ...
}:

{
  imports = [
    ../../profiles/developer.nix
    ../../profiles/desktop.nix
    inputs.promptvault.homeManagerModules.default
  ];

  programs.home-manager.enable = true;

  # Common configuration for both NixOS and Darwin
  home.username = "delos";
  home.stateVersion = "25.11";
  home.homeDirectory = if pkgs.stdenv.hostPlatform.isDarwin then "/Users/delos" else "/home/delos";

  # Enable specific shell modules
  modules.shell = {
    git = {
      enable = true;
      userName = "endofu";
      userEmail = "endofu@gmail.com";
      /*
        signing = {
          enable = true;
          key = "XXXXXXXXXXXXXXXX";
        };
      */
    };

    zsh = {
      enable = true;
      defaultShell = true;
    };

    tmux = {
      enable = true;
      shell = "${pkgs.zsh}/bin/zsh";
    };
  };

  # Configure editors
  modules.editors = {
    neovim = {
      enable = true;
      defaultEditor = true;
    };

    zed = {
      enable = true;
    };

    vscode = {
      enable = false;
    };
  };

  # Configure desktop
  modules.desktop = {
    obsidian = {
      enable = true;
      headless.enable = true;
    };
  };

  programs.promptvault = {
    enable = true;
    role = "hub";
    vaultDir = "/home/delos/Documents/sdmnt.sync";
    vaultName = "sdmnt.sync";
    codeDir = "/home/delos/Code";
    hostLabel = "delos";
    ntfy.urlFile = "/run/secrets/promptvault_ntfy_url";
    remoteControl = {
      enable = true;
      agyBinary = "/run/current-system/sw/bin/agy";
      refreshAfterTurn = true;
    };
    obsidianHeadless.enable = false;
    linear = {
      enable = true;
      interval = "3m";
      accounts = {
        personal.apiKeyFile = "/run/secrets/linear_api_key_personal";
        integriq.apiKeyFile = "/run/secrets/linear_api_key_integriq";
      };
    };
  };

  # Common packages for all platforms
  home.packages = with pkgs; [
    # Communication tools
    #     slack
    # discord

    # Development tools
    gnumake
    cmake
    gcc
  ];

  # SSH configuration
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;

    settings = {
      "github.com" = {
        IdentityFile = "${config.home.homeDirectory}/.ssh/github";
        AddKeysToAgent = "yes";
      };
      "codeberg.org" = {
        IdentityFile = "${config.home.homeDirectory}/.ssh/github";
        AddKeysToAgent = "yes";
      };

      "*" = {
        ForwardAgent = "no";
        AddKeysToAgent = "no";
        Compression = "no";
        ServerAliveInterval = "0";
        ServerAliveCountMax = "3";
        HashKnownHosts = "no";
        UserKnownHostsFile = "~/.ssh/known_hosts";
        ControlMaster = "no";
        ControlPath = "~/.ssh/master-%r@%n:%p";
        ControlPersist = "no";
      };
    };
  };
}
