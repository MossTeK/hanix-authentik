{ config, lib, ... }:

let
  cfg = config.services.hanix.hanixapp.authentik;
  runtimeEnv = "/run/authentik/environment";
in {
  options.services.hanix.hanixapp.authentik = {
    package = lib.mkOption { type = lib.types.package; default = null; };
    domain = lib.mkOption { type = lib.types.str; default = "auth.mossmsp.com"; };
    databaseHost = lib.mkOption { type = lib.types.str; };
    databasePasswordFile = lib.mkOption { type = lib.types.path; };
    secretKeyFile = lib.mkOption { type = lib.types.path; };
    dataPath = lib.mkOption {
      type = lib.types.str;
      default = "/srv/hanix/apps/authentik";
    };
  };

  config = lib.mkIf cfg.enabled {
    assertions = [
      {
        assertion = cfg.package != null;
        message = "enabled HaNix Authentik app requires its pinned package";
      }
      {
        assertion = builtins.elem cfg.dataPath cfg.storage;
        message = "Authentik media must use its declared fleet storage path";
      }
    ];
    users.groups.authentik = { };
    users.users.authentik = {
      isSystemUser = true;
      group = "authentik";
      home = cfg.dataPath;
    };

    services.redis.servers.authentik = {
      enable = true;
      bind = "127.0.0.1";
      port = 6379;
    };

    systemd.tmpfiles.rules = [
      "d ${cfg.dataPath} 0750 authentik authentik -"
      "d ${cfg.dataPath}/media 0750 authentik authentik -"
      "d /run/authentik 0700 root root -"
    ];

    systemd.services.redis-authentik.wantedBy = lib.mkForce [ ];
    systemd.services.authentik-env = {
      description = "Prepare Authentik runtime environment from SOPS secrets";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      before = [ "authentik-migrate.service" ];
      requires = [ "redis-authentik.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        password=$(cat ${cfg.databasePasswordFile})
        key=$(cat ${cfg.secretKeyFile})
        umask 0077
        {
          printf 'AUTHENTIK_POSTGRESQL__HOST=%s\n' ${lib.escapeShellArg cfg.databaseHost}
          printf 'AUTHENTIK_POSTGRESQL__USER=authentik\n'
          printf 'AUTHENTIK_POSTGRESQL__NAME=authentik\n'
          printf 'AUTHENTIK_POSTGRESQL__PASSWORD=%s\n' "$password"
          printf 'AUTHENTIK_REDIS__HOST=127.0.0.1\n'
          printf 'AUTHENTIK_SECRET_KEY=%s\n' "$key"
          printf 'AUTHENTIK_LISTEN__HTTP=0.0.0.0:9000\n'
          printf 'AUTHENTIK_STORAGE__MEDIA__BACKEND=file\n'
          printf 'AUTHENTIK_STORAGE__MEDIA__ROOT=%s/media\n' ${lib.escapeShellArg cfg.dataPath}
        } > ${runtimeEnv}
      '';
    };

    systemd.services.authentik-migrate = {
      description = "Apply Authentik database migrations";
      requires = [ "authentik-env.service" "redis-authentik.service" ];
      after = [ "authentik-env.service" "redis-authentik.service" "network-online.target" ];
      wants = [ "network-online.target" ];
      serviceConfig = {
        Type = "oneshot";
        User = "authentik";
        Group = "authentik";
        WorkingDirectory = cfg.dataPath;
        EnvironmentFile = runtimeEnv;
        ExecStart = "${cfg.package}/bin/authentik migrate";
      };
    };

    systemd.services.authentik-server = {
      description = "Authentik web server";
      requires = [ "authentik-migrate.service" ];
      after = [ "authentik-migrate.service" "network-online.target" ];
      wants = [ "network-online.target" ];
      wantedBy = lib.mkForce [ ];
      serviceConfig = {
        User = "authentik";
        Group = "authentik";
        WorkingDirectory = cfg.dataPath;
        EnvironmentFile = runtimeEnv;
        ExecStart = "${cfg.package}/bin/authentik server";
        Restart = "on-failure";
        RestartSec = "10s";
      };
    };

    systemd.services.authentik-worker = {
      description = "Authentik background worker";
      requires = [ "authentik-migrate.service" ];
      after = [ "authentik-migrate.service" "network-online.target" ];
      wants = [ "network-online.target" ];
      wantedBy = lib.mkForce [ ];
      serviceConfig = {
        User = "authentik";
        Group = "authentik";
        WorkingDirectory = cfg.dataPath;
        EnvironmentFile = runtimeEnv;
        ExecStart = "${cfg.package}/bin/authentik worker";
        Restart = "on-failure";
        RestartSec = "10s";
      };
    };
  };
}
