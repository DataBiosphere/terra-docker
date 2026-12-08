#!/bin/bash
# Runs Leonardo's RStudio setup steps (gce-init.sh) against the image, starts RStudio with /init, and
# checks the result.
# Example: ./terra-rstudio/tests/contract_test.sh terra-rstudio:smoke-test
set -euo pipefail

IMAGE=${1:-terra-rstudio:smoke-test}
CONTAINER=terra-rstudio-contract-$$
PROJECT=test-project
RUNTIME=test-runtime

# The container's users own what they wrote to the mounted home, so delete it as root in a container.
remove_home() {
  [[ -n "${HOME_DIR:-}" ]] || return 0
  docker run --rm -u root -v "${HOME_DIR}:/h" --entrypoint find "${IMAGE}" /h -mindepth 1 -delete >/dev/null 2>&1 || true
  rm -rf "${HOME_DIR}"
}
cleanup() { docker rm -f "${CONTAINER}" >/dev/null 2>&1 || true; remove_home; }
trap cleanup EXIT

check() {
  local description=$1
  shift
  if "$@"; then
    echo "PASS: ${description}"
  else
    echo "FAIL: ${description}"
    exit 1
  fi
}
run() { docker exec "${CONTAINER}" /bin/bash -c "$1"; }
as_rstudio() { docker exec -u rstudio -e HOME=/home/rstudio "${CONTAINER}" /bin/bash -c "$1"; }

check "R and RStudio Server are installed" \
  docker run --rm --entrypoint /bin/bash "${IMAGE}" -c 'R --version | grep -q "^R version 4\." && rstudio-server version | grep -q "^2026\."'
check "the CUDA runtime is installed" \
  docker run --rm --entrypoint /bin/bash "${IMAGE}" -c 'test -f /usr/local/cuda/lib64/libcudart.so.13'

# Start the container the way Leonardo's rstudio-docker-compose-gce.yaml does: entrypoint replaced,
# persistent disk mounted over /home/rstudio, runtime variables in the environment.
HOME_DIR=$(mktemp -d)
chmod 777 "${HOME_DIR}"
printf 'MY_CUSTOM_VAR=custom-value\n' > "${HOME_DIR}.env"
docker run -d --name "${CONTAINER}" --entrypoint tail -v "${HOME_DIR}:/home/rstudio" \
  -e USER=rstudio -e GOOGLE_PROJECT="${PROJECT}" -e CLUSTER_NAME="${RUNTIME}" -e RUNTIME_NAME="${RUNTIME}" \
  -e OWNER_EMAIL=owner@example.com -e RSTUDIO_USER_HOME=/home/rstudio --env-file "${HOME_DIR}.env" \
  "${IMAGE}" -f /dev/null >/dev/null

# The RStudio block of gce-init.sh, in order. Steps outside `retry` fail Leonardo's init.
check "set_up_package_dir.sh succeeds" run '/etc/rstudio/scripts/set_up_package_dir.sh'
check "runtime variables can be appended to Renviron.site" run 'echo "GOOGLE_PROJECT=$GOOGLE_PROJECT
CLUSTER_NAME=$CLUSTER_NAME
RUNTIME_NAME=$RUNTIME_NAME
OWNER_EMAIL=$OWNER_EMAIL
SHOULD_BACKGROUND_SYNC=true
RSTUDIO_USER_HOME=$RSTUDIO_USER_HOME" >> /usr/local/lib/R/etc/Renviron.site'
docker cp "${HOME_DIR}.env" "${CONTAINER}:/usr/local/lib/R/etc/custom_env_vars.env"
rm -f "${HOME_DIR}.env"
check "custom variables can be appended to Renviron.site" \
  run 'cat /usr/local/lib/R/etc/custom_env_vars.env >> /usr/local/lib/R/etc/Renviron.site'
check "sed on rserver.conf succeeds" run 'sed -i "s/127.0.0.1/0.0.0.0/g" /etc/rstudio/rserver.conf'
check "RStudio preferences can be written and chowned" run 'mkdir -p $RSTUDIO_USER_HOME/.config/rstudio \
  && echo "{\"auto_save_idle_ms\": 10000}" > $RSTUDIO_USER_HOME/.config/rstudio/rstudio-prefs.json \
  && chown -R rstudio:users $RSTUDIO_USER_HOME/.config'
check "R warm-up runs" run "R -e '1+1' >/dev/null"
docker exec -d "${CONTAINER}" /init

# What R sessions see. RStudio sessions read the same Renviron.site as Rscript.
check "R reads the runtime and custom variables Leonardo wrote" as_rstudio \
  "Rscript -e 'stopifnot(Sys.getenv(\"GOOGLE_PROJECT\") == \"${PROJECT}\", Sys.getenv(\"MY_CUSTOM_VAR\") == \"custom-value\")'"
check "the user library is on the persistent disk and first in .libPaths()" as_rstudio \
  "Rscript -e 'stopifnot(startsWith(.libPaths()[1], \"/home/rstudio/R/\"))'"
check "rstudio has passwordless sudo" as_rstudio 'sudo -n true'
check "a package installs into the user library" as_rstudio \
  "Rscript -e 'install.packages(\"jsonlite\", repos = \"https://cloud.r-project.org\", quiet = TRUE); stopifnot(startsWith(find.package(\"jsonlite\"), \"/home/rstudio/R/\"))'"

ready=false
for _ in $(seq 1 60); do
  if run 'curl -sf -o /dev/null http://localhost:8001/'; then ready=true; break; fi
  sleep 2
done
check "RStudio serves on 0.0.0.0:8001" ${ready}
# RStudio answers / with a redirect to its auth-none sign-in, which sets a cookie and returns to /.
# rocker/rstudio, the base of AnVIL's RStudio image, answers the same way.
check "a browser reaches the IDE through the auth-none sign-in" run 'curl -sfL -c /tmp/jar -b /tmp/jar \
  -A "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0 Safari/537.36" \
  -o /tmp/ide.html -w "%{url_effective}" http://localhost:8001/ | grep -q ":8001/$" && grep -qi "rstudio" /tmp/ide.html'
check "rserver runs as rstudio" run 'test "$(ps -o user= -C rserver | head -1)" = rstudio'

echo "All terra-rstudio contract checks passed"
