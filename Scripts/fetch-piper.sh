#!/bin/bash
# Puts Piper, which reads aloud with the voices of its own, in Vendor/Piper, without the parts Zetesis does not use.
# It is for the Python of fetch-python.sh. Usage: Scripts/fetch-piper.sh [a folder with the wheels already downloaded]
set -euo pipefail

# Each package, its version, its file and what the file must be.
WHEELS="
piper-tts 1.9.3 piper_tts-1.9.3-cp39-abi3-macosx_11_0_arm64.whl 8b45d4c01c5e1489333de5a980e3083015aac380b6b1025083fb032baa195df3
onnxruntime 1.32.0 onnxruntime-1.32.0-cp313-cp313-macosx_14_0_arm64.whl 27bf5dad46355a8a435c9c4e1556464d99ca834ea44e0f452909712068b8821b
numpy 2.6.0 numpy-2.6.0-cp313-cp313-macosx_14_0_arm64.whl fbc338f1c27a76fa66412bd5fb8673ed1e55294463dda15a49deaf59aeec2fa0
protobuf 7.37.1 protobuf-7.37.1-py3-none-any.whl 4bd055200f6efc2ce1a7bdfc73c9849092b2c12b3a3f6be4d39cc1d1c4a7331d
flatbuffers 26.12.11 flatbuffers-26.12.11-py3-none-any.whl d66fbef33012bcb895eed8254f91ced8c3d5ef4ed6019ae3fe96195edd53e6b3
packaging 26.4 packaging-26.4-py3-none-any.whl 81383611a09c1bc0b08b76e0fd5829d7c6824c65b27a6aee339da133f4233ea2
pathvalidate 3.3.1 pathvalidate-3.3.1-py3-none-any.whl 5263baab691f8e1af96092fa5137ee17df5bdfbd6cff1fcac4d6ef4bc2e1735f
"

root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/site"

echo "$WHEELS" | while read -r name version file sum; do
    [ -n "$name" ] || continue
    wheel="${1:-$work}/$file"
    if [ $# -eq 0 ]; then
        # PyPI's own list says where the file is; the sum says that it is the one.
        url=$(curl -fsSL --max-time 60 "https://pypi.org/pypi/$name/$version/json" | grep -o "https://files\.pythonhosted\.org/[^\"]*/$file" | head -1)
        curl -fsSL --max-time 600 -o "$wheel" "$url"
    fi
    echo "$sum  $wheel" | shasum -a 256 -c - >/dev/null || { echo "$file is not the expected one." >&2; exit 1; }
    unzip -q -o "$wheel" -d "$work/site"
done

cd "$work/site"
# Languages without a voice in Zetesis, the training, the web page, and the tests.
rm -rf piper piper_tts/{hebrew,lithuanian,train,templates,img} piper_tts/tashkeel/*.onnx ./*.data
rm -rf onnxruntime/{tools,transformers,quantization,datasets} numpy/f2py numpy/_core/include numpy/_core/lib numpy/random/lib
# Python's part of ONNX Runtime has the whole of it inside.
rm onnxruntime/capi/libonnxruntime.*.dylib
find . \( -name tests -o -name __pycache__ \) -type d -prune -exec rm -rf {} +
find . \( -name '*.pyi' -o -name '*.a' \) -delete

"$root/Vendor/Python/bin/python3" -I -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import piper_tts.voice' "$work/site"
rm -rf "$root/Vendor/Piper"
mv "$work/site" "$root/Vendor/Piper"
du -sh "$root/Vendor/Piper"
