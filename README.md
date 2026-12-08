This repo provides the base images for custom cloud environments in [Terra](https://app.terra.bio), run by Leonardo.
It contains only base images. Images built on top of them, including the Terra-maintained Python, R, GATK, Hail and
Bioconductor images, are built in their own repositories.

## Contributing

Make sure to go through the [contributing guide](CONTRIBUTING.md) as you make changes to this repo.

# Base images

```
terra-core              shared OS layer
├── terra-jupyter       Jupyter code path: Jupyter, Python, R kernel
└── terra-app           RStudio code path, no tool
    └── terra-rstudio   + R and RStudio Server
```

| Image | Built on | Use it for |
|---|---|---|
| [terra-core](terra-core/README.md) | `ubuntu:26.04` | Nothing directly. It holds what every image needs: basic tools, the locale, and `welder-user` (UID 1001). |
| [terra-jupyter](terra-jupyter/README.md) | `terra-core` | A custom Jupyter image (Notebook 7, JupyterLab 4, Python 3.13). |
| [terra-app](terra-app/README.md) | `terra-core` | Your own single-container web app (for example a Shiny or Node app) that runs as a Terra cloud environment. |
| [terra-rstudio](terra-rstudio/README.md) | `terra-app` | A custom RStudio image (R 4.x from CRAN, RStudio Server). |

The base images are not listed in Terra UI's image dropdown: users build custom images on them.

## How the images relate

Leonardo runs a cloud environment on one of two code paths, **Jupyter** or **RStudio**. It picks the
path from the image's environment variables (`RSTUDIO_HOME` first, then `JUPYTER_HOME`), and each
path expects different users, files and start commands. The images follow those two paths:

- **`terra-core`** is not tied to either path. Do not build on it directly: Leonardo cannot run an
  image that has neither contract.
- **`terra-jupyter`** has the Jupyter path's contract (the `jupyter` user, UID 1002, `/etc/jupyter`,
  Leonardo's extensions) and Jupyter itself.
- **`terra-app`** has the RStudio path's contract (`RSTUDIO_HOME`, the `rstudio` user, UID 1000, the
  files Leonardo edits, and `/init`) but no tool. Its `/init` runs your `/etc/terra/app-start.sh`,
  which must serve HTTP on port 8001. Despite the path's name, the app does not have to be RStudio.
- **`terra-rstudio`** is `terra-app` with R and RStudio Server added and `app-start.sh` filled in.

`terra-jupyter` cannot build on `terra-app`: `RSTUDIO_HOME` would make Leonardo run it on the
RStudio path.

Which base to use:

| You want | Base |
|---|---|
| Jupyter with your packages | `terra-jupyter` |
| RStudio with your packages | `terra-rstudio` |
| Your own web app | `terra-app` |

`terra-base` 1.x and the `terra-jupyter-*` images are no longer built from this repo. Their published tags stay in
`us.gcr.io/broad-dsp-gcr-public`. New custom Jupyter images should use `terra-jupyter`.

# How to create your own custom image
Custom images must use a Terra base image, so that Leonardo can run them.
* Add `FROM us.gcr.io/broad-dsp-gcr-public/{base}:{version}` to your Dockerfile, with `{base}` from the table above.
* Customize your image. Each base image's README lists what you must not change.
* Publish the image to GAR or Docker Hub.
  * If you use Docker Hub, the image **must be public**.
* Use the published image location when you create the cloud environment in Terra.
  * Docker Hub image example: `[image name]:[tag]`
  * GAR image example: `us.gcr.io/repository/[image name]:[tag]`
* Things to keep in mind:
  - Leonardo mounts the persistent disk over the home directory (`/home/jupyter` or `/home/rstudio`). Files that your
    image puts there are hidden at runtime. Install software under `/opt` or `/usr/local`.
  - Custom images can take longer to start than Terra-supported images, because `docker pull` takes a few minutes.
    If the image is too large, VM creation can time out.

# Development
## Using git secrets
Make sure git secrets is installed:
```
brew install git-secrets
```
Ensure git-secrets is run: If you use the rsync script to run locally you can skip this step

```
cp -r hooks/ .git/hooks/
chmod 755 .git/hooks/apply-git-secrets.sh
```

## Testing an image locally

Build an image and the base images it needs:
```
./build_smoke_test_image.sh terra-jupyter
```
This tags each image as `{name}:smoke-test`. Each image has its own tests, which CI also runs:
```
./terra-app/tests/contract_test.sh terra-app:smoke-test
./terra-jupyter/tests/contract_test.sh terra-jupyter:smoke-test
./terra-jupyter/tests/browser_smoke_test.sh terra-jupyter:smoke-test
./terra-rstudio/tests/contract_test.sh terra-rstudio:smoke-test
./terra-rstudio/tests/browser_smoke_test.sh terra-rstudio:smoke-test
```

