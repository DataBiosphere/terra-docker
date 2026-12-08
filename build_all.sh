#!/bin/bash
# Run `gcloud auth configure-docker --quiet` before running this script
# Example: ./build_all.sh

# Create the ordered list of images to build
# 1- terra-core
# 2- terra-app
# 3- terra-jupyter
# 4- terra-rstudio
images=("terra-core" "terra-app" "terra-jupyter" "terra-rstudio")

# Loop over each image to build in the correct order
for image in "${images[@]}"; do
  # Call build.sh with the image to build
  echo "Building and publishing the following image to GCR: $image"
  ./build.sh $image true
done

# Once all images have been built, generate and push the 'terra-docker-versions-new' doc
python scripts/generate_version_docs.py
