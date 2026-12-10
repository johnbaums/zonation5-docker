#!/usr/bin/env bash
# Build the Zonation 5 image. Override version with ZONATION5_VERSION=v2.4 ./build.sh
set -euo pipefail

VERSION="${ZONATION5_VERSION:-v3.0}"
TAG="${IMAGE_TAG:-zonation5:${VERSION#v}}"

# Final image must be amd64 (AppImage binaries are x86_64).
PLATFORM="${DOCKER_PLATFORM:-linux/amd64}"

docker build \
  --platform "${PLATFORM}" \
  --build-arg "ZONATION5_VERSION=${VERSION}" \
  -t "${TAG}" \
  "$(cd "$(dirname "$0")" && pwd)"

echo "Built ${TAG} (${PLATFORM})"
echo "Next:"
echo "  ./smoke-test.sh"
if [[ "${VERSION}" == "v3.0" ]]; then
  echo "  ./run-examples.sh           # official v3.0 manual demos"
fi
echo "Or run your own project (see README):"
echo "  docker run --rm --platform ${PLATFORM} -v \"\$PWD\":/work -w /work ${TAG} -w --mode=ABF settings.z5 out"
