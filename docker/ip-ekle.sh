#!/bin/bash
# Panele girebilecek IPv4 adreslerini veya ağlarını izin listesine ekler.
# Uygulama appsettings.json değişikliğini kendisi görür, yeniden başlatmak gerekmez.
set -euo pipefail
ayar=${AYAR:-/data/appsettings.json}
s='(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])'
for ip in "$@"; do
    # Hatalı bir satır uygulamanın açılmasını engeller, o yüzden önce denetle.
    [[ $ip =~ ^$s\.$s\.$s\.$s(/([1-9]|[12][0-9]|3[0-2]))?$ ]] || { echo "Geçersiz IPv4 adresi veya ağı: $ip" >&2; exit 1; }
done
jq '.IpAccess.Enabled = true
    | .IpAccess.Allow = ((.IpAccess.Allow // []) + $ARGS.positional | unique)
    | .IpAccess.Deny //= []' "$ayar" --args "$@" > "$ayar.yeni"
mv "$ayar.yeni" "$ayar"
echo "Panele girebilen adresler: $(jq -r '.IpAccess.Allow | join(", ")' "$ayar")"
