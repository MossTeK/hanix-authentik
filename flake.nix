{
  description = "Authentik as an independent HaNix application";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/3f27227787106a335d5c3b21852ac12861963cd1";

  outputs = { self, nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      package = pkgs.authentik;
    in {
      packages.${system}.default = package;
      nixosModules.default = ./authentik.nix;
      hanixApps.authentik = {
        schemaVersion = 1;
        appId = "hanix.authentik";
        instanceId = "authentik";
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
        test '${package.version}' = 2025.12.6
        test -f ${./authentik.nix}
        touch "$out"
      '';
    };
}
