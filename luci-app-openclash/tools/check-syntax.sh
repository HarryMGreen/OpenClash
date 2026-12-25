#!/bin/sh
# Syntax-check every shell, Lua, and C source in the package, so a broken
# edit fails before it reaches a router.
#
# Usage: sh luci-app-openclash/tools/check-syntax.sh
set -u

REPO_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
fail=0

check() {
	name=$1
	shift
	if "$@" >/dev/null 2>&1; then
		printf '%-58s OK\n' "$name"
	else
		printf '%-58s FAIL\n' "$name"
		fail=1
	fi
}

# shell scripts (init.d and uci-defaults have no .sh suffix)
for f in $(find "$REPO_ROOT" -name '*.sh' -not -path '*/ui/*' | sort) \
         "$REPO_ROOT/root/etc/init.d/openclash" \
         "$REPO_ROOT/root/etc/uci-defaults/luci-openclash"; do
	check "syntax ${f#"$REPO_ROOT"/}" sh -n "$f"
done

# Lua (package names differ: luac, luac5.1, ...)
LUAC=""
for c in luac luac5.1 luac5.3 luac5.4; do
	if command -v "$c" >/dev/null 2>&1; then LUAC=$c; break; fi
done
if [ -n "$LUAC" ]; then
	for f in $(find "$REPO_ROOT" -name '*.lua' | sort); do
		check "lua -p ${f#"$REPO_ROOT"/}" "$LUAC" -p "$f"
	done
else
	echo "no lua compiler found; skipping Lua checks" >&2
fi

# C
if command -v cc >/dev/null 2>&1; then
	check "cc (po2lmo)" cc -fsyntax-only \
		"$REPO_ROOT/tools/po2lmo/src/po2lmo.c" \
		"$REPO_ROOT/tools/po2lmo/src/template_lmo.c"
fi

if [ "$fail" -ne 0 ]; then
	echo "::error::syntax check failed" >&2
	exit 1
fi
echo "all checks passed"