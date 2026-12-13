# `delos` Antigravity Migration & `PromptVault` Integration Specification

**Status:** Implemented (Stages 1–2 Complete; Stage 3 Linear Pending)  
**Date:** 2026-12-10 (updated 2026-12-12 with shipped actuals)  
**Target Homelab Host:** `delos` (`x86_64-linux`, NixOS) — migrated from Operator device `samos` (`aarch64-darwin`, macOS)  
**Companion Architecture Spec:** [`PromptVault/docs/SPEC.md`](https://codeberg.org/sdmnt/PromptVault/src/branch/main/docs/SPEC.md) (`ssh://git@codeberg.org/sdmnt/PromptVault.git`)

---

## 1. Scope, Dependency Direction & Cutover Strategy

### One-Way Dependency Boundary

```mermaid
flowchart LR
  PV["PromptVault (Public Codeberg Repo / Nix Flake)"]
  NX["nixconf (Private Host & Home Manager Config)"]
  SS["sdmnt-stack (Private Infrastructure Docs & ADRs)"]
  VAULT["sdmnt.sync (Private Obsidian Sync Vault)"]

  NX -->|"inputs.promptvault + host config"| PV
  SS -->|"documents / references"| PV
  SS -->|"documents / references"| NX
  NX -->|"deploys services pointing at"| VAULT
```

- **`PromptVault`** (`https://codeberg.org/sdmnt/PromptVault`) is standalone open source with **zero** imports, URLs, hostnames, or assumptions from `nixconf` or `sdmnt-stack`. Its local development checkout lives on **`delos` only** (`/home/delos/Code/PromptVault`).
- **`nixconf`** consumes `inputs.promptvault` in [`flake.nix`](../../../flake.nix) and injects private vault paths, `ntfy` endpoints, and future `sops-nix` secrets on `delos` ([`home/users/delos/default.nix`](../../../home/users/delos/default.nix)).
- **`sdmnt-stack`** documents the overall ecosystem and ADRs (`docs/ecosystem.md`, ADRs `0002`, `0003`, `0004`, and `docs/runbooks/03-promptvault-operator-workflow.md`) using `Homelab host` vocabulary for `delos` (which also hosts the future KVM `Workload node` VM per ADR `0004`).

### Cutover Rules

1. **Clean Conversation Cutover**: Do **not** migrate `samos`'s `~/.gemini/antigravity-cli/{brain,conversations,conversation_summaries.db}` to `delos`. Those SQLite/protobuf stores embed absolute `/Users/samos/Code/...` workspace URIs. `samos` stays intact as a local fallback/archive.
2. **Fresh Vault Root**: `sdmnt.sync/PromptVault/` is initialized cleanly; legacy manual notes under `sdmnt.sync/Prompts/` remain untouched.
3. **Interactive Auth First**: Perform fresh OAuth/account logins on `delos` for `agy` and `obsidian-headless` (`ob login`) rather than copying macOS tokens across architectures.

---

## 2. Host Readiness & Migrated Inventory (`samos` → `delos`)

### `delos` NixOS Baseline

Verified in [`hosts/nixos/delos/default.nix`](../../../hosts/nixos/delos/default.nix), [`modules/common/antigravity.nix`](../../../modules/common/antigravity.nix), [`home/modules/desktop/obsidian.nix`](../../../home/modules/desktop/obsidian.nix), and [`home/users/delos/default.nix`](../../../home/users/delos/default.nix):

- `modules.antigravity = { enable = true; cli.enable = true; }` (provides `/run/current-system/sw/bin/agy`).
- `modules.tailscale.enable = true` (current management transport at `delos@100.101.184.37`; planned migration to NetBird once `sdmnt-stack` control plane is live).
- `users.users.delos.linger = true` + sleep/suspend/hibernate/lid-close disabled so `systemd --user` daemons run continuously without GUI login.
- `sops-nix` configured (`sops.age.keyFile = "/home/delos/.config/sops/age/keys.txt"`).
- Home Manager `programs.ssh` configured for `github.com` and `codeberg.org` via `~/.ssh/github`.

### Migrated Repositories (`/home/delos/Code/`)

| Repo | Remote (`origin`) | Notes |
|---|---|---|
| **`integriq-platform`** | `ssh://git@codeberg.org/IntegriQ/integriq-platform.git` | Cloned + gitignored `.envrc`, `.claude/settings.local.json`, and `infra/terraform/environments/dev/.env.local` copied from `samos` |
| **`sdmnt-stack`** | `ssh://git@codeberg.org/endofu/sdmnt-stack.git` | Cloned + `.envrc` copied from `samos` |
| **`oikos`** | `ssh://git@codeberg.org/endofu/oikos.git` | Pre-migration local commit reconciled and pushed from `samos`, then cloned on `delos` |
| **`PromptVault`** | `ssh://git@codeberg.org/sdmnt/PromptVault.git` | Public repo created and checked out on `delos` only (`/home/delos/Code/PromptVault`) |

---

## 3. Stage 1 — `delos` Base Bring-Up & Antigravity Migration (Complete)

1. **Obsidian Headless Sync (`home/modules/desktop/obsidian.nix`)**:
   - Added `modules.desktop.obsidian.headless` (`enable`, `vaultPath`) installing `pkgs.obsidian-headless` and declaring `systemd.user.services.obsidian-sync` (`ExecStart = "${pkgs.obsidian-headless}/bin/ob sync --continuous"`, `WantedBy = [ "default.target" ]`).
   - Enabled via `modules.desktop.obsidian.headless.enable = true` in [`home/users/delos/default.nix`](../../../home/users/delos/default.nix).
   - Configured non-Markdown file syncing on `delos` via `ob sync-config --path ~/Documents/sdmnt.sync --file-types image,audio,video,pdf,unsupported` (plus "Sync all other types" on desktop/iOS Obsidian clients) so `projects.json` and `pv_*.js` sync cleanly.
2. **Antigravity CLI & Plugins on `delos`**:
   - Completed interactive Google OAuth on `delos`.
   - Configured `~/.gemini/antigravity-cli/settings.json` (`tokyo night`, `vim`, `toolPermission: "always-proceed"`, remapped `trustedWorkspaces` under `/home/delos/Code/...`) and `~/.gemini/config/config.json` (`remoteControlHostname: "delos"`, `modern-web-guidance-plugin` + `chrome-devtools-mcp`).
   - Preserved the existing `"herdr"` entry in `~/.gemini/config/hooks.json` when wiring the `Stop` hook.
3. **Stage 1 Verification Gates (All Passed)**:
   - Bidirectional `ob sync --continuous` verified sub-second between `delos` and `samos`.
   - Live `agy -p --output-format json` verified `transcript_full.jsonl` (untruncated 13,433 chars vs. `transcript.jsonl` truncated at 4,120 chars) and `fullyIdle` filtering.
   - Verified `antigravity.google.com` Remote Control visibility and direct deep-link URL pattern:
     `https://antigravity.google.com/r/<installation_uuid>-v2?p=c%2F<conversation_id>%3Fproject%3D<project_id>` (reading `installation_uuid` from `~/.gemini/antigravity-cli/antigravity_state.pbtxt`).

---

## 4. Stage 2 — `PromptVault` Integration & Vault Kit (Complete)

### 4.1 Flake & Home Manager Wiring

- Added `inputs.promptvault` (`url = "git+https://codeberg.org/sdmnt/PromptVault"`) to [`flake.nix`](../../../flake.nix) (`da82bf2` initial release + `b38d642` Templater stub-tab fix).
- Imported `inputs.promptvault.homeManagerModules.default` and enabled `programs.promptvault` in [`home/users/delos/default.nix`](../../../home/users/delos/default.nix):
  ```nix
  programs.promptvault = {
    enable = true;
    role = "hub";
    vaultDir = "/home/delos/Documents/sdmnt.sync";
    vaultName = "sdmnt.sync";
    codeDir = "/home/delos/Code";
    hostLabel = "delos";
    ntfy.urlFile = "/home/delos/.config/promptvault/ntfy_url";
    remoteControl = {
      enable = true;
      agyBinary = "/run/current-system/sw/bin/agy";
      refreshAfterTurn = true;
    };
    obsidianHeadless.enable = false; # managed by modules.desktop.obsidian.headless
    linear.enable = false;           # deferred to Stage 3
  };
  ```
- **Remote Control Daemon Note**: Because `agy remote-control serve` caches `conversation_summaries.db` at startup only, `refreshAfterTurn = true` restarts `antigravity-cli-daemon.service` (~2s) after headless `agy -p` turns so new/updated sessions appear immediately in `antigravity.google.com`, grouped per project via `--project <uuid>` (`~/.gemini/config/projects/`).
- **Notifications (`ntfy`)**: Currently points to `https://ntfy.sh/sdmnt_promptvault` stored in `/home/delos/.config/promptvault/ntfy_url`. Once self-hosted `ntfy` is deployed via `sdmnt-stack`, switch `ntfy.urlFile` to a `sops-nix` secret (e.g., `/run/secrets/promptvault_ntfy_url` targeting `https://ntfy.sdmnt.com/...`).

### 4.2 Vault Initialization & Obsidian Client Setup

- Created `sdmnt.sync/PromptVault/_config/projects.json` with `IntegriQ`, `sdmnt-stack`, and `Oikos`.
- Installed Templater user scripts (`sdmnt.sync/_/scripts/templater/pv_*.js`) and templates (`sdmnt.sync/_/templates/pv-*.md`), including the `b38d642` fix that renames the Templater stub in place (`app.fileManager.renameFile`) so `New Prompt` no longer leaves an empty `Untitled.md` tab on top.
- Configured Obsidian Mobile Toolbar buttons and iOS Shortcuts via `actions-uri` (`/command/execute?commands=...`).

### 4.3 Verified Live State on `delos`

- Applied via `nh os switch ~/Code/nixconf#delos`.
- `promptvault doctor` passes all checks (`config`, `vault_dir`, `registry` for all 3 projects, `ntfy_url`, `/run/current-system/sw/bin/agy`, and `hooks.json`).
- All three `systemd --user` services active under `default.target`:
  - `obsidian-sync.service`
  - `antigravity-cli-daemon.service`
  - `promptvault-daemon.service`
- `~/.gemini/config/hooks.json` preserves both `"herdr"` and `"promptvault"` `Stop` hooks.

---

## 5. Stage 3 — Linear Starter-Loop Activation (Pending)

The `promptvault linear-poll` implementation, tests, and Home Manager timer module are already shipped in `PromptVault`; activation on `delos` only requires:

1. Adding `linear_api_key` to [`secrets/secrets.yaml`](../../../secrets/secrets.yaml) (`owner = "delos"`).
2. Enabling in [`home/users/delos/default.nix`](../../../home/users/delos/default.nix):
   ```nix
   programs.promptvault.linear = {
     enable = true;
     apiKeyFile = "/run/secrets/linear_api_key";
     interval = "3m";
   };
   ```
3. Configuring `linear` blocks per project in `PromptVault/_config/projects.json` (`agy-draft` for draft-only sessions, `agy` for immediate Turn 1 execution, `agy-started` for deduplication).

---

## 6. Operational Pitfalls & Resolved Issues

| Issue / Risk | Root Cause | Resolution / Built-in Mitigation |
|---|---|---|
| **Home Manager clobber error on `antigravity-cli-daemon.service`** | Stage 1 manual `agy remote-control start` wrote unmanaged unit files under `~/.config/systemd/user/` | Stop unit and remove the unmanaged `~/.config/systemd/user/{antigravity-cli-daemon.service,default.target.wants/antigravity-cli-daemon.service}` before `nh os switch` (do not run `agy remote-control stop`) |
| **`.json` / `.js` files not syncing** | `obsidian-headless` omits `unsupported` file types by default | `ob sync-config --file-types image,audio,video,pdf,unsupported` + enable "Sync all other types" in desktop/iOS Obsidian |
| **Truncated AI responses (~4 KB)** | `transcript.jsonl` truncates `PLANNER_RESPONSE.content` | `promptvault hook stop` reads sibling `transcript_full.jsonl` and skips events where `fullyIdle` is `false` |
| **Headless turns invisible in Remote Control** | `agy remote-control serve` caches `conversation_summaries.db` at startup | `remoteControl.refreshAfterTurn = true` restarts `antigravity-cli-daemon.service` after headless turns |
| **Empty `Untitled.md` tab covering new prompt** | Templater `create_new_note_from_template` opens `target_file` after script returns | Fixed in `PromptVault` `b38d642`: rename stub in place (`app.fileManager.renameFile`) and return `starterContent` via `tR` |
| **`implement-spec` worktree conflicts** | `implement-spec` manages its own integration branch and `.worktrees/` | Default `worktree: false` with per-repo serial queue; opt-in PromptVault worktrees live outside the repo under `~/.cache/promptvault/worktrees/` |
| **Rollback during any `delos` incident** | Need uninterrupted operator workflow | `samos` `~/.gemini/` and local repos remain untouched; `PromptVault/` notes stay continuously synced via Obsidian Sync |
