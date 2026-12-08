#!/usr/bin/env bash
set -Eeuo pipefail

# Called over SSH by server-deploy.yml. Production secrets stay on the server.
ROOT="${1:?Missing deployment root}"
SHA="${2:?Missing commit SHA}"
[[ "$ROOT" =~ ^/[a-zA-Z0-9_./-]+$ && "$ROOT" != *..* ]] || { echo "Invalid deploy root" >&2; exit 1; }
[[ "$SHA" =~ ^[0-9a-f]{40}$ ]] || { echo "Invalid commit SHA" >&2; exit 1; }

RELEASE_DIR="$ROOT/releases/$SHA"
SHARED_ENV="$ROOT/shared/.env.production"
[[ -f "$RELEASE_DIR/compose.prod.yaml" ]] || { echo "Release compose file missing" >&2; exit 1; }
[[ -f "$SHARED_ENV" ]] || { echo "Missing server-side $SHARED_ENV" >&2; exit 1; }
command -v docker >/dev/null || { echo "Docker not installed" >&2; exit 1; }
docker compose version >/dev/null || { echo "Docker Compose v2 required" >&2; exit 1; }

ln -sfn "$SHARED_ENV" "$RELEASE_DIR/.env.production"
cd "$RELEASE_DIR"
compose=(docker compose --project-name agropolia --env-file .env.production -f compose.prod.yaml)
"${compose[@]}" config --quiet

# Build backend, worker and React frontend on the target server.
"${compose[@]}" build --pull backend-api backend-worker client

# Preserve persistent volumes. Migrate before switching application services.
"${compose[@]}" up -d --wait postgres redis nats
"${compose[@]}" run --rm --no-deps backend-api alembic upgrade head
"${compose[@]}" up -d --wait

# Verify both real application services before marking this release current.
"${compose[@]}" exec -T backend-api python -c \
  "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health/ready', timeout=10)"
"${compose[@]}" exec -T client wget -q -O /dev/null http://127.0.0.1/

# This is a release marker, not automatic rollback of already replaced containers.
ln -sfn "$RELEASE_DIR" "$ROOT/current.next"
mv -Tf "$ROOT/current.next" "$ROOT/current"
printf 'Deployed: %s\n' "$SHA"
