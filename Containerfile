ARG FEDORA_MAJOR_VERSION=45
ARG AKMODS_NVIDIA_IMAGE=ghcr.io/ublue-os/akmods-nvidia-open:main-${FEDORA_MAJOR_VERSION}
ARG BASE_IMAGE=ghcr.io/ublue-os/base-main:latest
ARG BUILD_NVIDIA=N
ARG BUILD_DESKTOP=Y
ARG PADDLEFISH_DEV_OWNER=

FROM ${AKMODS_NVIDIA_IMAGE} AS akmods_nvidia

FROM ${BASE_IMAGE} AS shikane_builder

RUN dnf5 install -y cargo && \
    CARGO_HOME=/tmp/cargo cargo install --locked --root /out shikane && \
    rm -rf /tmp/cargo /var/cache/dnf /var/cache/libdnf5

FROM ${BASE_IMAGE}

# Re-declare so these are available inside RUN instructions of this stage.
ARG BUILD_DESKTOP=Y
ARG BUILD_NVIDIA=N
ARG PADDLEFISH_DEV_OWNER=

# Fail loudly (instead of silently skipping a feature) if a gate is unset or
# invalid. Without this, a missing gate variable would quietly produce an image
# missing desktop steps and the build would still "succeed".
RUN \
    case "${BUILD_DESKTOP}" in Y|N) ;; *) echo "BUILD_DESKTOP must be Y or N (got '${BUILD_DESKTOP}')" >&2; exit 1;; esac && \
    case "${BUILD_NVIDIA}" in Y|N) ;; *) echo "BUILD_NVIDIA must be Y or N (got '${BUILD_NVIDIA}')" >&2; exit 1;; esac && \
    case "${PADDLEFISH_DEV_OWNER}" in \
        ""|*[!a-z0-9-]*) echo "PADDLEFISH_DEV_OWNER must be a lowercase GitHub owner (letters, digits, '-') (got '${PADDLEFISH_DEV_OWNER}')" >&2; exit 1;; \
    esac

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
COPY --from=shikane_builder /out/bin/shikane /usr/local/bin/shikane
COPY --from=shikane_builder /out/bin/shikanectl /usr/local/bin/shikanectl

# User presets are policy, not enablement: apply Shikane's target link at
# image build time so it works for users created by installers as well as
# users created by first boot.
RUN if [ "${BUILD_DESKTOP}" = "Y" ]; then \
        install -d /etc/systemd/user/graphical-session.target.wants && \
        ln -s /usr/lib/systemd/user/shikane.service \
            /etc/systemd/user/graphical-session.target.wants/shikane.service; \
    fi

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

# Dev container runner, plus the GHCR owner baked for registry pulls from the
# installed OS.
COPY scripts/paddlefish-dev /usr/local/bin/paddlefish-dev
RUN install -d /usr/share/paddlefish && \
    printf '%s\n' "${PADDLEFISH_DEV_OWNER}" > /usr/share/paddlefish/dev-owner && \
    chmod 0644 /usr/share/paddlefish/dev-owner

RUN rm -rf /tmp/scripts /tmp/nvim.root /.gitkeep /run/dnf /var/log/dnf5.log \
         /var/cache/libdnf5 /var/lib/dnf/repos /var/cache/ldconfig/aux-cache

RUN bootc container lint
