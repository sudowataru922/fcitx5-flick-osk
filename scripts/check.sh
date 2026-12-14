#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if command -v node >/dev/null 2>&1; then
    node --test tests/*.test.cjs
fi
cmake -S . -B build -DCMAKE_BUILD_TYPE=RelWithDebInfo
cmake --build build
if [ -f build/CTestTestfile.cmake ]; then
    ctest --test-dir build --output-on-failure
fi
cmake --build build --target all_qmllint
# Smoke run in a throwaway HOME/config so it never touches the real
# kwinrulesrc or settings; auto KWin rule registration is opted out.
smoke_home=$(mktemp -d)
trap 'rm -rf "$smoke_home"' EXIT
status=0
timeout 5 env QT_QPA_PLATFORM=offscreen HOME="$smoke_home" \
    XDG_CONFIG_HOME="$smoke_home/.config" KANA_FLICK_NO_KWIN_RULE=1 \
    ./build/kana-flick >/tmp/kana-flick-smoke.log 2>&1 || status=$?
if [ "$status" -ne 0 ] && [ "$status" -ne 124 ]; then
    cat /tmp/kana-flick-smoke.log >&2
    exit 1
fi
cat /tmp/kana-flick-smoke.log >&2
