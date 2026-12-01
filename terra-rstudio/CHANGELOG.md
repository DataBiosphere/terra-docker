## 1.0.0 - 11/30/2026

- Extends `terra-app:0.0.1` (Ubuntu 26.04)
- R 4.x from CRAN (`resolute-cran40`) and RStudio Server 2026.11.1-204
- CUDA 13.5 runtime, as in `nvidia/cuda:13.5.0-base-ubuntu26.04`
- `rserver` runs as the `rstudio` user, started by `terra-app`'s `/init`
- `/usr/local/lib/R/etc/Renviron.site` links to `/etc/R/Renviron.site`, so the variables Leonardo writes reach R sessions
- `set_up_package_dir.sh` creates the user library on the persistent disk

Image URL: `us.gcr.io/broad-dsp-gcr-public/terra-rstudio:1.0.0`
