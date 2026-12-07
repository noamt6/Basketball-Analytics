#!/usr/bin/env bash
# Build the static site for Cloudflare (Workers static assets, see wrangler.jsonc):
# copy ONLY what the dashboard serves into site_dist/ (so data/, infra/,
# scripts/ ... are never published).
#
#   Workers Builds:  build command   bash scripts/build_site.sh
#                    deploy command  npx wrangler deploy
#                    variable        SKIP_DEPENDENCY_INSTALL=1 (no pip/npm needed)
#   Local preview:     bash scripts/build_site.sh && python -m http.server -d site_dist 8000
#
# dashboard.html is also published as index.html so "/" works without a
# rewrite, and old links to /dashboard.html keep working.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=site_dist
rm -rf "$OUT"
mkdir -p "$OUT"

for f in dashboard.html data.json insights.json og-image.png; do
  [[ -f "$f" ]] || { echo "build_site: missing $f" >&2; exit 1; }
  cp "$f" "$OUT/"
done
cp dashboard.html "$OUT/index.html"
cp cloudflare/_headers "$OUT/_headers"
cp -r games "$OUT/games"

# Sanity: every game file made it, and we stay inside the free-plan asset limits
# (20,000 files per deployment, 25 MiB per file).
src=$(find games -type f | wc -l)
dst=$(find "$OUT/games" -type f | wc -l)
[[ "$src" -eq "$dst" ]] || { echo "build_site: games/ copied $dst of $src files" >&2; exit 1; }
total=$(find "$OUT" -type f | wc -l)
[[ "$total" -le 20000 ]] || { echo "build_site: $total files > 20,000 free-plan limit" >&2; exit 1; }
big=$(find "$OUT" -type f -size +25M)
[[ -z "$big" ]] || { echo "build_site: files over 25 MiB: $big" >&2; exit 1; }

echo "build_site: $total files in $OUT/ ($(du -sh "$OUT" | cut -f1))"
