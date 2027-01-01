#!/bin/bash
# SPDX-License-Identifier: MIT
# Build RPMs from the latest stable Erebine binaries.
#
# Resolves the latest release of Erebine/binaries, downloads the Linux
# binaries for one architecture, and packages them with rpmbuild. Nothing is
# compiled, so any host can package either architecture.
#
# Env:
#   TAG       release tag to package (default: latest stable release)
#   ARCH      x86_64 or aarch64 (default: this host's)
#   GH_TOKEN  optional GitHub token for API/download requests
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="Erebine/binaries"
ARCH="${ARCH:-$(uname -m)}"

AUTH=()
[ -n "${GH_TOKEN:-}" ] && AUTH=(-H "Authorization: Bearer ${GH_TOKEN}")

if [ -z "${TAG:-}" ]; then
  TAG="$(curl -fsSL ${AUTH[@]+"${AUTH[@]}"} \
    "https://api.github.com/repos/${REPO}/releases/latest" \
    | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -1)"
fi
[ -n "$TAG" ] || { echo "could not resolve the latest release tag"; exit 1; }
VERSION="${TAG#v}"

WORK="$HERE/build"
SOURCES="$WORK/SOURCES"
mkdir -p "$SOURCES"

# The release's generated licensing metadata, fetched into %{_sourcedir} for
# the tag being packaged. erebine-license.spec.inc is generated from the
# dependency pins THIS tag's binaries were linked from; the specs %include it
# and take their License: tag from its per-binary SPDX expression. LICENSE and
# THIRD_PARTY_NOTICES are the texts each package installs as %license
# (Source100 and Source101). Releases cut before the licensing change carry
# none of the three; packaging one fails here rather than producing a package
# whose License: tag states only Erebine's own terms. Fetched before the
# binaries so an unpackageable tag fails without downloading them.
for asset in erebine-license.spec.inc LICENSE THIRD_PARTY_NOTICES; do
  curl -fSL ${AUTH[@]+"${AUTH[@]}"} -o "$SOURCES/$asset" \
    "https://github.com/${REPO}/releases/download/${TAG}/${asset}" \
    || { echo "release ${TAG} has no ${asset} asset: it predates the generated"; \
         echo "licensing metadata. Package a release that carries it."; exit 1; }
done

for bin in erectl erebine-eim-agent erebine-eem-agent; do
  echo "==> ${bin}-Linux-${ARCH} (${TAG})"
  curl -fSL ${AUTH[@]+"${AUTH[@]}"} -o "$SOURCES/$bin" \
    "https://github.com/${REPO}/releases/download/${TAG}/${bin}-Linux-${ARCH}"
  chmod 0755 "$SOURCES/$bin"
done

# Systemd units and env-file templates.
cp "$HERE"/systemd/* "$SOURCES"/

for spec in "$HERE"/SPECS/*.spec; do
  echo "==> rpmbuild $(basename "$spec")"
  rpmbuild -bb "$spec" --target "$ARCH" \
    --define "pkgver $VERSION" \
    --define "erebine_tag $TAG" \
    --define "_topdir $WORK" \
    --define "_sourcedir $SOURCES"
done

echo "==> packages:"
find "$WORK/RPMS" -name '*.rpm'
