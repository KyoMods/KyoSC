#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
if [[ -z "${THEOS:-}" ]]; then
    for candidate in "$root/.theos" "$root/../.theos" /opt/theos; do
        if [[ -f "$candidate/makefiles/common.mk" ]]; then
            THEOS="$candidate"
            break
        fi
    done
fi

if [[ -z "${THEOS:-}" || ! -f "$THEOS/makefiles/common.mk" ]]; then
    echo 'Set THEOS to an existing Theos installation with an iPhoneOS SDK and Linux toolchain.' >&2
    exit 2
fi
THEOS=$(cd -- "$THEOS" && pwd -P)
export THEOS

cd -- "$root"
make --no-print-directory DEBUG=0 kyosc-library "$@"
artifact="$root/build/theos/KyoSC.dylib"

# Do not report a host ELF or a non-dylib output as the library.
description=$(LC_ALL=C file -b "$artifact")
if [[ "$description" != *Mach-O* || "$description" != *arm64* || "$description" != *"dynamically linked shared library"* ]]; then
    printf 'Unexpected binary format: %s\n' "$description" >&2
    exit 1
fi
printf '%s\n%s\n' "$artifact" "$description"
