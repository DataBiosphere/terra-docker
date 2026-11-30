#!/bin/bash
# Run `gcloud auth configure-docker --quiet` before running this script
# Example: ./build_all.sh

# Create the ordered list of images to build
# 1- terra-core
# 2- terra-app
# 3- terra-jupyter
# 4- terra-rstudio
# 5- terra-base
# 6- terra-jupyter-base
# 7- terra-jupyter-python
# 8- terra-jupyter-r
# 9- terra-jupyter-gatk
# 10- terra-jupyter-hail
# 11- terra-jupyter-bioconductor
images=("terra-core" "terra-app" "terra-jupyter" "terra-rstudio" "terra-base" "terra-jupyter-base" "terra-jupyter-python" "terra-jupyter-r" "terra-jupyter-gatk" "terra-jupyter-hail" "terra-jupyter-bioconductor")

# Loop over each image to build in the correct order
for image in "${images[@]}"; do
  # Call build.sh with the image to build
  echo "Building and publishing the following image to GCR: $image"
  ./build.sh $image true
done

# Once all images have been built, generate and push the 'terra-docker-versions-new' doc
python scripts/generate_version_docs.py
