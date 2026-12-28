#!/bin/bash
# Veritabanını hazırlayıp biten tek seferlik iş: ilk kurulum, sürüm yükseltme
# ve uygulamanın kısıtlı SQL hesabı. Her "docker compose up" ile güvenle çalışır.
set -euo pipefail
SQLCMDPASSWORD=$(cat /run/secrets/sa_parola)
DB_PAROLA=$(cat /run/secrets/db_parola)
export SQLCMDPASSWORD DB_PAROLA

sql() { /opt/mssql-tools18/bin/sqlcmd -S db -U sa -C -b -r 0 -I -f 65001 -h -1 -W "$@"; }
sor() { sql -d "$1" -Q "SET NOCOUNT ON; $2"; }
kur=$(ls /betik/GIBFramework-Install-*.sql | sort -V | tail -1)
yukselt=$(ls /betik/GIBFramework-Update-*.sql | sort -V | tail -1)
ozet=$(sha256sum "$yukselt" | cut -c1-64)

# Türkçe düzende olmayan SQL Server'da i/İ ve ı/I aramaları yanlış sonuç verir; sonradan düzeltilemez.
yanlis=$(sor master "
    SELECT TOP 1 d FROM (SELECT CONVERT(sysname, SERVERPROPERTY('Collation'))
        UNION ALL SELECT collation_name FROM sys.databases WHERE name = N'GIBFramework') x(d)
     WHERE d <> N'Turkish_CI_AS'")
if [ -n "$yanlis" ]; then
    echo "HATA: Veritabanı Türkçe düzende değil ($yanlis). İçinde verisi olmayan kurulumu silip yeniden kurun:" >&2
    echo "deneme kurulumu için sudo ./gib.sh demo-sil, asıl kurulum için sudo docker compose down -v" >&2
    exit 1
fi

var=$(sor master "SELECT COUNT(*) FROM sys.databases WHERE name = N'GIBFramework'")
if [ "$var" = 0 ]; then
    # Yarım kalan kurulum gerçek veritabanı sanılmasın diye önce geçici adla kurulur.
    echo "Veritabanı kuruluyor: $(basename "$kur")"
    sor master "
        DROP DATABASE IF EXISTS GIBFramework_kurulum;
        CREATE DATABASE GIBFramework_kurulum
            ON (NAME = GIBFramework, FILENAME = '/var/opt/mssql/data/GIBFramework.mdf')
            LOG ON (NAME = GIBFramework_log, FILENAME = '/var/opt/mssql/data/GIBFramework_log.ldf')
            COLLATE Turkish_CI_AS;
        ALTER DATABASE GIBFramework_kurulum SET RECOVERY SIMPLE;
        ALTER DATABASE GIBFramework_kurulum SET AUTO_CLOSE OFF;"
    sql -d GIBFramework_kurulum -i "$kur" > /tmp/sql.log || { tail -20 /tmp/sql.log; exit 1; }
    sor master "ALTER DATABASE GIBFramework_kurulum MODIFY NAME = GIBFramework;" > /dev/null
fi

if [ "$(sor GIBFramework "SELECT CONVERT(varchar(64), value) FROM sys.extended_properties WHERE class = 0 AND name = N'GibDockerBetik'")" != "$ozet" ]; then
    if [ "$(sor master "SELECT COUNT(*) FROM sys.dm_exec_sessions WHERE database_id = DB_ID(N'GIBFramework')")" != 0 ]; then
        echo "HATA: Veritabanı yükseltilecek ama uygulama hâlâ bağlı. Güncellemeyi ./gib.sh guncelle ile yapın." >&2
        exit 1
    fi
    echo "Veritabanı yükseltiliyor: $(basename "$yukselt")"
    sql -d GIBFramework -i "$yukselt" > /tmp/sql.log || { tail -20 /tmp/sql.log; exit 1; }
    sor GIBFramework "
        IF EXISTS (SELECT 1 FROM sys.extended_properties WHERE class = 0 AND name = N'GibDockerBetik')
            EXEC sys.sp_dropextendedproperty N'GibDockerBetik';
        EXEC sys.sp_addextendedproperty N'GibDockerBetik', N'$ozet';"
fi

# Uygulama sa ile değil, kısıtlı hesapla bağlanır: tablo silemez, satır güvenliğini
# ve "fatura/denetim kaydı değiştirilemez" tetikleyicilerini kapatamaz.
sql -d GIBFramework -Q "
    SET NOCOUNT ON;
    IF SUSER_ID(N'gibapp') IS NULL CREATE LOGIN gibapp WITH PASSWORD = N'\$(DB_PAROLA)';
    ELSE ALTER LOGIN gibapp WITH PASSWORD = N'\$(DB_PAROLA)';
    IF USER_ID(N'gibapp') IS NULL CREATE USER gibapp FOR LOGIN gibapp;
    ELSE ALTER USER gibapp WITH LOGIN = gibapp;
    ALTER ROLE db_datareader ADD MEMBER gibapp;
    ALTER ROLE db_datawriter ADD MEMBER gibapp;
    GRANT VIEW DEFINITION, EXECUTE TO gibapp;
    -- Paneldeki geri yükleme, sıra numaralı tablolara SET IDENTITY_INSERT ile yazar. Bu yetki
    -- InvoiceStatusHistory tablosunun koruma tetikleyicisini kapatmaya da yeter.
    DECLARE @izin nvarchar(max) = N'';
    SELECT @izin += N'GRANT ALTER ON dbo.' + QUOTENAME(t.name) + N' TO gibapp;'
      FROM sys.tables t
      JOIN sys.indexes i ON i.object_id = t.object_id AND i.is_primary_key = 1
      JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
      JOIN sys.identity_columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
     WHERE t.name <> N'AuditEvents';
    EXEC sys.sp_executesql @izin;"
echo "Veritabanı hazır."
