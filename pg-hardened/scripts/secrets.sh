#!/bin/sh
set -eu
umask 077
dir=${SECRET_DIR:-./.secrets}
mkdir -p "$dir"
chmod 700 "$dir"
for name in admin_password migrator_password app_password; do
    if [ -e "$dir/$name" ]; then
        test -s "$dir/$name"
        continue
    fi
    tmp=$(mktemp "$dir/.new.XXXXXX")
    trap 'rm -f "$tmp"' EXIT
    openssl rand -hex 32 > "$tmp"
    # Compose file secrets use bind mounts. The host directory protects the
    # files, while this mode allows the mapped postgres UID to read them.
    chmod 444 "$tmp"
    ln "$tmp" "$dir/$name" || test -s "$dir/$name"
    rm -f "$tmp"
    trap - EXIT
done
