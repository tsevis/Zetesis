#!/bin/bash
# Puts the Python that ships inside the app in Vendor/Python, without the parts the engine does not use.
# Usage: Scripts/fetch-python.sh [an archive already downloaded]
set -euo pipefail

RELEASE=20261215
FILE="cpython-3.13.18+${RELEASE}-aarch64-apple-darwin-install_only_stripped.tar.gz"
SHA256=d48c41b0e03bb060c3a87e18b00e4b1947671fb0286fa6c9066e1637f40c82c8
URL="https://github.com/astral-sh/python-build-standalone/releases/download/${RELEASE}/${FILE/+/%2B}"

root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

archive=${1:-$work/python.tar.gz}
[ $# -gt 0 ] || curl -fL --max-time 600 -o "$archive" "$URL"
echo "$SHA256  $archive" | shasum -a 256 -c - >/dev/null || { echo "The archive is not the expected one." >&2; exit 1; }

tar xzf "$archive" -C "$work"
cd "$work/python"
rm -rf include share lib/pkgconfig lib/tcl* lib/tk* lib/itcl* lib/thread* lib/libtcl* lib/libtk*
find bin -mindepth 1 ! -name python3 ! -name python3.13 -delete
cd lib/python3.13
rm -rf site-packages ensurepip idlelib tkinter turtle.py turtledemo pydoc_data test lib-dynload/_tkinter* config-*
find . -name __pycache__ -type d -prune -exec rm -rf {} +

"$work/python/bin/python3" -I -B -c 'import sqlite3; sqlite3.connect(":memory:").execute("create virtual table t using fts5(a)")'
mkdir -p "$root/Vendor"
rm -rf "$root/Vendor/Python"
mv "$work/python" "$root/Vendor/Python"
du -sh "$root/Vendor/Python"
