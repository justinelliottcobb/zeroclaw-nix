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

  # Journal configuration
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
    echo "║    journalctl -u zeroclaw -f            ║"
    echo "║                                         ║"
    echo "╚═════════════════════════════════════════╝"
  '';

  # Secrets management (use agenix or sops-nix in production)
  # For now, create placeholder secret files
  system.activationScripts.zeroclaw-secrets = ''
    mkdir -p /run/secrets
    chmod 700 /run/secrets

    # Create placeholder files if they don't exist
    # In production, use agenix or sops-nix to manage these
    if [ ! -f /run/secrets/discord-token ]; then
      echo "DISCORD_TOKEN_PLACEHOLDER" > /run/secrets/discord-token
    fi
    if [ ! -f /run/secrets/anthropic-key ]; then
      echo "ANTHROPIC_API_KEY_PLACEHOLDER" > /run/secrets/anthropic-key
    fi

    chown -R zeroclaw:zeroclaw /run/secrets
    chmod 600 /run/secrets/*
  '';
}
