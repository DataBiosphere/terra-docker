FROM us.gcr.io/broad-dsp-gcr-public/terra-app:0.0.1

LABEL maintainer="DSP Analysis Team <dsp-analysis@broadinstitute.org>"

# want the command to fail due to an error at any stage in the pipe: https://github.com/hadolint/hadolint/wiki/DL4006
SHELL ["/usr/bin/bash", "-o", "pipefail", "-c"]

ENV DEBIAN_FRONTEND=noninteractive

ENV RSTUDIO_SERVER_VERSION=2026.11.1-204
ENV RSTUDIO_SERVER_SHA256=9119d8a833dc3ffb12c27f66d9f42e35159fdf57da18c640608c82dfa3e8c1d2

#################
# Install Prerequisites
#################
RUN apt-get update && apt-get install -yq --no-install-recommends \
    gnupg \
    dirmngr \
    nano \
    # gcc compiler, for R packages built from source
    build-essential \
    git \
    wget \
    bzip2 \
    # system libraries that common R packages (curl, xml2, httr, openssl, gert, ragg, systemfonts) build against
    libcurl4-openssl-dev \
    libxml2-dev \
    libssl-dev \
    libgit2-dev \
    libfontconfig1-dev \
    libfreetype-dev \
    libharfbuzz-dev \
    libfribidi-dev \
    libpng-dev \
    libjpeg-dev \
    libtiff-dev \
    zlib1g-dev \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

#######################
# CUDA runtime, as in nvidia/cuda:13.5.0-base-ubuntu26.04
#######################
ENV NV_CUDA_CUDART_VERSION=13.5.37-1
RUN curl -fsSLo /tmp/cuda-keyring.deb https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2604/x86_64/cuda-keyring_1.1-1_all.deb \
    && dpkg -i /tmp/cuda-keyring.deb \
    && rm /tmp/cuda-keyring.deb \
    && apt-get update && apt-get install -yq --no-install-recommends \
        cuda-cudart-13-5=${NV_CUDA_CUDART_VERSION} \
        cuda-toolkit-13-5-config-common=${NV_CUDA_CUDART_VERSION} \
        cuda-toolkit-13-config-common=${NV_CUDA_CUDART_VERSION} \
        cuda-toolkit-config-common=${NV_CUDA_CUDART_VERSION} \
        cuda-compat-13-5 \
    && echo "/usr/local/cuda/lib64" >> /etc/ld.so.conf.d/nvidia.conf \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*
ENV CUDA_VERSION=13.5.0
ENV PATH=/usr/local/nvidia/bin:/usr/local/cuda/bin:${PATH}
ENV LD_LIBRARY_PATH=/usr/local/nvidia/lib:/usr/local/nvidia/lib64:/usr/local/cuda/lib64
ENV NVIDIA_VISIBLE_DEVICES=all
ENV NVIDIA_DRIVER_CAPABILITIES=compute,utility
ENV NVIDIA_REQUIRE_CUDA="cuda>=13.5"

############
# Install R
############
RUN mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://cloud.r-project.org/bin/linux/ubuntu/marutter_pubkey.asc | gpg --dearmor -o /etc/apt/keyrings/cran.gpg \
    && . /etc/os-release \
    && echo "deb [signed-by=/etc/apt/keyrings/cran.gpg] https://cloud.r-project.org/bin/linux/ubuntu ${VERSION_CODENAME}-cran40/" > /etc/apt/sources.list.d/cran.list \
    && apt-get update && apt-get install -yq --no-install-recommends r-base r-base-dev \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*
# Leonardo appends environment variables to /usr/local/lib/R/etc/Renviron.site, but CRAN's R reads
# /etc/R/Renviron.site.
RUN ln -sf /etc/R/Renviron.site /usr/local/lib/R/etc/Renviron.site

#######################
# RStudio Server
#######################
RUN curl -fsSLo /tmp/rstudio-server.deb https://download2.rstudio.org/server/jammy/amd64/rstudio-server-${RSTUDIO_SERVER_VERSION}-amd64.deb \
    && echo "${RSTUDIO_SERVER_SHA256}  /tmp/rstudio-server.deb" | sha256sum -c - \
    && apt-get update && apt-get install -yq --no-install-recommends /tmp/rstudio-server.deb \
    && rm /tmp/rstudio-server.deb \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*
ENV PATH=/usr/lib/rstudio-server/bin:${PATH}

# /init runs app-start.sh as rstudio, so rserver runs as that user and owns its state directories.
COPY rserver.conf database.conf $RSTUDIO_HOME/
COPY scripts $RSTUDIO_HOME/scripts
COPY app-start.sh /etc/terra/app-start.sh
RUN chmod +x /etc/terra/app-start.sh $RSTUDIO_HOME/scripts/*.sh \
    && mkdir -p /var/lib/rstudio-server /var/run/rstudio-server /var/log/rstudio/rstudio-server \
    && chown -R rstudio:users /var/lib/rstudio-server /var/run/rstudio-server /var/log/rstudio

