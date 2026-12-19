#!/bin/sh
# Regenerate the version badge SVG from PKG_VERSION/PKG_RELEASE in the Makefile,
# so the badge shipped in the package can never drift from the package version.
#
# Usage: gen-version-badge.sh [MAKEFILE] [SVG_OUT]
# Defaults: MAKEFILE=<repo>/luci-app-openclash/Makefile,
#           SVG_OUT=<repo>/luci-app-openclash/root/www/luci-static/resources/openclash/img/version.svg
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MAKEFILE=${1:-$SCRIPT_DIR/../Makefile}
SVG_OUT=${2:-$SCRIPT_DIR/../root/www/luci-static/resources/openclash/img/version.svg}

pkg_version=$(sed -n 's/^PKG_VERSION:=//p' "$MAKEFILE" | head -n 1)
pkg_release=$(sed -n 's/^PKG_RELEASE:=//p' "$MAKEFILE" | head -n 1)

if [ -z "$pkg_version" ]; then
	echo "gen-version-badge: PKG_VERSION not found in $MAKEFILE" >&2
	exit 1
fi

if [ -n "$pkg_release" ]; then
	ver="v$pkg_version-$pkg_release"
else
	ver="v$pkg_version"
fi

# shields.io badge geometry at font-size 110: ~61 units per character,
# rect width = textLength/10 + 10, label rect fixed at 97.
len=${#ver}
tl=$((len * 61))
w=$((tl / 10 + 10))
x=$(( (194 + w - 2) * 5 ))
total=$((97 + w))

printf '%s' "<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" width=\"$total\" height=\"20\" role=\"img\" aria-label=\"Current Version: $ver\"><title>Current Version: $ver</title><linearGradient id=\"s\" x2=\"0\" y2=\"100%\"><stop offset=\"0\" stop-color=\"#bbb\" stop-opacity=\".1\"/><stop offset=\"1\" stop-opacity=\".1\"/></linearGradient><clipPath id=\"r\"><rect width=\"$total\" height=\"20\" rx=\"3\" fill=\"#fff\"/></clipPath><g clip-path=\"url(#r)\"><rect width=\"97\" height=\"20\" fill=\"#555\"/><rect x=\"97\" width=\"$w\" height=\"20\" fill=\"#007ec6\"/><rect width=\"$total\" height=\"20\" fill=\"url(#s)\"/></g><g fill=\"#fff\" text-anchor=\"middle\" font-family=\"Verdana,Geneva,DejaVu Sans,sans-serif\" text-rendering=\"geometricPrecision\" font-size=\"110\"><text aria-hidden=\"true\" x=\"495\" y=\"150\" fill=\"#010101\" fill-opacity=\".3\" transform=\"scale(.1)\" textLength=\"870\">Current Version</text><text x=\"495\" y=\"140\" transform=\"scale(.1)\" fill=\"#fff\" textLength=\"870\">Current Version</text><text aria-hidden=\"true\" x=\"$x\" y=\"150\" fill=\"#010101\" fill-opacity=\".3\" transform=\"scale(.1)\" textLength=\"$tl\">$ver</text><text x=\"$x\" y=\"140\" transform=\"scale(.1)\" fill=\"#fff\" textLength=\"$tl\">$ver</text></g></svg>" > "$SVG_OUT"