# ZeroClaw Nix Deployment

Nix flake for deploying [ZeroClaw](https://github.com/openagen/zeroclaw), a lightweight Rust-based AI assistant.

## Quick Start

```bash
# Build ZeroClaw
nix build

# Run directly
nix run . -- --version

# Enter dev shell
nix develop
```

## Container Deployment

```bash
# Create and start container
sudo nixos-container create zeroclaw --flake .#zeroclaw-container
sudo nixos-container start zeroclaw

# Access container
sudo nixos-container root-login zeroclaw

# View logs
sudo nixos-container run zeroclaw -- journalctl -u zeroclaw -f
```

## Updating ZeroClaw

```bash
# Update ZeroClaw to latest
nix flake update zeroclaw-src

# Rebuild
nix build

# Or rebuild container
sudo nixos-container update zeroclaw --flake .#zeroclaw-container
```

## Configuration

### Secrets (Production)

For production, use [agenix](https://github.com/ryantm/agenix) or [sops-nix](https://github.com/Mic92/sops-nix) for secrets management.

Place secrets in:
- `/run/secrets/discord-token` - Discord bot token
- `/run/secrets/anthropic-key` - Anthropic API key

### NixOS Module Options

```nix
services.zeroclaw = {
  enable = true;
  
  gateway = {
    address = "127.0.0.1";
    port = 18789;
  };
  
  model = {
    provider = "anthropic";
    name = "claude-sonnet-4-5";
  };
  
  discord = {
    enable = true;
    tokenFile = "/run/secrets/discord-token";
  };
  
  anthropicKeyFile = "/run/secrets/anthropic-key";
  
  extraConfig = {
    # Additional TOML config
  };
};
```

## Comparison to Sara (OpenClaw)

| Aspect | Sara (OpenClaw) | ZeroClaw |
|--------|-----------------|----------|
| Runtime | Node.js/Docker | Rust/Nix |
| RAM | >1GB | <5MB |
| Startup | >500ms | <10ms |
| Config | JSON | TOML |
| Updates | Rebuild Docker image | `nix flake update` |

## Directory Structure

```
zeroclaw-nix/
├── flake.nix           # Main flake (package + container)
├── flake.lock          # Pinned dependencies
├── nix/
│   ├── module.nix      # NixOS service module
│   └── container.nix   # Container configuration
├── config/
│   └── zeroclaw.example.toml
├── secrets/            # .gitignored, for local secrets
└── README.md
```