On Apple Silicon, the images build and run as `linux/amd64` under emulation. Jupyter kernels can hang under
emulation; set `SKIP_KERNEL_CHECKS=1` for the contract test and rely on CI for the kernel checks.

Do not run `build.sh` locally: it pushes to the remote registry and deletes the local image when it completes.

Running locally has some limitations compared to running through Terra:
- there are no service account credentials
- there are no environment variables like `GOOGLE_PROJECT`, `WORKSPACE_NAME`, `WORKSPACE_BUCKET`, etc
- there is no workspace syncing (Welder)

To launch an image through Terra, go to https://app.terra.bio or your BEE's UI, select a workspace, enter your image
in the "Custom Image" field, and click Create.

## Publishing a test image

To test an image in a BEE without a release, push it under a test tag only:
```
docker tag terra-jupyter:smoke-test us.gcr.io/broad-dsp-gcr-public/terra-jupyter:test-{ticket}-{short sha}
docker push us.gcr.io/broad-dsp-gcr-public/terra-jupyter:test-{ticket}-{short sha}
```
Do not push a release version or `latest` this way.

## Releasing an image

- Update the version in `config/conf.json` and the image's `CHANGELOG.md`.
- If you change `terra-core`, update the `FROM` line of `terra-app` and `terra-jupyter`, and bump their versions.
  If you change `terra-app`, do the same for `terra-rstudio`.
- After the PR merges, run the `Publish image to GCR` GitHub action for each image. `build.sh` refuses to overwrite a
  version that already exists.

## Config

`config/conf.json` holds the configuration used by the build scripts and by the jobs that read this repo:

- this repo's `build.sh` and `scripts/generate_version_docs.py`
- Leonardo's `leonardo-custom-image` Jenkins job, which selects the images to bake into Leonardo's GCE and Dataproc
  VM images

`image_data` also has entries for images that are built in other repositories (they have no directory here). Keep
these entries: Terra UI's image list and Leonardo's VM images come from them. When one of those images releases a new
version, update its `version` here.

Each entry in `image_data`:
```
{
    "name": "terra-jupyter",      //the name of the image. Matches its directory, when the image is built in this repo

    "base_label": "Minimal",      //the base name used in the UI for this image. This is appended with some information about the packages in this image.

    "tools": ["python"],          //the tools present in this image. see the top-level "tools" array for valid entries.
                                  //The significance of 'tools' is that there is expected to be an entry in the documentation specifying the version of this tool
                                  //If you wish to add a tool, you will need to add a handler to the function get_doc_builder in generate_package_docs.py

    "packages": { "python": ["pandas"] },               //The packages that we wish to single out to display to the user at a later date.
                                  //The difference between a package and a tool is that a tool can have a set of packages associated with it (i.e. pip packages for python)
                                  // A package  must have a tool associated with it
    "version": "1.0.0",           //The current version the image is at

    "automated_flags": {          //Flags used as control flow for scripts

        "generate_docs": true,    //Whether documentation should be auto-generated for this image. This is superceded by the build flag (i.e. if build=false, this flag is ignored)

        "build": true,            //Whether the image is published. Leonardo's custom image job only reads images with build=true

        "include_in_custom_dataproc": true,  //Whether or not the jenkins job that builds the custom dataproc image should include this image.
                                            //This is superceded by the build flag
        "include_in_ui": true, // Whether or not this should be included in the .json file that power the terra ui dropdown for available images
        "include_in_custom_gce": true, //Whether or not the jenkins job that builds the custom gce image should include this image.
                                 //This is superceded by the build flag
        "requires_spark": true // Whether or not this image requires a dataproc cluster to run (as opposed to most, which just need a GCE VM)
    }
},
```

## Scripts

The scripts folder has scripts used for building.
- `generate_package_docs.py` This script is run once by build.sh each time an image is built. It is used to generate a .json with the versions for the packages in the image.
- `generate_version_docs.py` This script is run by `build_all.sh`. It builds the master version file that Terra UI
  uses for its image list, from `config/conf.json`, `config/community_images.json` and
  `config/legacy_static_images.json`. For an image built in another repo, it reads that image's package docs from the
  docs bucket, so that repo must publish them there.
- `check_config.py` checks that `config/conf.json`, `build_all.sh` and the publish workflow agree with the image
  directories. CI runs it on each PR.

## Push Images to GCR

To push images to Broad managed Google Container Registry``gcr.io/broad-dsp-gcr-public``, manually trigger ``Publish image to GCR `` Github action and choose the image to push.
