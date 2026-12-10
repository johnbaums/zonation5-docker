#!/usr/bin/env bash
# Download the official v3.0 manual_and_example_setups.zip and run selected
# manual section 8 examples against the zonation5:3.0 image (CLI, no GUI).
#
# Usage:
#   ./run-examples.sh              # run 1_w
#   ./run-examples.sh 1_w 3_dhW
#   ./run-examples.sh all
#
# Requires: docker, curl, unzip, and a built zonation5:3.0 image.
# The example pack is only published for v3.0 (not v2.1–v2.4).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
EXAMPLES_RELEASE="v3.0"
VERSION="${ZONATION5_VERSION:-${EXAMPLES_RELEASE}}"
TAG="${IMAGE_TAG:-zonation5:${VERSION#v}}"
PLATFORM="${DOCKER_PLATFORM:-linux/amd64}"

CACHE_DIR="${ROOT}/.cache/manual_and_example_setups/${EXAMPLES_RELEASE}"
ZIP_PATH="${CACHE_DIR}/manual_and_example_setups.zip"
ZIP_URL="https://github.com/zonationteam/Zonation5/releases/download/${EXAMPLES_RELEASE}/manual_and_example_setups.zip"
EXTRACT_DIR="${CACHE_DIR}/extract"
DATA_DIR=""

ALL_EXAMPLES=(1_w 2_wrg_wcrg 3_dhW 4_sw 5_ew)

if [[ "${VERSION}" != "${EXAMPLES_RELEASE}" ]]; then
  echo "Official manual examples are only wired for ${EXAMPLES_RELEASE} (got ZONATION5_VERSION=${VERSION})." >&2
  echo "Build/run the ${EXAMPLES_RELEASE} image, or use ./smoke-test.sh for other versions." >&2
  exit 1
fi

if ! docker image inspect "${TAG}" >/dev/null 2>&1; then
  echo "Image ${TAG} not found. Build it first: ZONATION5_VERSION=${EXAMPLES_RELEASE} ${ROOT}/build.sh" >&2
  exit 1
fi

for cmd in curl unzip; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "Missing required command: ${cmd}" >&2
    exit 1
  fi
done

examples_list() {
  local IFS=' '
  echo "${ALL_EXAMPLES[*]}"
}

is_known_example() {
  local candidate="$1"
  local name
  for name in "${ALL_EXAMPLES[@]}"; do
    [[ "${name}" == "${candidate}" ]] && return 0
  done
  return 1
}

resolve_data_dir() {
  if [[ -d "${EXTRACT_DIR}/manual_and_example_setups/example setups and data" ]]; then
    DATA_DIR="${EXTRACT_DIR}/manual_and_example_setups/example setups and data"
  elif [[ -d "${EXTRACT_DIR}/example setups and data" ]]; then
    DATA_DIR="${EXTRACT_DIR}/example setups and data"
  else
    echo "Could not find 'example setups and data' under ${EXTRACT_DIR}" >&2
    exit 1
  fi
}

ensure_examples() {
  mkdir -p "${CACHE_DIR}"
  if [[ ! -f "${ZIP_PATH}" ]]; then
    echo "Downloading ${ZIP_URL} ..."
    curl -fL --retry 3 --retry-delay 2 -o "${ZIP_PATH}.partial" "${ZIP_URL}"
    mv "${ZIP_PATH}.partial" "${ZIP_PATH}"
  else
    echo "Using cached zip: ${ZIP_PATH}"
  fi

  # Re-extract when missing, or when the zip is newer than the extract tree.
  if [[ ! -d "${EXTRACT_DIR}" || "${ZIP_PATH}" -nt "${EXTRACT_DIR}" ]]; then
    echo "Extracting example setups ..."
    rm -rf "${EXTRACT_DIR}"
    mkdir -p "${EXTRACT_DIR}"
    unzip -q "${ZIP_PATH}" -d "${EXTRACT_DIR}"
    # Make extract appear newer than zip for stable -nt checks.
    touch "${EXTRACT_DIR}"
  fi

  resolve_data_dir
}

run_z5() {
  local example="$1"
  local out_dir="$2"
  shift 2

  echo "Running ${TAG} example ${example}: z5 $*"
  rm -rf "${DATA_DIR}/${example}/${out_dir}"
  docker run --rm \
    --platform "${PLATFORM}" \
    -v "${DATA_DIR}:/work" \
    -w "/work/${example}" \
    "${TAG}" \
    "$@"
}

assert_rankmap() {
  local example="$1"
  local out_dir="$2"
  local rankmap="${DATA_DIR}/${example}/${out_dir}/rankmap.tif"

  test -f "${rankmap}" || {
    echo "Example ${example} failed: ${out_dir}/rankmap.tif not produced" >&2
    exit 1
  }
  echo "Example ${example} passed: ${out_dir}/rankmap.tif"
}

run_one() {
  local example="$1"

  if ! is_known_example "${example}"; then
    echo "Unknown example '${example}'. Available: $(examples_list)" >&2
    exit 1
  fi

  case "${example}" in
    1_w)
      run_z5 1_w out_example1 -w --mode=ABF minimal_settings.z5 out_example1
      assert_rankmap 1_w out_example1
      ;;
    2_wrg_wcrg)
      run_z5 2_wrg_wcrg out_wrg -wrg --mode=ABF settings_wcrg.z5 out_wrg
      assert_rankmap 2_wrg_wcrg out_wrg
      run_z5 2_wrg_wcrg out_wcrg -wcrg --mode=ABF settings_wcrg.z5 out_wcrg
      assert_rankmap 2_wrg_wcrg out_wcrg
      ;;
    3_dhW)
      run_z5 3_dhW out -dhW --mode=CAZ2 example_dhW.z5 out
      assert_rankmap 3_dhW out
      ;;
    4_sw)
      run_z5 4_sw out -sw --mode=CAZ2 source_ia_settings.z5 out
      assert_rankmap 4_sw out
      ;;
    5_ew)
      run_z5 5_ew out -ew --mode=ABF cumulative_ia_settings.z5 out
      assert_rankmap 5_ew out
      ;;
  esac
}

ensure_examples

if [[ $# -eq 0 ]]; then
  set -- 1_w
elif [[ $# -eq 1 && "$1" == "all" ]]; then
  set -- "${ALL_EXAMPLES[@]}"
fi

for example in "$@"; do
  run_one "${example}"
done

echo "All requested examples passed."
