#!/usr/bin/env bash
# Aggregate dist/*.mbtiles.sha256 (+ optional size) into manifest.json.
#
# Usage:
#   ./scripts/write-manifest.sh
#
# Env:
#   REGIONS_JSON   Path to regions.json (default: repo root)
#   OUT_DIR        Directory with .mbtiles / .sha256 (default: dist/)
#   RELEASE_TAG    Tag used in download URLs (default: latest)
#   REPO           owner/repo for GitHub download URLs
#                  (default: $GITHUB_REPOSITORY; required if unset)
#   BUILT_AT       ISO-8601 timestamp (default: now UTC)
#
# Writes $OUT_DIR/manifest.json
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REGIONS_JSON="${REGIONS_JSON:-${ROOT}/regions.json}"
OUT_DIR="${OUT_DIR:-${ROOT}/dist}"
RELEASE_TAG="${RELEASE_TAG:-latest}"
REPO="${REPO:-${GITHUB_REPOSITORY:-}}"
BUILT_AT="${BUILT_AT:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}"

need_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Required command not found: $1" >&2
    exit 1
  fi
}

file_size() {
  local path="$1"
  if [[ -f "${path}" ]]; then
    stat -c%s "${path}" 2>/dev/null || stat -f%z "${path}"
  else
    echo ""
  fi
}

read_sha() {
  local path="$1"
  if [[ -f "${path}" ]]; then
    # sha256sum format: "<hash>  <filename>"
    awk '{print $1}' "${path}"
  else
    echo ""
  fi
}

main() {
  need_cmd jq

  if [[ -z "${REPO}" ]]; then
    echo "REPO or GITHUB_REPOSITORY must be set (owner/repo)" >&2
    exit 1
  fi

  if [[ ! -f "${REGIONS_JSON}" ]]; then
    echo "regions.json not found: ${REGIONS_JSON}" >&2
    exit 1
  fi

  mkdir -p "${OUT_DIR}"
  local base_url="https://github.com/${REPO}/releases/download/${RELEASE_TAG}"
  local tmp entries_file
  tmp="$(mktemp)"
  entries_file="$(mktemp)"

  : > "${entries_file}"
  while IFS= read -r row; do
    local id name country area mbtiles sha_path sha size url
    id="$(jq -r '.id' <<<"${row}")"
    name="$(jq -r '.name' <<<"${row}")"
    country="$(jq -r '.country' <<<"${row}")"
    area="$(jq -r '.geofabrik_area' <<<"${row}")"
    mbtiles="${OUT_DIR}/${id}.mbtiles"
    sha_path="${OUT_DIR}/${id}.mbtiles.sha256"
    sha="$(read_sha "${sha_path}")"
    size="$(file_size "${mbtiles}")"
    # Prefer size from a sidecar if the mbtiles itself was cleaned up.
    if [[ -z "${size}" ]] && [[ -f "${OUT_DIR}/${id}.mbtiles.size" ]]; then
      size="$(tr -d '[:space:]' < "${OUT_DIR}/${id}.mbtiles.size")"
    fi
    url="${base_url}/${id}.mbtiles"

    jq -n \
      --arg id "${id}" \
      --arg name "${name}" \
      --arg country "${country}" \
      --arg geofabrik_area "${area}" \
      --arg url "${url}" \
      --arg sha256 "${sha}" \
      --arg size_bytes "${size}" \
      '{
        id: $id,
        name: $name,
        country: $country,
        geofabrik_area: $geofabrik_area,
        url: $url,
        sha256: (if $sha256 == "" then null else $sha256 end),
        size_bytes: (if $size_bytes == "" then null else ($size_bytes | tonumber) end)
      }' >> "${entries_file}"
  done < <(jq -c '.regions[]' "${REGIONS_JSON}")

  jq -s \
    --arg built_at "${BUILT_AT}" \
    --arg release_tag "${RELEASE_TAG}" \
    --arg repo "${REPO}" \
    --arg base_url "${base_url}" \
    '{
      schema_version: 1,
      built_at: $built_at,
      release_tag: $release_tag,
      repository: $repo,
      base_url: $base_url,
      regions: .
    }' "${entries_file}" > "${tmp}"

  mv -f "${tmp}" "${OUT_DIR}/manifest.json"
  rm -f "${entries_file}"
  echo "Wrote ${OUT_DIR}/manifest.json"
  jq '{built_at, release_tag, region_count: (.regions | length)}' "${OUT_DIR}/manifest.json"
}

main "$@"
