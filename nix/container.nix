# ZeroClaw Container Configuration
# A minimal NixOS configuration for running ZeroClaw in a container
#
# Build: nix build .#nixosConfigurations.zeroclaw-container.config.system.build.toplevel
# Run:   nixos-container create zeroclaw --flake .#zeroclaw-container
#        nixos-container start zeroclaw
#        nixos-container root-login zeroclaw

{ config, lib, pkgs, ... }:

{
  # Basic system configuration
  system.stateVersion = "24.05";

  # Enable ZeroClaw service
  services.zeroclaw = {
    enable = true;

    gateway = {
      address = "0.0.0.0";  # Listen on all interfaces in container
      port = 18789;
    };

    model = {
      provider = "anthropic";
      name = "claude-sonnet-4-5";
    };

    # Resource limits (ZeroClaw is lightweight, but set reasonable limits)
    resources = {
      memoryMax = "512M";  # ZeroClaw uses <5MB typically, but allow headroom
      cpuQuota = "200%";   # 2 cores max
    };

    # Health check
    healthCheck = {
      enable = true;
      interval = "60s";
      timeout = "15s";
    };

    # Discord integration
    discord = {
      enable = true;
      tokenFile = "/run/secrets/discord-token";
    };

    # API key
    anthropicKeyFile = "/run/secrets/anthropic-key";

    # Additional configuration
    extraConfig = {
      # Logging
      logging = {
        level = "info";
        format = "json";
      };

      # Agent defaults
      agent = {
        max_concurrent = 4;
        heartbeat_interval = "30m";
      };
    };
  };

  # Minimal container configuration
  boot.isContainer = true;

  # Network configuration
  networking = {
    hostName = "zeroclaw";
    useDHCP = false;
    useHostResolvConf = lib.mkForce false;

    # Firewall
    firewall = {
      enable = true;
      allowedTCPPorts = [ 18789 ];
    };
  };

  # DNS
  services.resolved.enable = true;

  # Create operator user for interactive access
  users.users.operator = {
    isNormalUser = true;
    description = "ZeroClaw Operator";
    extraGroups = [ "zeroclaw" "wheel" ];
    shell = pkgs.bashInteractive;
    initialPassword = "zeroclaw";  # Change in production!
  };

  # Allow operator to sudo
  security.sudo.wheelNeedsPassword = false;

  # Useful packages
  environment.systemPackages = with pkgs; [
    vim
    htop
    curl
    jq
  ];

  # Enable SSH for remote access (optional)
  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = true;  # Use keys in production
    };
  };

  # Journal configuration (matches Sara's logging limits)
  services.journald.extraConfig = ''
    SystemMaxUse=100M
    MaxRetentionSec=7day
  '';

  # Environment variables
  environment.variables = {
    ZEROCLAW_DATA = "/var/lib/zeroclaw";
  };

  # Login banner
  environment.interactiveShellInit = ''
    echo "╔═════════════════════════════════════════╗"
    echo "║          ZeroClaw Container             ║"
    echo "║                                         ║"
    echo "║  Gateway:  http://0.0.0.0:18789         ║"
    echo "║  Data:     /var/lib/zeroclaw            ║"
    echo "║                                         ║"
    echo "║  Commands:                              ║"
    echo "║    zeroclaw status    - Service status  ║"
    echo "║    zeroclaw config    - View config     ║"
    echo "║    zeroclaw channels  - Channel status  ║"
    echo "║    systemctl status zeroclaw            ║"
    echo "║    journalctl -u zeroclaw -f            ║"
    echo "║                                         ║"
    echo "║  Health: systemctl status zeroclaw-health.timer"
    echo "╚═════════════════════════════════════════╝"
  '';

  # ===========================================
  # SECRETS MANAGEMENT
  # ===========================================
  # 
  # Option 1: For development/testing - manual secret files
  # Option 2: For production - use agenix or sops-nix
  #
  # To use agenix:
  # 1. Add agenix to flake inputs
  # 2. Create secrets/secrets.nix with age public keys
  # 3. Encrypt secrets: agenix -e discord-token.age
  # 4. Reference: age.secrets.discord-token.path
  #
  # Example agenix configuration (add to this file when ready):
  #
  # age.secrets.discord-token = {
  #   file = ../secrets/discord-token.age;
  #   owner = "zeroclaw";
  #   group = "zeroclaw";
  #   mode = "400";
  # };
  # 
  # age.secrets.anthropic-key = {
  #   file = ../secrets/anthropic-key.age;
  #   owner = "zeroclaw";
  #   group = "zeroclaw";
  #   mode = "400";
  # };
  #
  # Then update service config:
  #   discord.tokenFile = config.age.secrets.discord-token.path;
  #   anthropicKeyFile = config.age.secrets.anthropic-key.path;
  # ===========================================

  # Development/testing: Create placeholder secret files
  # REMOVE THIS IN PRODUCTION - use agenix/sops-nix instead
  system.activationScripts.zeroclaw-dev-secrets = ''
    mkdir -p /run/secrets
    chmod 700 /run/secrets

    # Create placeholder files if they don't exist
    # In production, these should be managed by agenix/sops-nix
    if [ ! -f /run/secrets/discord-token ]; then
      echo "REPLACE_WITH_DISCORD_TOKEN" > /run/secrets/discord-token
      echo "WARNING: Using placeholder Discord token - replace with real token"
    fi
    if [ ! -f /run/secrets/anthropic-key ]; then
      echo "REPLACE_WITH_ANTHROPIC_KEY" > /run/secrets/anthropic-key
      echo "WARNING: Using placeholder Anthropic key - replace with real key"
    fi

    chown -R zeroclaw:zeroclaw /run/secrets
    chmod 400 /run/secrets/*
  '';
}
