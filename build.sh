#!/bin/sh
# Builds target/clot. With --deps-only it only fetches the Blood packages it needs, into pkg/.
set -eu
cd "$(dirname "$0")"

BLOOD_VERSION=0.0.23
BLOOD_SRC_SHA256=0c2fd699b09525d0cae2f31167295baea5dd85db3b13fd4337db675c0cb7272c
BLOOD_SRC_URL="https://github.com/anomalyco/blood/archive/refs/tags/v${BLOOD_VERSION}.tar.gz"
PKGS="pkg/html pkg/http pkg/schedule pkg/tar pkg/tls pkg/verify pkg/yaml"

mkdir -p target
work=$(mktemp -d target/build.XXXXXX)
trap 'rm -rf "$work"' EXIT

fetch_deps() {
    if [ -f pkg/.blood-version ] && [ "$(cat pkg/.blood-version)" = "$BLOOD_VERSION" ]; then
        return 0
    fi
    rm -rf pkg
    if [ -n "${BLOOD_ROOT:-}" ]; then
        # shellcheck disable=SC2086
        git -C "$BLOOD_ROOT" archive "v${BLOOD_VERSION}" $PKGS > "$work/modules.tar"
        tar -xf "$work/modules.tar" -C "$work"
    else
        cache="${XDG_CACHE_HOME:-$HOME/.cache}/clot"
        mkdir -p "$cache"
        archive="$cache/blood-v${BLOOD_VERSION}.tar.gz"
        if [ ! -f "$archive" ]; then
            curl -fsSL --retry 3 --max-time 180 -o "$work/blood.tar.gz" "$BLOOD_SRC_URL"
            mv "$work/blood.tar.gz" "$archive"
        fi
        printf '%s  %s\n' "$BLOOD_SRC_SHA256" "$archive" | sha256sum -c -
        mkdir -p "$work/pkg"
        set --
        for p in $PKGS; do
            set -- "$@" "blood-${BLOOD_VERSION}/$p"
        done
        tar -xzf "$archive" -C "$work/pkg" --strip-components=2 "$@"
    fi
    rm -rf "$work/pkg/http/h3"
    printf '%s\n' "$BLOOD_VERSION" > "$work/pkg/.blood-version"
    mv "$work/pkg" pkg
}

fetch_deps

if [ "${1:-}" = "--deps-only" ]; then
    exit 0
fi

got=$(blood --version 2>/dev/null || true)
case "$got" in
    "blood ${BLOOD_VERSION} "*) ;;
    *)
        printf 'expected blood %s, got: %s\n' "$BLOOD_VERSION" "${got:-not found}" >&2
        exit 1
        ;;
esac

blood build clot.main -o target/clot
