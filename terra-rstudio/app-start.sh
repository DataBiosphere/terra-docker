#!/bin/bash
# Started by terra-app's /init as the rstudio user.
set -euo pipefail
exec rserver --server-daemonize=0
