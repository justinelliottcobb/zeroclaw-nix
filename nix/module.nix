# ZeroClaw NixOS Module
# Provides systemd service configuration for ZeroClaw gateway

flake:

{ config, lib, pkgs, ... }:

let
  cfg = config.services.zeroclaw;
  settingsFormat = pkgs.formats.toml { };
in {
  options.services.zeroclaw = {
    enable = lib.mkEnableOption "ZeroClaw AI assistant gateway";

    package = lib.mkOption {
      type = lib.types.package;
      default = flake.packages.${pkgs.system}.zeroclaw;
      description = "ZeroClaw package to use";
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "zeroclaw";
      description = "User account under which ZeroClaw runs";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "zeroclaw";
      description = "Group under which ZeroClaw runs";
    };

    dataDir = lib.mkOption {
      type = lib.types.path;
      default = "/var/lib/zeroclaw";
      description = "Directory for ZeroClaw data and configuration";
    };

    gateway = {
      address = lib.mkOption {
        type = lib.types.str;
        default = "127.0.0.1";
        description = "Address for gateway to listen on";
      };

      port = lib.mkOption {
        type = lib.types.port;
        default = 18789;
        description = "Port for gateway WebSocket";
      };
    };

    model = {
      provider = lib.mkOption {
        type = lib.types.str;
        default = "anthropic";
        description = "AI model provider";
      };

      name = lib.mkOption {
        type = lib.types.str;
        default = "claude-sonnet-4-5";
        description = "Model name";
      };
    };

    discord = {
      enable = lib.mkEnableOption "Discord integration";

      tokenFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        description = "Path to file containing Discord bot token";
      };
    };

    anthropicKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Path to file containing Anthropic API key";
    };

    extraConfig = lib.mkOption {
      type = lib.types.attrs;
      default = { };
      description = "Additional configuration merged into zeroclaw.toml";
    };

    settings = lib.mkOption {
      type = settingsFormat.type;
      default = { };
      description = "ZeroClaw configuration (zeroclaw.toml)";
    };
  };

  config = lib.mkIf cfg.enable {
    # Build the configuration
    services.zeroclaw.settings = lib.mkMerge [
      {
        gateway = {
          address = cfg.gateway.address;
          port = cfg.gateway.port;
        };

        model = {
          provider = cfg.model.provider;
          name = cfg.model.name;
        };

        memory = {
          backend = "sqlite";
          path = "${cfg.dataDir}/memory.db";
        };

        workspace = {
          path = "${cfg.dataDir}/workspace";
        };
      }
      (lib.mkIf cfg.discord.enable {
        channels.discord = {
          enable = true;
        };
      })
      cfg.extraConfig
    ];

    # Create user and group
    users.users.${cfg.user} = {
      isSystemUser = true;
      group = cfg.group;
      home = cfg.dataDir;
      createHome = true;
      description = "ZeroClaw service user";
    };

    users.groups.${cfg.group} = { };

    # Systemd service
    systemd.services.zeroclaw = {
      description = "ZeroClaw AI Assistant Gateway";
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];

      environment = {
        ZEROCLAW_CONFIG = "${cfg.dataDir}/zeroclaw.toml";
        ZEROCLAW_DATA = cfg.dataDir;
      };

      serviceConfig = {
        Type = "simple";
        User = cfg.user;
        Group = cfg.group;
        WorkingDirectory = cfg.dataDir;
        ExecStart = "${cfg.package}/bin/zeroclaw gateway run";
        Restart = "on-failure";
        RestartSec = "5s";

        # Security hardening
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        ReadWritePaths = [ cfg.dataDir ];

        # Resource limits
        MemoryMax = "512M";
        CPUQuota = "200%";
      };

      # Load secrets from files
      preStart = ''
        # Generate config file
        cat > ${cfg.dataDir}/zeroclaw.toml << 'TOML'
        ${builtins.readFile (settingsFormat.generate "zeroclaw.toml" cfg.settings)}
        TOML

        # Inject secrets if provided
        ${lib.optionalString (cfg.anthropicKeyFile != null) ''
          ANTHROPIC_KEY=$(cat ${cfg.anthropicKeyFile})
          sed -i "s|ANTHROPIC_API_KEY_PLACEHOLDER|$ANTHROPIC_KEY|g" ${cfg.dataDir}/zeroclaw.toml
        ''}
        ${lib.optionalString (cfg.discord.tokenFile != null) ''
          DISCORD_TOKEN=$(cat ${cfg.discord.tokenFile})
          sed -i "s|DISCORD_TOKEN_PLACEHOLDER|$DISCORD_TOKEN|g" ${cfg.dataDir}/zeroclaw.toml
        ''}
      '';
    };

    # Open firewall port if needed
    networking.firewall.allowedTCPPorts = 
      lib.mkIf (cfg.gateway.address != "127.0.0.1") [ cfg.gateway.port ];
  };
}
