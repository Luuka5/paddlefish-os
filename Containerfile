ARG FEDORA_MAJOR_VERSION=44
ARG AKMODS_NVIDIA_IMAGE=ghcr.io/ublue-os/akmods-nvidia-open:main-${FEDORA_MAJOR_VERSION}
ARG BASE_IMAGE=ghcr.io/ublue-os/base-main:latest
ARG BUILD_NVIDIA=N
ARG BUILD_DESKTOP=Y

FROM ${AKMODS_NVIDIA_IMAGE} AS akmods_nvidia

FROM ${BASE_IMAGE}

# Re-declare so these are available inside RUN instructions of this stage.
ARG BUILD_DESKTOP=Y
ARG BUILD_NVIDIA=N

# Fail loudly (instead of silently skipping a feature) if a gate is unset or
# invalid. Without this, a missing gate variable would quietly produce an image
# missing desktop steps and the build would still "succeed".
RUN \
    case "${BUILD_DESKTOP}" in Y|N) ;; *) echo "BUILD_DESKTOP must be Y or N (got '${BUILD_DESKTOP}')" >&2; exit 1;; esac && \
    case "${BUILD_NVIDIA}" in Y|N) ;; *) echo "BUILD_NVIDIA must be Y or N (got '${BUILD_NVIDIA}')" >&2; exit 1;; esac

COPY system_files/all/ /
COPY scripts/base.sh /tmp/scripts/base.sh

# Runs before the variant overlay so this (heavy) layer is shared and cached
# once across all variants.
RUN /tmp/scripts/base.sh

RUN --mount=type=bind,source=system_files/server,target=/tmp/server \
    --mount=type=bind,source=system_files/desktop,target=/tmp/desktop \
    --mount=type=bind,source=system_files/desktop-nvidia,target=/tmp/desktop-nvidia \
    if [ "${BUILD_DESKTOP}" = "N" ]; then cp -a /tmp/server/. /; fi && \
    if [ "${BUILD_DESKTOP}" = "Y" ]; then cp -a /tmp/desktop/. /; fi && \
    if [ "${BUILD_NVIDIA}" = "Y" ]; then cp -a /tmp/desktop-nvidia/. /; fi

COPY scripts/ /tmp/scripts/

RUN /tmp/scripts/nvim-plugins.sh

RUN if [ "${BUILD_DESKTOP}" = "Y" ]; then /tmp/scripts/niri.sh; fi

RUN if [ "${BUILD_DESKTOP}" = "Y" ]; then /tmp/scripts/gui-apps.sh; fi

RUN if [ "${BUILD_DESKTOP}" = "Y" ]; then /tmp/scripts/flatpak-apps.sh; fi

RUN if [ "${BUILD_DESKTOP}" = "Y" ]; then /tmp/scripts/power.sh; fi

RUN if [ "${BUILD_DESKTOP}" = "Y" ]; then glib-compile-schemas /usr/share/glib-2.0/schemas; fi

RUN if [ "${BUILD_DESKTOP}" = "N" ]; then /tmp/scripts/server.sh; fi

RUN --mount=type=bind,from=akmods_nvidia,src=/rpms,dst=/tmp/akmods-nv-rpms \
    if [ "${BUILD_NVIDIA}" = "Y" ]; then /tmp/scripts/nvidia-repo.sh; fi

RUN if [ "${BUILD_NVIDIA}" = "Y" ]; then /tmp/scripts/nvidia-mesa.sh; fi

RUN --mount=type=bind,from=akmods_nvidia,src=/rpms,dst=/tmp/akmods-nv-rpms \
    if [ "${BUILD_NVIDIA}" = "Y" ]; then /tmp/scripts/nvidia-install.sh; fi

RUN if [ "${BUILD_NVIDIA}" = "Y" ]; then /tmp/scripts/nvidia-verify.sh; fi

RUN if [ "${BUILD_NVIDIA}" = "Y" ]; then /tmp/scripts/nvidia-finalize.sh; fi

RUN rm -rf /tmp/scripts /tmp/nvim.root /.gitkeep /run/dnf /var/log/dnf5.log \
         /var/cache/libdnf5 /var/lib/dnf/repos /var/cache/ldconfig/aux-cache

RUN bootc container lint
