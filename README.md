# MBTiles builds

Monthly OpenMapTiles `.mbtiles` packs via Planetiler, published to GitHub Releases.

## Local build

Needs Docker and `jq`.

```bash
./scripts/build-region.sh <region-id>
./scripts/write-manifest.sh
```

Env: `PLANETILER_IMAGE`, `PLANETILER_XMX` (default `10g`), `PLANETILER_MAXZOOM` (default `14`), `OSM_PBF_URL` (default: looked up in the Geofabrik index). Needs `curl` too; the extract is downloaded before Planetiler runs. Fails if output ≥ 2 GiB.

## License

Scripts/workflow: [MIT](LICENSE).

## Attribution

Published `.mbtiles` contain OpenStreetMap data © OpenStreetMap contributors, licensed under the [Open Database License (ODbL)](https://opendatacommons.org/licenses/odbl/).

Sources: [Geofabrik](https://download.geofabrik.de/) extracts; tiles built with [Planetiler](https://github.com/onthegomap/planetiler) / [OpenMapTiles](https://openmaptiles.org/).
