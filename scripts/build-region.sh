#!/usr/bin/env bash
# Build one OpenMapTiles MBTiles pack via Planetiler Docker.
#
# Usage:
#   ./scripts/build-region.sh <region-id>
#   ./scripts/build-region.sh niedersachsen
#
# Env:
#   PLANETILER_IMAGE   Docker image (default: openmaptiles/planetiler-openmaptiles:latest)
#   PLANETILER_XMX     JVM heap (default: 10g)
#   PLANETILER_MAXZOOM Max zoom (default: 14)
#   REGIONS_JSON       Path to regions.json (default: repo root)
#   OUT_DIR            Output directory (default: dist/)
#   WORK_DIR           Scratch directory (default: .planetiler-work/)
#
# Writes:
#   $OUT_DIR/<id>.mbtiles
#   $OUT_DIR/<id>.mbtiles.sha256
#   $OUT_DIR/<id>.mbtiles.size
#
# Fails if the .mbtiles is >= 2 GiB (GitHub Release asset hard limit).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REGIONS_JSON="${REGIONS_JSON:-${ROOT}/regions.json}"
OUT_DIR="${OUT_DIR:-${ROOT}/dist}"
WORK_DIR="${WORK_DIR:-${ROOT}/.planetiler-work}"
IMAGE="${PLANETILER_IMAGE:-openmaptiles/planetiler-openmaptiles:latest}"
XMX="${PLANETILER_XMX:-10g}"
MAXZOOM="${PLANETILER_MAXZOOM:-14}"
# GitHub Releases reject assets at or above 2 GiB.
MAX_BYTES=$((2 * 1024 * 1024 * 1024))

usage() {
  cat <<EOF
Build one MBTiles pack from regions.json.

  $0 <region-id>

Region ids are the "id" fields in regions.json (Geofabrik area usually matches).
Requires Docker and jq.
EOF
}

need_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Required command not found: $1" >&2
    exit 1
  fi
}

lookup_area() {
  local id="$1"
  jq -er --arg id "${id}" '
    .regions[] | select(.id == $id) | .geofabrik_area
  ' "${REGIONS_JSON}"
}

lookup_name() {
  local id="$1"
  jq -er --arg id "${id}" '
    .regions[] | select(.id == $id) | .name
  ' "${REGIONS_JSON}"
}

main() {
  if [[ $# -ne 1 ]] || [[ "$1" == "-h" ]] || [[ "$1" == "--help" ]]; then
    usage
    [[ $# -eq 1 ]] && exit 0
    exit 1
  fi

  local id="$1"
  need_cmd docker
  need_cmd jq
  need_cmd sha256sum

  if [[ ! -f "${REGIONS_JSON}" ]]; then
    echo "regions.json not found: ${REGIONS_JSON}" >&2
    exit 1
  fi

  local area name work_pack out_path sha_path size_path size
  area="$(lookup_area "${id}")" || {
    echo "Unknown region id: ${id}" >&2
    echo "Known ids:" >&2
    jq -r '.regions[].id' "${REGIONS_JSON}" >&2
    exit 1
  }
  name="$(lookup_name "${id}")"
  work_pack="${WORK_DIR}/${id}"
  out_path="${OUT_DIR}/${id}.mbtiles"
  sha_path="${OUT_DIR}/${id}.mbtiles.sha256"
  size_path="${OUT_DIR}/${id}.mbtiles.size"

  mkdir -p "${OUT_DIR}" "${work_pack}"
  # Free leftover Docker junk before a large extract.
  docker system prune -f >/dev/null 2>&1 || true

  echo "==> Building ${id} (${name})"
  echo "    Geofabrik area: ${area}"
  echo "    Image: ${IMAGE}  Xmx=${XMX}  maxzoom=${MAXZOOM}"
  echo "    Output: ${out_path}"

  docker run --rm \
    --user "$(id -u):$(id -g)" \
    -e "JAVA_TOOL_OPTIONS=-Xmx${XMX}" \
    -v "${work_pack}:/data" \
    "${IMAGE}" \
    --force \
    --download \
    --area="${area}" \
    --maxzoom="${MAXZOOM}" \
    --output="/data/output.mbtiles"

  if [[ ! -f "${work_pack}/output.mbtiles" ]]; then
    echo "Planetiler did not produce ${work_pack}/output.mbtiles" >&2
    exit 1
  fi

  mv -f "${work_pack}/output.mbtiles" "${out_path}"
  rm -rf "${work_pack}"

  size="$(stat -c%s "${out_path}" 2>/dev/null || stat -f%z "${out_path}")"
  if (( size >= MAX_BYTES )); then
    echo "ERROR: ${out_path} is ${size} bytes (>= 2 GiB Release limit)." >&2
    echo "Lower PLANETILER_MAXZOOM for this region and rebuild." >&2
    exit 1
  fi

  echo "${size}" > "${size_path}"
  (
    cd "${OUT_DIR}"
    sha256sum "${id}.mbtiles" > "${id}.mbtiles.sha256"
  )

  ls -lh "${out_path}" "${sha_path}"
  echo "==> Done ${id} (${size} bytes)"
}

main "$@"
