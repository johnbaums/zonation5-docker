# Portable Zonation 5 image based on the official AppImage distribution:
# https://github.com/zonationteam/Zonation5/releases
#
# The Linux AppImage is x86_64 only. The extract stage runs on the build
# host arch (so Apple Silicon does not need qemu to unpack it); the final
# image is linux/amd64.
#
# Build:
#   ./build.sh
#   docker build --platform=linux/amd64 -t zonation5:3.0 .
#
# Verify:
#   ./smoke-test.sh
#   ./run-examples.sh          # v3.0 manual demos
#
# Run your own project (CLI):
#   docker run --rm --platform=linux/amd64 -v "$PWD":/work -w /work zonation5:3.0 -w --mode=ABF settings.z5 out

ARG ZONATION5_VERSION=v3.0

# --- unpack AppImage without executing the x86_64 runtime ---
# $BUILDPLATFORM keeps extraction on the host arch (e.g. arm64 Mac).
FROM --platform=$BUILDPLATFORM ubuntu:22.04 AS extract

ARG ZONATION5_VERSION
ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates \
      squashfs-tools \
      unzip \
      wget \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /extract

RUN wget -q "https://github.com/zonationteam/Zonation5/releases/download/${ZONATION5_VERSION}/Zonation5_Linux.zip" \
    -O Zonation5_Linux.zip \
 && unzip -q Zonation5_Linux.zip \
 && OFFSET="$(grep -aob 'hsqs' zonation5 | tail -n1 | cut -d: -f1)" \
 && test -n "${OFFSET}" \
 && unsquashfs -o "${OFFSET}" -d squashfs-root zonation5 \
 && chmod -R go=u squashfs-root \
 && rm -f zonation5 Zonation5_Linux.zip

# --- runtime image (matches AppImage architecture) ---
FROM ubuntu:20.04

ARG ZONATION5_VERSION
ARG DEBIAN_FRONTEND=noninteractive

LABEL org.opencontainers.image.title="Zonation 5" \
      org.opencontainers.image.description="Spatial prioritisation (Zonation 5 AppImage, extracted)" \
      org.opencontainers.image.source="https://github.com/zonationteam/Zonation5" \
      org.opencontainers.image.version="${ZONATION5_VERSION}" \
      org.opencontainers.image.licenses="GPL-3.0-or-later"

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      libexpat1 \
      libfontconfig1 \
      libfreetype6 \
      libgl1 \
      libglib2.0-0 \
      libkeyutils1 \
 && rm -rf /var/lib/apt/lists/*

COPY --from=extract /extract/squashfs-root /opt/zonation5/squashfs-root

# AppRun expects APPDIR (see official Apptainer %runscript).
ENV APPDIR=/opt/zonation5/squashfs-root
ENV PATH="${APPDIR}/usr/bin:${PATH}"

RUN printf '%s\n' '#!/bin/bash' 'exec "$APPDIR/AppRun" "$@"' > /usr/local/bin/z5 \
 && cp /usr/local/bin/z5 /usr/local/bin/zonation5 \
 && chmod 755 /usr/local/bin/z5 /usr/local/bin/zonation5

WORKDIR /work

ENTRYPOINT ["z5"]
CMD ["--help"]
