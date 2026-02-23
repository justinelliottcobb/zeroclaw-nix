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
        description = "Path to file containing Discord bot token (use agenix/sops-nix)";
      };
    };

    anthropicKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Path to file containing Anthropic API key (use agenix/sops-nix)";
    };

    # Resource limits
    resources = {
      memoryMax = lib.mkOption {
        type = lib.types.str;
        default = "512M";
        description = "Maximum memory for the service";
      };

      cpuQuota = lib.mkOption {
        type = lib.types.str;
        default = "200%";
        description = "CPU quota (100% = 1 core)";
      };
    };

    # Health check configuration
    healthCheck = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable health check watchdog";
      };

      interval = lib.mkOption {
        type = lib.types.str;
        default = "60s";
        description = "Health check interval";
      };

      timeout = lib.mkOption {
        type = lib.types.str;
        default = "15s";
        description = "Health check timeout";
      };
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

    # Health check script
    environment.systemPackages = lib.mkIf cfg.healthCheck.enable [
      (pkgs.writeShellScriptBin "zeroclaw-health" ''
        set -e
        ${cfg.package}/bin/zeroclaw gateway health --timeout 10
      '')
    ];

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

        # Security hardening (equivalent to Docker cap_drop: ALL)
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        LockPersonality = true;
        
        # Filesystem access
        ReadWritePaths = [ cfg.dataDir ];
        
        # Resource limits
        MemoryMax = cfg.resources.memoryMax;
        CPUQuota = cfg.resources.cpuQuota;

        # Watchdog for health checking
        WatchdogSec = lib.mkIf cfg.healthCheck.enable cfg.healthCheck.interval;
      };

      # Load secrets from files and generate config
      preStart = ''
        # Ensure directories exist
        mkdir -p ${cfg.dataDir}/workspace
        
        # Generate base config file
        cat > ${cfg.dataDir}/zeroclaw.toml << 'TOML'
${builtins.readFile (settingsFormat.generate "zeroclaw.toml" cfg.settings)}
TOML

        # Inject Anthropic API key if provided
        ${lib.optionalString (cfg.anthropicKeyFile != null) ''
          if [ -f "${cfg.anthropicKeyFile}" ]; then
            ANTHROPIC_KEY=$(cat "${cfg.anthropicKeyFile}")
            echo "" >> ${cfg.dataDir}/zeroclaw.toml
            echo "[providers.anthropic]" >> ${cfg.dataDir}/zeroclaw.toml
            echo "api_key = \"$ANTHROPIC_KEY\"" >> ${cfg.dataDir}/zeroclaw.toml
          fi
        ''}
        
        # Inject Discord token if provided
        ${lib.optionalString (cfg.discord.enable && cfg.discord.tokenFile != null) ''
          if [ -f "${cfg.discord.tokenFile}" ]; then
            DISCORD_TOKEN=$(cat "${cfg.discord.tokenFile}")
            echo "" >> ${cfg.dataDir}/zeroclaw.toml
            echo "[channels.discord]" >> ${cfg.dataDir}/zeroclaw.toml
            echo "token = \"$DISCORD_TOKEN\"" >> ${cfg.dataDir}/zeroclaw.toml
          fi
        ''}
        
        # Secure permissions
        chmod 600 ${cfg.dataDir}/zeroclaw.toml
      '';
    };

    # Health check timer (alternative to watchdog for more control)
    systemd.services.zeroclaw-health = lib.mkIf cfg.healthCheck.enable {
      description = "ZeroClaw Health Check";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${cfg.package}/bin/zeroclaw gateway health";
        TimeoutStartSec = cfg.healthCheck.timeout;
      };
    };

    systemd.timers.zeroclaw-health = lib.mkIf cfg.healthCheck.enable {
      description = "ZeroClaw Health Check Timer";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "2min";
        OnUnitActiveSec = cfg.healthCheck.interval;
        Unit = "zeroclaw-health.service";
      };
    };

    # Open firewall port if needed
    networking.firewall.allowedTCPPorts = 
      lib.mkIf (cfg.gateway.address != "127.0.0.1") [ cfg.gateway.port ];
  };
}
