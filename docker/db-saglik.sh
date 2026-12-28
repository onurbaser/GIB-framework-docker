#!/bin/bash
# Veritabanı konteynerinin sağlık denetimi.
set -e
cd /var/opt/mssql

# SQL Server ilk açılışta önce bağlantı kabul eder, Türkçe düzene ondan sonra geçer. O sırada gelen bir sorgu
# bile işi yarıda bıraktırıp SQL Server'ı kapatabiliyor. Bu yüzden bağlanılmaz, günlükten işin bittiğine bakılır.
if [ -e .ilk-acilis ]; then
    cat log/errorlog* 2> /dev/null | tr -d '\000' | grep -q 'default collation was successfully changed' \
        || { echo "SQL Server ilk açılışını bitirmedi."; exit 1; }
    rm .ilk-acilis
fi

SQLCMDPASSWORD=$(cat /run/secrets/sa_parola)
export SQLCMDPASSWORD
exec /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -l 5 -b -h -1 -Q "
    IF EXISTS (SELECT 1 FROM sys.databases WHERE name = N'GIBFramework' AND state_desc = N'RECOVERING')
        RAISERROR(N'GIBFramework veritabanı henüz açılıyor.', 16, 1);"
