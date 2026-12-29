{
  description = "Authentik as an independent HaNix application";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/3f27227787106a335d5c3b21852ac12861963cd1";

  outputs = { self, nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      package = pkgs.authentik;
      iconPackage = pkgs.runCommand "hanix-authentik-icon" { } ''
        install -Dm444 ${./assets/hanix-app.svg} "$out/share/hanix/icon.svg"
      '';
      lightIconPackage = pkgs.runCommand "hanix-authentik-light-icon" { } ''
        install -Dm444 ${./assets/hanix-app-light.svg} "$out/share/hanix/icon.svg"
      '';
      testSystem = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          ({ lib, ... }: {
            options.services.hanix.hanixapp.authentik = {
              enabled = lib.mkOption { type = lib.types.bool; default = false; };
              storage = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
              };
            };
          })
          ./authentik.nix
          {
            system.stateVersion = "24.11";
            services.hanix.hanixapp.authentik = {
              enabled = true;
              package = package;
              databaseHost = "192.0.2.10";
              databasePasswordFile = "/run/secrets/postgresql";
              secretKeyFile = "/run/secrets/authentik";
              bootstrapEmailFile = "/run/secrets/email";
              bootstrapPasswordFile = "/run/secrets/password";
              storage = [ "/srv/hanix/apps/authentik" ];
            };
          }
        ];
      };
    in {
      packages.${system} = { default = package; hanixIcon = iconPackage; hanixIconLight = lightIconPackage; };
      nixosModules.default = ./authentik.nix;
      hanixApps.authentik = {
        schemaVersion = 1;
        appId = "hanix.authentik";
        instanceId = "authentik";
        title = "Authentik";
        description = "Identity and single sign-on for HaNix.";
        icon = "/assets/apps/authentik.svg";
        lightIcon = "/assets/apps/light/authentik.svg";
        iconAsset = iconPackage;
        lightIconAsset = lightIconPackage;
        sourceRevision = if self ? rev then self.rev else if self ? dirtyRev then self.dirtyRev else "uncommitted";
        version = package.version;
        systems = [ system ];
        capabilities = { web = true; sso = true; storage = true; vip = true; };
        module = self.nixosModules.default;
        inherit package;
        units = [ "redis-authentik.service" "authentik-env.service" "authentik-migrate.service" "authentik-bootstrap-env.service" "authentik-server.service" "authentik-worker.service" ];
        mainUnit = "authentik-server.service";
        port = 9000;
        readiness = "http";
        readinessPath = "/-/health/live/";
        startupTimeout = 600;
        shutdownTimeout = 120;
        resources = { cpuShares = 250; memoryBytes = 1610612736; };
        dependencies = [ "postgresql" ];
        storage = [ "/srv/hanix/apps/authentik" ];
      };
      checks.${system}.application = pkgs.runCommand "hanix-authentik-contract" { } ''
        test -x ${package}/bin/ak
        test -s ${iconPackage}/share/hanix/icon.svg
        test -s ${lightIconPackage}/share/hanix/icon.svg
        test '${package.version}' = 2025.12.6
        test '${testSystem.config.systemd.services.authentik-migrate.serviceConfig.Type}' = oneshot
        test '${toString testSystem.config.systemd.services.authentik-migrate.serviceConfig.RemainAfterExit}' = 1
        test '${toString (builtins.length testSystem.config.systemd.services.authentik-migrate.wantedBy)}' = 0
        test '${toString (builtins.length testSystem.config.systemd.services.authentik-server.wantedBy)}' = 0
        test '${toString (pkgs.lib.hasInfix "AUTHENTIK_CERT_DISCOVERY_DIR=%s/certs" testSystem.config.systemd.services.authentik-env.script)}' = 1
        touch "$out"
      '';
    };
}
