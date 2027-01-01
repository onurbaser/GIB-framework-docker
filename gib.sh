#!/bin/bash
# GIB Framework Docker kurulumunu yönetir. Komutlar için: ./gib.sh
set -euo pipefail
export LC_ALL=C
umask 077
cd "$(dirname "$(readlink -f "$0")")"

hata() { echo "HATA: $*" >&2; exit 1; }
bilgi() { echo "==> $*"; }
dc() { docker compose "$@"; }

# Betik nasıl biterse bitsin geçici klasörler silinir, durdurulan uygulama gerekiyorsa açılır.
gecici=
acilan=
uygulamayi_ac=
bitir() {
    [ -z "$gecici" ] || rm -rf "$gecici"
    [ -z "$acilan" ] || rm -rf "$acilan"
    [ -z "$uygulamayi_ac" ] || dc start app
}
trap bitir EXIT

# .env içindeki bir değeri okur: ayar AD [varsayılan]
ayar() {
    local d
    d=$(sed -n "s/^$1=//p" .env 2>/dev/null | tail -1)
    d=${d#\"}
    d=${d%\"}
    echo "${d:-${2:-}}"
}

# SQL Server içinde yönetici olarak çalıştırır; yalnız hata olursa çıktı verir.
sql() {
    local cikti
    cikti=$(dc exec -T db bash -c 'SQLCMDPASSWORD=$(cat /run/secrets/sa_parola) exec /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b -f 65001 -Q "$0"' "$1") \
        || hata "SQL Server: $cikti"
}

denetle() {
    [ "$(id -u)" = 0 ] || hata "root olarak çalıştırın: sudo ./gib.sh ..."
    [ "$(uname -m)" = x86_64 ] || hata "SQL Server yalnız x86-64 işlemcide çalışır, bu sunucu $(uname -m)."
    command -v openssl > /dev/null || hata "openssl kurulu değil."
    local surum
    surum=$(docker compose version --short 2>/dev/null) || hata "Docker Compose eklentisi kurulu değil."
    [ "$(printf '%s\n' 2.24.0 "${surum#v}" | sort -V | head -1)" = 2.24.0 ] || hata "Docker Compose 2.24 veya yenisi gerekir, kurulu olan $surum."
    # Bu iki türde uygulama ziyaretçinin gerçek IP'sini göremez, izin listesi işe yaramaz.
    case "$(docker info --format '{{.OperatingSystem}} {{.SecurityOptions}}')" in
        *"Docker Desktop"* | *rootless*) hata "Docker Desktop ve rootless Docker desteklenmez. Linux sunucuda normal Docker Engine kullanın." ;;
    esac
    # Konteynerlere bağlanan bu dosyaları oradaki sıradan kullanıcılar da okuyabilmeli.
    chmod a+r Caddyfile docker/*
    # Gece yedeği sürerken güncelleme gibi iki işlem birbirine karışmasın.
    exec 9< gib.sh
    flock -n 9 || hata "Başka bir gib.sh işlemi sürüyor, bitince yeniden deneyin."
}

ayar_sor() {
    local alan ip
    read -rp "Panelin alan adı (ör. fatura.firma.com): " alan
    alan=${alan#*://}
    alan=${alan%%/*}
    [[ $alan =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]] || hata "Geçersiz alan adı: $alan"
    read -rp "Panele girecek IPv4 adresi (internette \"ip adresim\" diye aratıp bulabilirsiniz): " ip
    [[ $ip =~ ^[0-9]+(\.[0-9]+){3}(/[0-9]+)?(,[0-9]+(\.[0-9]+){3}(/[0-9]+)?)*$ ]] || hata "Geçersiz IPv4 adresi: $ip"
    sed "s|^ALAN_ADI=.*|ALAN_ADI=$alan|; s|^YONETICI_IP=.*|YONETICI_IP=$ip|" .env.example > .env
}

# 80 veya 443 başka bir web sunucusundaysa (ör. Nginx Proxy Manager) panel onun arkasında çalışır.
# Seçilen adres Docker'ın iç adresidir: bu sunucudaki programlar ve konteynerler erişir, internetten erişilemez.
vekil_sec() {
    local dosyalar adres port=14080
    [ -z "$(ayar VEKIL_ADRESI)$(ayar DINLEME_IP)" ] || return 0
    # Portlar bu kurulumun kendi Caddy'sindeyse sorun yok.
    [ -z "$(docker ps -q -f label=com.docker.compose.service=caddy -f "label=com.docker.compose.project.working_dir=$PWD")" ] || return 0
    [ -n "$(ss -ltnH '( sport = :80 or sport = :443 )')" ] || return 0
    adres=$(ip -4 -o addr show docker0 2> /dev/null | sed -n 's|.* inet \([0-9.]*\)/.*|\1|p')
    [ -n "$adres" ] || hata "80 veya 443 portu kullanımda ve docker0 ağı yok. README dosyasındaki VEKIL_ADRESI ayarını .env içine kendiniz yazın."
    while [ -n "$(ss -ltnH "( sport = :$port )")" ]; do port=$((port + 1)); done
    adres=$adres:$port
    dosyalar=$(ayar COMPOSE_FILE compose.yaml)
    sed -i '/^COMPOSE_FILE=/d' .env
    printf '\n# 80 veya 443 portu dolu olduğu için ./gib.sh ekledi:\nCOMPOSE_FILE=%s\nVEKIL_ADRESI=%s\n' \
        "$dosyalar:compose.vekil.yaml" "$adres" >> .env
    bilgi "80 veya 443 portu kullanımda. Panel, oradaki web sunucusunun arkasında çalışacak: http://$adres"
}

ayarla() {
    [ -f .env ] || ayar_sor
    vekil_sec
}

# Panel bir web sunucusunun arkasındaysa orada yapılacak ayarı hatırlatır.
vekil_notu() {
    local adres
    adres=$(ayar VEKIL_ADRESI)
    [ -z "$adres" ] || printf 'Web sunucunuzda (ör. Nginx Proxy Manager) %s adresini http://%s adresine yönlendirin. Ayarlar README dosyasında.\n' \
        "$(ayar ALAN_ADI)" "$adres"
}

# Bu sunucuda kurulumun veritabanı duruyor mu?
veri_var() { docker volume inspect "${COMPOSE_PROJECT_NAME:-$(ayar COMPOSE_PROJECT_NAME gib-framework)}_sql" > /dev/null 2>&1; }

# Veri dururken anahtarları kaybolduysa yenisi üretilmez, veri okunamaz olurdu.
anahtar_denetle() {
    [ -f gizli/sa_parola ] || ! veri_var \
        || hata "Bu sunucuda kurulumun verisi var ama gizli/ klasörü yok. Yedekten geri koyun: sudo tar -xf yedek/gib-....tar gizli"
}

# Eksik parola, anahtar ve sertifikaları üretir; var olanlara dokunmaz.
gizli_uret() {
    anahtar_denetle
    mkdir -p gizli "$YEDEK/panel"
    [ -f gizli/sa_parola ] || printf 'Aa1-%s' "$(openssl rand -hex 24)" > gizli/sa_parola
    [ -f gizli/db_parola ] || printf 'Aa1-%s' "$(openssl rand -hex 24)" > gizli/db_parola
    [ -f gizli/jwt_anahtari ] || openssl rand -hex 32 > gizli/jwt_anahtari
    [ -f gizli/baglanti_anahtari ] || openssl rand -hex 32 > gizli/baglanti_anahtari
    [ -f gizli/kurulum_anahtari ] || openssl rand -hex 16 > gizli/kurulum_anahtari
    [ -f gizli/sql.crt ] || openssl req -x509 -newkey rsa:3072 -nodes -days 7300 -subj /CN=db \
        -addext subjectAltName=DNS:db -keyout gizli/sql.key -out gizli/sql.crt 2> /dev/null
    [ -f gizli/veri_anahtari.pem ] || openssl req -x509 -newkey rsa:3072 -nodes -days 36500 -subj /CN=gib-framework-veri \
        -keyout - 2> /dev/null > gizli/veri_anahtari.pem
    # gizli/ klasörüne yalnız root girebilir; içindekileri konteynerlerdeki sıradan kullanıcılar okuyabilmeli.
    chmod 444 gizli/*
    # Panelin "Yerel Disk" yedekleri buraya yazılır; 1654 uygulamanın kullanıcısıdır.
    chown 1654:1654 "$YEDEK/panel" 2> /dev/null || true
}

baslat() {
    local durum
    dc up -d --remove-orphans || { dc logs --tail 15 db dbkur; hata "Başlatılamadı, nedeni yukarıda."; }
    bilgi "Uygulamanın açılması bekleniyor"
    for _ in $(seq 200); do
        durum=$(docker inspect -f '{{.State.Health.Status}} {{.RestartCount}}' "$(dc ps -aq app)")
        case "$durum" in
            healthy*) return 0 ;;
            # Art arda çöküyorsa beklemenin yararı yok.
            *" "[5-9] | *" "??*) break ;;
        esac
        sleep 3
    done
    dc logs --no-log-prefix --tail 30 app
    hata "Uygulama açılmadı, son günlük satırları yukarıda."
}

# Asıl kurulum ile deneme aynı portları kullanır: calisiyor PROJE
calisiyor() { [ -n "$(docker ps -q -f "label=com.docker.compose.project=$1")" ]; }
deneme_kapali() { ! calisiyor gib-demo || hata "Deneme kurulumu aynı portları kullanıyor. Önce: sudo ./gib.sh demo-sil"; }

kur() {
    ayarla
    YEDEK=$(ayar YEDEK_KLASORU ./yedek)
    gizli_uret
    bilgi "İmajlar hazırlanıyor (ilk seferde 5-15 dakika sürebilir)"
    dc build
    baslat
}

yedekle() {
    local dosya ayarlar=(.env gizli) bak=/var/opt/mssql/data/gib-yedek.bak
    [ -n "$(dc ps -q --status running db)" ] || dc up -d --wait db || hata "Veritabanı açılamadı: sudo docker compose logs db"
    mkdir -p "$YEDEK"
    gecici=$(mktemp -d "$YEDEK/.yarim-XXXXXX")
    dosya="$YEDEK/gib-$(date +%Y%m%d-%H%M%S).tar"
    bilgi "Yedek alınıyor: $dosya"
    sql "BACKUP DATABASE GIBFramework TO DISK = N'$bak' WITH INIT, FORMAT, CHECKSUM;
         RESTORE VERIFYONLY FROM DISK = N'$bak' WITH CHECKSUM;"
    dc exec -T db cat "$bak" | gzip > "$gecici/veritabani.bak.gz" || hata "Veritabanı yedeği kopyalanamadı."
    dc exec -T db rm "$bak"
    dc run --rm --no-deps -T --entrypoint tar app -C /data -cz --warning=no-file-changed \
        --exclude=./App_Data/backups --exclude=./App_Data/pdf-work . > "$gecici/veri.tar.gz" 2> "$gecici/tar.log" \
        || [ $? = 1 ] || { cat "$gecici/tar.log" >&2; hata "Uygulama verisi kopyalanamadı."; }
    gzip -t "$gecici/veri.tar.gz" || hata "Uygulama verisi eksik kopyalandı."
    [ ! -e uygulama.env ] || ayarlar+=(uygulama.env)
    [ ! -e hsm ] || ayarlar+=(hsm)
    tar -cf "$gecici/tamam.tar" -C "$gecici" veritabani.bak.gz veri.tar.gz -C "$PWD" "${ayarlar[@]}" \
        && mv "$gecici/tamam.tar" "$dosya" || hata "Yedek dosyası yazılamadı."
    rm -rf "$gecici"
    gecici=
    bilgi "Yedek tamam ($(du -h "$dosya" | cut -f1))."
}

# Bu betiğin yazdığı yedeklerden yalnız son YEDEK_ADEDI tanesini bırakır.
eskileri_sil() {
    local adet
    adet=$(ayar YEDEK_ADEDI 14)
    [[ $adet =~ ^[1-9][0-9]*$ ]] || hata "YEDEK_ADEDI en az 1 olan bir sayı olmalı: $adet. Eski yedekler silinmedi."
    find "$YEDEK" -maxdepth 1 -regextype posix-extended -regex '.*/gib-[0-9]{8}-[0-9]{6}\.tar' \
        | sort | head -n "-$adet" | xargs -r -d '\n' rm
}

geri_yukle() {
    local cevap='' bak=/var/opt/mssql/data/gib-geri.bak
    [ -f "${1:-}" ] || hata "Kullanım: sudo ./gib.sh geri-yukle yedek/gib-....tar"
    acilan=$(mktemp -d ./.geri-XXXXXX)
    tar -C "$acilan" -xf "$1" && [ -f "$acilan/gizli/sa_parola" ] || hata "Bu dosya sağlam bir gib.sh yedeği değil: $1"
    anahtar_denetle
    if veri_var; then
        cmp -s gizli/veri_anahtari.pem "$acilan/gizli/veri_anahtari.pem" && cmp -s gizli/sa_parola "$acilan/gizli/sa_parola" \
            || hata "Bu yedek başka bir kuruluma ait. Onu boş bir sunucuda geri yükleyin."
        echo "Bu sunucudaki veriler yedekle değiştirilecek. Önce şimdiki durum da yedeklensin mi?"
        read -rp "Yedekleyip devam için EVET, veritabanı bozuk olduğu için yedeklemeden devam için YEDEKSIZ yazın: " cevap
        [ "$cevap" = EVET ] || [ "$cevap" = YEDEKSIZ ] || hata "Vazgeçildi, hiçbir şey değişmedi."
    else
        cp -a "$acilan/.env" "$acilan/gizli" .
        [ ! -e "$acilan/uygulama.env" ] || cp -a "$acilan/uygulama.env" .
        [ ! -e "$acilan/hsm" ] || cp -a "$acilan/hsm" .
        vekil_sec
    fi
    YEDEK=$(ayar YEDEK_KLASORU ./yedek)
    gizli_uret
    bilgi "İmajlar hazırlanıyor"
    dc build
    dc up -d --wait db || hata "Veritabanı açılamadı: sudo docker compose logs db"
    if [ -n "$cevap" ]; then
        uygulamayi_ac=1
        dc stop app
        [ "$cevap" = YEDEKSIZ ] || yedekle
        uygulamayi_ac=
    fi
    bilgi "Geri yükleniyor"
    gunzip < "$acilan/veritabani.bak.gz" | dc exec -T db bash -c "cat > $bak"
    sql "IF EXISTS (SELECT 1 FROM sys.databases WHERE name = N'GIBFramework' AND state_desc = N'ONLINE')
             ALTER DATABASE GIBFramework SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
         RESTORE DATABASE GIBFramework FROM DISK = N'$bak' WITH REPLACE, CHECKSUM;
         ALTER DATABASE GIBFramework SET MULTI_USER;"
    dc exec -T db rm "$bak"
    dc run --rm --no-deps -T --entrypoint bash app -c 'find /data -mindepth 1 -delete && tar -C /data -xz' < "$acilan/veri.tar.gz"
    baslat
    bilgi "Geri yükleme tamam: https://$(ayar ALAN_ADI)/"
    vekil_notu
}

guncelle() {
    local eski imaj
    eski=$(dc images -q | sort -u)
    bilgi "Yeni imajlar hazırlanıyor (uygulama bu sırada çalışmaya devam eder)"
    dc build --pull
    dc pull db caddy
    # Veritabanı betiği açık bağlantı istemez. Yedek alınamazsa eski uygulama yeniden açılır.
    uygulamayi_ac=1
    dc stop app
    yedekle
    uygulamayi_ac=
    baslat
    # Bu kurulumun artık kullanılmayan eski imajlarını sil. Kullanımda olanı Docker sildirmez.
    for imaj in $eski; do docker image rm "$imaj" > /dev/null 2>&1 || true; done
    bilgi "Güncelleme tamam."
}

demo_sec() {
    local dosyalar=${COMPOSE_FILE:-$(ayar COMPOSE_FILE compose.yaml)}
    # Deneme sahte imza kullanır, gerçek HSM'e bağlanmaz.
    export COMPOSE_PROJECT_NAME=gib-demo COMPOSE_FILE=${dosyalar/:compose.hsm.yaml/}:compose.demo.yaml
    export DOCKER_AGI=198.18.34.16/28
    # Örnek kullanıcılar yalnız ilk açılışta oluşturulur; parola sonraki açılışlar için saklanır.
    mkdir -p gizli
    [ -f gizli/demo_parola ] || printf 'Demo1-%s' "$(openssl rand -hex 6)" > gizli/demo_parola
    DEMO_PAROLA=$(cat gizli/demo_parola)
    export DEMO_PAROLA
}

YEDEK=$(ayar YEDEK_KLASORU ./yedek)
case "${1:-}" in
    kur)
        denetle
        deneme_kapali
        kur
        printf '\nKurulum hazır: https://%s/\nKurulum anahtarı: %s\n' "$(ayar ALAN_ADI)" "$(cat gizli/kurulum_anahtari)"
        vekil_notu
        ;;
    guncelle) denetle; guncelle ;;
    yedekle) denetle; yedekle; eskileri_sil ;;
    geri-yukle) denetle; deneme_kapali; geri_yukle "${2:-}" ;;
    ip-ekle)
        denetle
        [ $# -ge 2 ] || hata "Kullanım: sudo ./gib.sh ip-ekle 85.1.2.3"
        # Deneme kurulumu açıksa adres onun listesine eklenir.
        ! calisiyor gib-demo || demo_sec
        dc exec -T app ip-ekle "${@:2}"
        ;;
    2fa-sifirla)
        denetle
        [[ ${2:-} =~ ^[A-Za-z0-9._-]{3,50}$ ]] || hata "Kullanım: sudo ./gib.sh 2fa-sifirla KULLANICI"
        # Panelin "2FA sıfırla" düğmesinin yaptığı iş; kullanıcının açık oturumları da kapanır.
        # Ondan farklı olarak yanlış kod denemelerinin yol açtığı 15 dakikalık kilidi de kaldırır.
        # SystemContext olmadan satır güvenliği kullanıcıları sa hesabına da göstermez.
        sql "SET NOCOUNT ON;
             EXEC sys.sp_set_session_context N'SystemContext', 1;
             UPDATE GIBFramework.dbo.Users SET TotpEnabled = 0, TotpSecretProtected = NULL, TotpLastStep = NULL,
                 FailedLoginCount = 0, LockoutUntil = NULL, SecurityStamp = NEWID(), UpdatedAt = SYSDATETIMEOFFSET() WHERE UserCode = '${2,,}';
             IF @@ROWCOUNT = 0 THROW 50000, N'${2,,} adında bir kullanıcı yok.', 1;"
        bilgi "${2,,} 15 saniye sonra yalnız parolasıyla girebilir. Panel iki adımlı doğrulamayı yeniden kurmasını ister."
        ;;
    demo)
        denetle
        ! calisiyor gib-framework || hata "Asıl kurulum aynı portları kullanıyor. Önce: sudo docker compose stop"
        ayarla
        demo_sec
        kur
        printf '\nDeneme hazır: https://%s/\nKullanıcı: yonetici   Parola: %s\n' "$(ayar ALAN_ADI)" "$DEMO_PAROLA"
        vekil_notu
        ;;
    demo-sil) denetle; demo_sec; dc down -v; rm gizli/demo_parola ;;
    *)
        cat << 'EOF'
Kullanım: sudo ./gib.sh KOMUT
  kur               Kurar ve başlatır. Yeniden çalıştırmak zarar vermez.
  guncelle          İmajları yeniler, yedek alır, veritabanını yükseltir.
  yedekle           Veritabanını, verileri, ayarları ve anahtarları tek dosyaya yedekler.
  geri-yukle DOSYA  Yedeğe döner. Boş bir sunucuda kurulumu yedekten oluşturur.
  ip-ekle IP        Panele girebilecek adresi veya ağı ekler.
  2fa-sifirla AD    Telefonunu kaybeden kullanıcının iki adımlı doğrulamasını kaldırır.
  demo, demo-sil    Örnek verilerle deneme kurulumunu açar, tümüyle siler.
Durum: sudo docker compose ps      Günlük: sudo docker compose logs -f app
EOF
        ;;
esac
