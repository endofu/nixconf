{
  config,
  lib,
  pkgs,
  ...
}:

with lib;

let
  cfg = config.modules.editors.neovim;
in
{
  options.modules.editors.neovim = {
    enable = mkEnableOption "neovim configuration";

    defaultEditor = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to set neovim as the default editor";
    };

    lazyVimDir = mkOption {
      type = types.str;
      default = "${config.home.homeDirectory}/Code/nixconf/home/dotfiles/LazyVim";
      description = "Out-of-store path to the LazyVim configuration directory";
    };
  };

  config = mkIf cfg.enable {
    # Install neovim and set as default editor if requested
    programs.neovim = {
      enable = true;
      defaultEditor = cfg.defaultEditor;

      withNodeJs = false;
      withPython3 = false;
      withRuby = false;
    };

    # Prevent home-manager from generating init.lua which overwrites LazyVim's entrypoint
    xdg.configFile."nvim/init.lua".enable = lib.mkForce false;

    # Extra packages for neovim
    home.packages =
      with pkgs;
      [
        # Core dependencies
        python314
        rustc
        cargo
        go
        ripgrep
        fd
        tree-sitter

        # LSPs and linters configured in LazyVim
        typos-lsp
        statix
        nixd
        nixpkgs-fmt

        # For telescope (use default stdenv compiler which is clang on mac, gcc on linux)
      ]
      ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
        gcc
      ]
      ++ [
        gnumake
      ];

    # Link LazyVim out-of-store so Lazy can write to lazy-lock.json
    home.activation.linkLazyVim = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      LAZYVIM_DIR="${cfg.lazyVimDir}"
      if [ ! -d "$LAZYVIM_DIR" ]; then
        echo "Warning: LazyVim config directory not found at $LAZYVIM_DIR, skipping link" >&2
      else
        if [ ! -L "${config.home.homeDirectory}/.config/nvim" ] && [ -d "${config.home.homeDirectory}/.config/nvim" ]; then
          if [ -f "${config.home.homeDirectory}/.config/nvim/lazy-lock.json" ] && [ ! -f "$LAZYVIM_DIR/lazy-lock.json" ]; then
            $DRY_RUN_CMD cp -f "${config.home.homeDirectory}/.config/nvim/lazy-lock.json" "$LAZYVIM_DIR/lazy-lock.json"
          fi
          $DRY_RUN_CMD rm -rf "${config.home.homeDirectory}/.config/nvim"
        fi
        $DRY_RUN_CMD ln -sfn "$LAZYVIM_DIR" "${config.home.homeDirectory}/.config/nvim"
      fi
    '';
  };
}
