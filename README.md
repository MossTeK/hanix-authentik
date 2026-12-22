# HaNix Authentik application

This repository packages Authentik as an independent HaNix registry application.
It uses the fleet PostgreSQL service and a local Redis unit; secrets are supplied
as runtime SOPS file paths by the private fleet.

Enable it from a fleet group with `services.hanix.hanixapp.authentik.enabled = true;`
and configure its database host, SOPS secret paths, storage, and `auth.mossmsp.com`
VIP route there.
