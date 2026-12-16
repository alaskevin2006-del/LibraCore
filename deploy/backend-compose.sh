#!/bin/sh
set -eu
exec docker compose -p libracore_backend_v1 \
  -f /srv/libracore/releases/backend-20261207/deploy/compose.backend-host.yaml "$@"
