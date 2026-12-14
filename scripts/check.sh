#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if command -v node >/dev/null 2>&1; then
    node --test tests/*.test.cjs
fi
cmake -S . -B build -DCMAKE_BUILD_TYPE=RelWithDebInfo
cmake --build build
cmake --build build --target all_qmllint
status=0
timeout 5 env QT_QPA_PLATFORM=offscreen ./build/kana-flick >/tmp/kana-flick-smoke.log 2>&1 || status=$?
if [ "$status" -ne 0 ] && [ "$status" -ne 124 ]; then
    cat /tmp/kana-flick-smoke.log >&2
    exit 1
fi
cat /tmp/kana-flick-smoke.log >&2
