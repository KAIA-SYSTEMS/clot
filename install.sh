#!/bin/sh
# Builds clot and installs it for this user, without root:
#   ./install.sh            ~/.local/bin/clot, and a systemd unit that starts containers again after a reboot
#   ./install.sh --docker   also answers to `docker`, through a link in ~/.local/bin
#   ./install.sh --podman   the same for `podman`
#   ./install.sh --remove   takes away what the others put there; containers and images stay
set -eu
cd "$(dirname "$0")"
bin=$HOME/.local/bin
unit=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/clot.service

if [ "${1:-}" = --remove ]; then
    systemctl --user disable clot.service 2>/dev/null || true
    for name in docker podman; do
        if [ "$(readlink "$bin/$name" 2>/dev/null)" = clot ]; then rm "$bin/$name"; fi
    done
    rm -f "$bin/clot" "$unit"
    exit 0
fi

for tool in newuidmap newgidmap; do
    command -v $tool >/dev/null || { echo "$tool is missing: install the package shadow (Arch) or uidmap (Debian)" >&2; exit 1; }
done
pasta=$HOME/.local/lib/clot/pasta
[ -x "$pasta" ] || pasta=$(command -v pasta) || {
    echo "pasta is missing: install the package passt, or containers have no way to the internet" >&2
    exit 1
}
"$pasta" --help 2>&1 | grep -q -e --map-host-loopback || {
    echo "$pasta is older than August 2024, and containers would have no internet. README.md says how to get a newer one." >&2
    exit 1
}
./build.sh
mkdir -p "$bin" "$(dirname "$unit")"
# A new file rather than new contents: running containers still use the old one.
cp target/clot "$bin/.clot-new"
mv "$bin/.clot-new" "$bin/clot"

cat > "$unit" <<EOF
[Unit]
Description=Start clot's containers that have a restart policy

[Service]
Type=oneshot
ExecStart=$bin/clot boot

[Install]
WantedBy=default.target
EOF
systemctl --user daemon-reload
systemctl --user enable clot.service

for option in "$@"; do
    name=${option#--}
    case "$name" in docker | podman) ;; *) echo "unknown option $option" >&2; exit 1 ;; esac
    if [ -e "$bin/$name" ] && [ "$(readlink "$bin/$name")" != clot ]; then
        echo "$bin/$name is there already and isn't clot's; leaving it alone" >&2
        exit 1
    fi
    ln -sf clot "$bin/$name"
done
