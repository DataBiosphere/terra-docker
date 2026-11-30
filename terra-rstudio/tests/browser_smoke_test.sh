#!/bin/bash
# Starts terra-rstudio the way Leonardo does, behind a proxy that strips Leonardo's path prefix, and
# runs browser_smoke_test.py against it from a Playwright container on the same Docker network.
# Example: ./terra-rstudio/tests/browser_smoke_test.sh terra-rstudio:smoke-test
set -euo pipefail

IMAGE=${1:-terra-rstudio:smoke-test}
PLAYWRIGHT_IMAGE=mcr.microsoft.com/playwright/python:v1.65.2-noble
NETWORK=terra-rstudio-browser-$$
SERVER=terra-rstudio-$$
PROXY=proxy-$$
PREFIX=/proxy/test-project/test-runtime/rstudio
TESTS_DIR=$(cd "$(dirname "$0")" && pwd)

# The container's users own what they wrote to the mounted home, so delete it as root in a container.
remove_home() {
  [[ -n "${HOME_DIR:-}" ]] || return 0
  docker run --rm -u root -v "${HOME_DIR}:/h" --entrypoint find "${IMAGE}" /h -mindepth 1 -delete >/dev/null 2>&1 || true
  rm -rf "${HOME_DIR}"
}
cleanup() {
  docker rm -f "${SERVER}" "${PROXY}" >/dev/null 2>&1 || true
  docker network rm "${NETWORK}" >/dev/null 2>&1 || true
  remove_home
}
trap cleanup EXIT

docker network create "${NETWORK}" >/dev/null
HOME_DIR=$(mktemp -d)
chmod 777 "${HOME_DIR}"
docker run -d --name "${SERVER}" --network "${NETWORK}" --entrypoint tail -v "${HOME_DIR}:/home/rstudio" \
  -e USER=rstudio -e GOOGLE_PROJECT=test-project -e RUNTIME_NAME=test-runtime \
  "${IMAGE}" -f /dev/null >/dev/null
docker exec "${SERVER}" /bin/bash -c '/etc/rstudio/scripts/set_up_package_dir.sh \
  && echo "GOOGLE_PROJECT=$GOOGLE_PROJECT" >> /usr/local/lib/R/etc/Renviron.site'
docker exec -d "${SERVER}" /init

# Leonardo's proxy forwards ${PREFIX}/... to the container's port 8001 without the prefix.
docker run -d --name "${PROXY}" --network "${NETWORK}" nginx:stable /bin/sh -c "cat > /etc/nginx/conf.d/default.conf <<CONF
map \\\$http_upgrade \\\$connection_upgrade { default upgrade; '' close; }
server {
  listen 80;
  location ${PREFIX}/ {
    proxy_pass http://${SERVER}:8001/;
    proxy_http_version 1.1;
    proxy_set_header Upgrade \\\$http_upgrade;
    proxy_set_header Connection \\\$connection_upgrade;
    proxy_read_timeout 300s;
  }
}
CONF
exec nginx -g 'daemon off;'" >/dev/null

for _ in $(seq 1 90); do
  if docker exec "${SERVER}" curl -sf -o /dev/null http://localhost:8001/; then break; fi
  sleep 2
done

docker run --rm --network "${NETWORK}" -v "${TESTS_DIR}:/tests:ro" "${PLAYWRIGHT_IMAGE}" \
  /bin/bash -c "pip install -q playwright==1.65.2 && python /tests/browser_smoke_test.py http://${PROXY}${PREFIX}"
