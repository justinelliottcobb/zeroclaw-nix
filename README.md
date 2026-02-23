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

## Security Features

### Systemd Hardening

The NixOS module applies comprehensive security hardening:

| Feature | Description |
|---------|-------------|
| `NoNewPrivileges` | Prevents privilege escalation |
| `ProtectSystem=strict` | Read-only system directories |
| `ProtectHome=true` | No access to home directories |
| `PrivateTmp=true` | Isolated /tmp |
| `PrivateDevices=true` | No device access |
| `RestrictAddressFamilies` | Only IPv4/IPv6/Unix sockets |
| `RestrictNamespaces` | No namespace creation |
| `MemoryMax` | Memory limit (default 512M) |
| `CPUQuota` | CPU limit (default 200%) |

### Health Checks

Health monitoring via systemd timer:

```bash
# Check health manually
zeroclaw gateway health

# View health check status
systemctl status zeroclaw-health.timer
journalctl -u zeroclaw-health
```

## Secrets Management

### Development (Placeholder)

For testing, placeholder secrets are created at:
- `/run/secrets/discord-token`
- `/run/secrets/anthropic-key`

Replace with real values:
```bash
sudo nixos-container run zeroclaw -- sh -c 'echo "your-token" > /run/secrets/discord-token'
sudo nixos-container run zeroclaw -- sh -c 'echo "sk-ant-xxx" > /run/secrets/anthropic-key'
sudo nixos-container run zeroclaw -- systemctl restart zeroclaw
```

### Production (Agenix)

For production, use [agenix](https://github.com/ryantm/agenix) for encrypted secrets.

**Setup:**

1. Generate an age key:
   ```bash
   mkdir -p ~/.config/agenix
   age-keygen -o ~/.config/agenix/key.txt
   ```

2. Copy and edit secrets configuration:
   ```bash
   cp nix/secrets.example.nix secrets/secrets.nix
   # Edit to add your public keys
   ```

3. Create encrypted secrets:
   ```bash
   cd secrets
   agenix -e discord-token.age   # Enter your Discord token
   agenix -e anthropic-key.age   # Enter your Anthropic key
   ```

4. Use production container:
   ```bash
   sudo nixos-container create zeroclaw --flake .#zeroclaw-container-prod
   ```

## Configuration

### NixOS Module Options

```nix
services.zeroclaw = {
  enable = true;
  
  gateway = {
    address = "127.0.0.1";  # "0.0.0.0" for container
    port = 18789;
  };
  
  model = {
    provider = "anthropic";
    name = "claude-sonnet-4-5";
  };
  
  resources = {
    memoryMax = "512M";
    cpuQuota = "200%";
  };
  
  healthCheck = {
    enable = true;
    interval = "60s";
    timeout = "15s";
  };
  
  discord = {
    enable = true;
    tokenFile = "/run/secrets/discord-token";
  };
  
  anthropicKeyFile = "/run/secrets/anthropic-key";
  
  extraConfig = {
    logging.level = "info";
    agent.max_concurrent = 4;
  };
};
```

## Migration from OpenClaw/Sara

ZeroClaw includes built-in migration from OpenClaw:

```bash
# Preview migration
zeroclaw migrate openclaw --source /path/to/openclaw/config --dry-run

# Run migration
zeroclaw migrate openclaw --source /path/to/openclaw/config
```

This migrates:
- Memory/conversation history
- Session state

Manual migration needed for:
- Configuration (JSON → TOML)
- Cron jobs
- Device pairings (re-pair Discord, dashboard)

## Comparison to Sara (OpenClaw)

| Aspect | Sara (OpenClaw) | ZeroClaw |
|--------|-----------------|----------|
| Runtime | Node.js/Docker | Rust/Nix |
| RAM | >1GB | <5MB |
| Binary | ~28MB | ~14MB |
| Startup | >500ms | <10ms |
| Config | JSON | TOML |
| Updates | Rebuild Docker | `nix flake update` |
| Security | Docker caps | systemd hardening |
| Health | Docker healthcheck | systemd timer |

## Directory Structure

```
zeroclaw-nix/
├── flake.nix              # Main flake (package + containers)
├── flake.lock             # Pinned dependencies
├── nix/
│   ├── module.nix         # NixOS service module
│   ├── container.nix      # Container configuration
│   └── secrets.example.nix
├── config/
│   └── zeroclaw.example.toml
├── secrets/               # .gitignored, for agenix secrets
│   ├── secrets.nix        # Key configuration
│   ├── discord-token.age  # Encrypted Discord token
│   └── anthropic-key.age  # Encrypted API key
└── README.md
```

## Troubleshooting

### Service won't start
```bash
journalctl -u zeroclaw -e
zeroclaw doctor
```

### Health check failing
```bash
systemctl status zeroclaw-health
zeroclaw gateway health --verbose
```

### Secrets not loading
```bash
ls -la /run/secrets/
cat /var/lib/zeroclaw/zeroclaw.toml | grep -A2 providers
```
