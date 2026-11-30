#!/bin/bash
# Creates R's default user library on the persistent disk. Leonardo runs this as root after it mounts
# the disk at /home/rstudio. R adds R_LIBS_USER to .libPaths() only if it exists, and its default
# path includes the R version, so each R version gets its own library.
set -euo pipefail

as_rstudio() { setpriv --reuid=rstudio --regid=users --init-groups env HOME=/home/rstudio "$@"; }

R_LIBS_USER=$(as_rstudio Rscript -e 'cat(path.expand(Sys.getenv("R_LIBS_USER")))')
as_rstudio mkdir -p "${R_LIBS_USER}"
