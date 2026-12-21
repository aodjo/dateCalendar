#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail

# Only stable tags in the checked-out history participate in versioning.
latest=$(git tag --merged HEAD --sort=-version:refname |
    awk '/^v[0-9]+\.[0-9]+\.[0-9]+$/ { print; exit }')
test -n "$latest" || { echo "No stable release tag in history" >&2; exit 1; }
if [[ "$(git rev-parse "$latest^{commit}")" == "$(git rev-parse HEAD)" ]]; then
    version="${latest#v}"
    echo "tagged=true"
else
    version="${latest#v}"
    version="${version%.*}.$((10#${version##*.} + 1))"
    echo "tagged=false"
fi
echo "version=$version"
echo "previous=$latest"
echo "number=$(git rev-list --count HEAD)"
