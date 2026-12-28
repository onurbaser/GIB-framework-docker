#!/bin/bash
# Veritabanı konteynerini başlatır. İmajın kendi başlatma betiği kullanılmaz: durdurma sinyalini
# SQL Server'a iletmiyor, veritabanı zorla öldürülüyor.
set -e
cd /var/opt/mssql

# SQL Server ilk açılışta kendi sistem dosyalarını hazırlar. Bu iş yarıda kesilirse bir daha ya hiç açılmıyor
# ya da Türkçe düzene geçmeden çalışıyor. .ilk-acilis dosyası işin bittiği görülünce silinir (db-saglik.sh);
# veritabanımız ancak ondan sonra kurulur. Dosya duruyorsa hazırlık yarım kalmıştır, baştan başlanır.
if [ -e .ilk-acilis ] && [ ! -e data/GIBFramework.mdf ]; then
    echo "SQL Server'ın ilk açılışı yarıda kalmış, baştan başlanıyor."
    find . -mindepth 1 -maxdepth 1 ! -name .ilk-acilis ! -name mssql.conf -exec rm -r {} +
elif [ ! -e data/master.mdf ]; then
    touch .ilk-acilis
fi

# Parola "docker inspect" çıktısında görünmesin diye dosyadan okunur.
MSSQL_SA_PASSWORD=$(cat /run/secrets/sa_parola)
export MSSQL_SA_PASSWORD
exec /opt/mssql/bin/sqlservr
