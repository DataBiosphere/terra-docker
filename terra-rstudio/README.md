# terra-rstudio image

The base image for custom RStudio images in [Terra](https://app.terra.bio/), run by Leonardo as a
cloud environment. Use `us.gcr.io/broad-dsp-gcr-public/terra-rstudio:{version}`.

## Image contents

`terra-rstudio` extends [`terra-app`](../terra-app/README.md) (Ubuntu 26.04) with:

- R 4.x from CRAN (`resolute-cran40`), with `r-base-dev` and `build-essential` to build packages
- RStudio Server (open source)
- Headers that common R packages build against: curl, libxml2, OpenSSL, libgit2, fontconfig,
  FreeType, HarfBuzz, FriBiDi, libpng, libjpeg, libtiff, zlib
- The CUDA 13.5 runtime. On GPU runtimes Leonardo mounts the driver at `/usr/local/nvidia`.
- `git`, `nano`, `wget`

It has no Bioconductor and no R packages beyond R's own. Add them in your image or install them in
the session.

To see the complete contents of this image please see the [Dockerfile](./Dockerfile).

## Building on terra-rstudio

```dockerfile
FROM us.gcr.io/broad-dsp-gcr-public/terra-rstudio:1.0.0

RUN Rscript -e "install.packages(c('tidyverse', 'BiocManager'), repos = 'https://cloud.r-project.org')"
```

Things to know:

- Leonardo mounts the persistent disk at `/home/rstudio`. Files your image puts there are hidden at
  runtime. Install packages into the site library (the default when you run `Rscript` as root in the
  Dockerfile).
- Packages that users install in the session go to R's user library on the persistent disk
  (`~/R/x86_64-pc-linux-gnu-library/{R version}`), so they survive restarts.
- R sessions get `GOOGLE_PROJECT`, `RUNTIME_NAME`, `OWNER_EMAIL` and the runtime's custom
  environment variables from `Renviron.site`, which Leonardo writes at startup.
- Keep `/etc/terra/app-start.sh`, `/etc/rstudio/rserver.conf` and the `rstudio` user as they are.

## How it runs

Leonardo starts the container with `tail -f /dev/null`, runs the setup steps in its `gce-init.sh`,
then calls `/init`. `terra-app`'s `/init` runs `/etc/terra/app-start.sh` as the `rstudio` user, which
starts `rserver` in the foreground. Because `rserver` is not root, `rserver.conf` sets
`server-user=rstudio` and the image gives `rstudio` its state directories (`/var/lib/rstudio-server`,
`/var/run/rstudio-server`, `/var/log/rstudio`).

| Leonardo step | What the image provides |
|---|---|
| `/etc/rstudio/scripts/set_up_package_dir.sh` | Creates R's default user library on the disk |
| Appends variables to `/usr/local/lib/R/etc/Renviron.site` | A link to `/etc/R/Renviron.site`, which CRAN's R reads |
| `sed -i` on `/etc/rstudio/rserver.conf` | The file, with `www-address=0.0.0.0` and `www-port=8001` |
| Writes `~/.config/rstudio/rstudio-prefs.json` and `chown rstudio:users` | The `rstudio` user from `terra-app` |
| `R -e '1+1'` | R on `PATH` |
| `/init`, then `GET /` through the proxy | `rserver` on `0.0.0.0:8001` with `auth-none=1`. Like every RStudio Server, `/` redirects to the auth-none sign-in, which returns to `/` |

## Testing

```bash
./build_smoke_test_image.sh terra-rstudio
./terra-rstudio/tests/contract_test.sh terra-rstudio:smoke-test
./terra-rstudio/tests/browser_smoke_test.sh terra-rstudio:smoke-test
```

`contract_test.sh` runs Leonardo's RStudio setup steps against the image with an empty home mounted
like the persistent disk. `browser_smoke_test.sh` opens the IDE in headless Chromium behind a proxy
that strips Leonardo's `/proxy/{project}/{runtime}/rstudio` prefix and runs R code in the console.
