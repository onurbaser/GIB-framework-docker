#!/bin/bash
# Uygulama konteynerinin giriş noktası. Program /app içinde salt okunur durur;
# değişen her şey (ayarlar, anahtarlar, kanıt kasası) kalıcı /data klasöründedir.
set -euo pipefail
oku() { cat "/run/secrets/$1"; }

# Uygulama bu iki klasörü çalışma klasöründe arar.
ln -sfn /app/wwwroot /data/wwwroot
ln -sfn /app/DAL /data/DAL

# İlk açılış: varsayılan ayarlar ve panele girebilecek adresler. Sonrası panelden yönetilir.
if [ ! -s /data/appsettings.json ]; then
    cp /app/appsettings.json /data/ilk-ayar.json
    AYAR=/data/ilk-ayar.json ip-ekle 127.0.0.1 ${YONETICI_IP//,/ }
    mv /data/ilk-ayar.json /data/appsettings.json
fi

db_parola=$(oku db_parola)
Jwt__SigningKey=$(oku jwt_anahtari)
Security__InvoiceLinkSigningKey=$(oku baglanti_anahtari)
Install__TokenSha256=$(printf %s "$(oku kurulum_anahtari)" | sha256sum | cut -c1-64)
export Jwt__SigningKey Security__InvoiceLinkSigningKey Install__TokenSha256
export Security__DataProtectionCertificatePath=/run/secrets/veri_anahtari
export ConnectionStrings__GibFramework="Server=db;Database=GIBFramework;User ID=gibapp;Password=$db_parola;Encrypt=True;TrustServerCertificate=False;ServerCertificate=/run/secrets/sql_crt;Application Name=GIB Framework"
if [ -f /run/secrets/hsm_pin ]; then
    GIB_HSM_PIN=$(oku hsm_pin)
    export GIB_HSM_PIN
fi

# Chrome korumalı alanı için çekirdekten ayrı bir kullanıcı alanı ister. Sunucu bunu kapatmışsa Chrome hiç açılmaz;
# faturalar PDF'siz kalmasın diye korumalı alan kapatılır.
if ! unshare -Urpnf chroot / true 2> /dev/null; then
    echo "UYARI: Bu sunucu Chrome'un korumalı alanına izin vermiyor. PDF'ler korumalı alan olmadan hazırlanacak." >&2
    export PdfRenderer__DisableSandbox=true
fi

# Chrome 300 MB'tır. Sunucu yeni açıldığında yavaş diskten okunması, uygulamanın PDF için tanıdığı 18 saniyeyi
# aşar. Uygulama açıldıktan sonra arka planda okunup belleğe alınır, ilk PDF beklemez.
(sleep 60; cat /opt/google/chrome/* > /dev/null 2>&1) &

cd /data
exec dotnet /app/GIBFramework.dll
