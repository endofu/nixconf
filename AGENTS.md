# AGENTS.md

Lean context and build guide for working in `nixconf` (NixOS + nix-darwin + Home Manager flake).

## Build and Deploy Commands

### NixOS Systems (`delos`, `elaine`, `sparta`)
```bash
# Build and activate configuration (requires sudo)
nh os switch ~/Code/nixconf#<hostname>

# Build without activating
nixos-rebuild build --flake .#<hostname>
```

### Darwin (macOS) Systems (`samos`, `arcadia`)
```bash
# Build and activate configuration
nh darwin switch ~/Code/nixconf#darwinConfigurations.<hostname>

# Build without activating
nh darwin build ~/Code/nixconf#darwinConfigurations.<hostname>
```

### Verification Guardrail
```bash
# Check flake evaluation (catches missing attrs / untracked .nix files) & SOPS integrity
./scripts/check.sh
```

## Repository Architecture

### 1. Hosts (Machine-Specific Configuration)
Located in `hosts/{nixos,darwin}/<hostname>/default.nix`. Each host configuration:
- Defines the specific machine (hostname, platform, hardware)
- Enables/disables modules via the `modules.<name>.enable` pattern
- Assigns users to the machine
- Manages secrets via sops-nix
- On Darwin: `nix.enable = false` is set to maintain compatibility with Determinate Nix

### 2. Modules (Reusable System Configuration)
Located in `modules/{common,darwin,nixos}/`.
- **Common modules** (`modules/common/`): Cross-platform settings (nix-settings, basics, fonts, claude-code, etc.)
- **Darwin modules** (`modules/darwin/`): macOS-specific (homebrew, macos settings, etc.)
- **NixOS modules** (`modules/nixos/`): Linux-specific (desktop, server, etc.)

All modules follow the `options.modules.<name>.enable` pattern.

### 3. Home-Manager (User-Level Configuration)
Located in `home/`:
- **Profiles** (`home/profiles/`): Composable sets of functionality (developer, desktop, etc.)
- **Users** (`home/users/<username>/default.nix`): Per-user configuration importing profiles
- **Modules** (`home/modules/`): User-space modules (shell, editors, etc.)

## Secrets Management

Secrets are managed via sops-nix:
- Secret file: `secrets/secrets.yaml` (encrypted)
- AGE keys: `~/.config/sops/age/keys.txt`
- Secrets must have an `owner` set to the primary user to be accessible in user shells.

### GitHub Token & Rate Limiting
To avoid GitHub API rate limits during flake operations, a `github_token` is stored in sops and automatically exported as `GITHUB_TOKEN` in host shell initializations.

Example from `hosts/darwin/samos/default.nix`:
```nix
sops.secrets.github_token = { owner = "samos"; };
programs.zsh.shellInit = ''
  export GITHUB_TOKEN="$(cat /run/secrets/github_token)"
'';
```

## Key Flake Inputs

- `nixpkgs`: Primary package source (nixpkgs-unstable)
- `darwin`: nix-darwin framework for macOS
- `home-manager`: User environment management (follows `nixpkgs`)
- `sops-nix`: Secrets management (follows `nixpkgs`)
- `promptvault`: Public `PromptVault` flake (`https://codeberg.org/sdmnt/PromptVault`) consumed on `delos`

## Important Files & Specs

- `flake.nix` / `flake.lock`: Entry point defining all system configurations and pinned inputs
- `modules/common/nix-settings.nix`: Shared Nix daemon settings and experimental features
- `modules/nixos/workload-vm.nix`: Hardware-isolated Ubuntu 24.04 KVM `Workload node` (`sdmnt-workload`) host module enabled on `delos`
- `home/modules/desktop/obsidian.nix`: Includes `obsidian-headless` continuous sync service (`obsidian-sync.service`)
- `docs/superpowers/specs/2026-12-10-delos-antigravity-migration.md`: `delos` Antigravity migration, `PromptVault` Stages 1–2 shipped state, and Stage 3 (Linear) plan
