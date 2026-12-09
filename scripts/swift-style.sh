#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

case "$#:${1-}" in
    0:|1:check)
        ;;
    1:format)
        xcrun swift-format format --in-place --recursive --configuration .swift-format AnimenzPlayer AnimenzPlayerTests
        ;;
    *)
        printf 'Usage: %s [check|format]\n' "$0" >&2
        exit 2
        ;;
esac

exec xcrun swift-format lint --strict --recursive --configuration .swift-format AnimenzPlayer AnimenzPlayerTests
