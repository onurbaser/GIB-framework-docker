#!/bin/bash
# Uygulama Chrome'a her PDF için diskte yeni bir profil açtırır ve 18 saniye süre tanır. Yavaş diskte buna
# yetişilmez, fatura GİB görünümü yerine yedek şablonla çıkar. Profil burada belleğe (/tmp) alınır.
HOME=$(mktemp -d)
export HOME
trap 'rm -rf "$HOME"' EXIT
google-chrome "$@" --user-data-dir="$HOME"
