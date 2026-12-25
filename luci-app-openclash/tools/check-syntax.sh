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

# A script has to be checked with the shell that will actually run it: the
# OpenWrt /bin/sh is busybox ash, and a few scripts here use bash-only syntax.
# Hard-coding one interpreter misjudges the other, so take the name from the
# shebang and fall back to sh for the extensionless files.
interp_of() {
	set -- $(head -n 1 "$1" 2>/dev/null | sed 's/^#!//')
	for _i do
		case "$_i" in
		-*) continue ;;
		esac
		case "$_i" in
		*/*) _p=$_i ;;
		*) _p=$(command -v "$_i" 2>/dev/null) ;;
		esac
		[ -n "$_p" ] && break
	done
	[ -n "${_p-}" ] || _p=sh
	printf '%s' "$_p"
}

# shell scripts (init.d and uci-defaults have no .sh suffix)
for f in $(find "$REPO_ROOT" -name '*.sh' -not -path '*/ui/*' | sort) \
         "$REPO_ROOT/root/etc/init.d/openclash" \
         "$REPO_ROOT/root/etc/uci-defaults/luci-openclash"; do
	check "syntax ${f#"$REPO_ROOT"/}" "$(interp_of "$f")" -n "$f"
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