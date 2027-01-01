# GIB-framework-docker

[GIB Framework](https://github.com/hamzadenizyilmaz/GIB-Framework) için Docker kurulumu. Uygulamanın kodu burada değildir: `Dockerfile` onu sabit bir commit'ten indirir, `yamalar/` klasöründekileri uygular ve derler. Kullanım README'de. Bu dosya, ana proje yeni sürüm yayımlayınca depoyu nasıl güncel tutacağımızı anlatır.

## Ana projede yenilik var mı?

En yeni sürüm etiketini kullandığımız commit'le karşılaştır:

```bash
git ls-remote --tags --sort=-v:refname https://github.com/hamzadenizyilmaz/GIB-Framework.git | head -3
grep '^ARG GIB_COMMIT' Dockerfile
```

Yalnız etiketli sürümlere geç. Etiketsiz commit'lere, güvenlik düzeltmesi var mı diye bak.

Yeni etiket varsa ana projeyi ayrı bir klasöre klonla, `CHANGELOG.md` dosyasını ve iki commit arasındaki farkı oku. Docker'ı ilgilendiren yerler:

- **Yamalar:** Yeni kodda `git apply --check yamalar/*.patch` çalıştır. Sorunu ana proje çözdüyse yamayı kaldır, kod değiştiyse yamayı yenile.
- **`database/`:** Kurulum ve yükseltme betiklerinin adları, yeni tablolar ve tetikleyiciler. `docker/db-kur.sh` sıra numaralı tablolarda uygulamaya `ALTER` yetkisi verir; koruma tetikleyicisi olan yeni bir tablo buna giriyorsa `AuditEvents` gibi dışarıda bırak.
- **`appsettings.json`, `Program.cs`:** `compose*.yaml` ve `docker/*.sh` içinde kullanılan ayar adları (`IpAccess`, `ReverseProxy`, `Security`, `Install`, `Updates`, `Signing`, `Demo`).
- **Chrome:** PDF, Chrome'un korumalı alanında hazırlanır. Docker'ın varsayılan süzgeci buna izin vermediği için `docker/seccomp.json` kullanılır: `moby/profiles` deposundaki `seccomp/default.json` ve `syscalls` listesinin başında `GIB-framework-docker` açıklamalı iki kural. O depo süzgeci yenilediyse dosyayı yeni hâlinden üret, README'deki commit bağlantısını değiştir.
- **Yazılan klasörler:** Uygulama yalnız `/data`, `/yedek` ve `/tmp` içine yazabilir.
- **Yalnız Windows'ta çalışan yeni kod:** `OperatingSystem.IsWindows`, DPAPI, `DllImport`, `\\` ile yazılmış yollar.
- **TKGM adresi:** Ana proje `Services/Locations/Locations.cs` içindeki adresi yenilerse `Dockerfile` içindeki `Locations__TkgmBaseUrl` satırını kaldır.
- **Gerçek fatura:** Özel entegratör desteği, canlı portal girişi veya e-Arşiv belge türü değiştiyse README'deki "Gerçek fatura kesilebilir mi?" tablosunu güncelle.
- **Sürümler:** `global.json` (.NET), `ClientApp/package.json` (Node), `Scripts/Install-GibOfficialSchemas.ps1` parametreleri.

## Yeni sürüme geçiş

1. `Dockerfile` içinde `GIB_COMMIT` değerini ve üstündeki sürüm satırını değiştir.
2. `README.md` içinde sürüm geçen yerleri (`grep -n 'v7\.' README.md`) ve "Neler denendi" bölümünü güncelle. Denenmeyen şeyi denenmiş yazma.
3. Hepsini dene:
   - Boş kurulum: `kur`, tarayıcıdaki ilk kurulum formu, platform yöneticisi ve firma sahibiyle giriş ve 2FA kurulumu. Girişleri API'den değil tarayıcıdan yap: v7.5.7'de sayfanın durmadan yenilenmesi (`05-yonetici-2fa`) yalnız orada görünüyordu.
   - Yeni bir faturanın PDF'i: Chrome süreçlerinde `--no-sandbox` olmamalı. `compose.yaml` içindeki `seccomp` ayarı çıkarılınca günlüğe uyarı düşmeli, PDF yine gelmeli.
   - `2fa-sifirla`, ardından yalnız parolayla giriş.
   - Verisi olan eski sürümden `guncelle`, sonra eski commit'e dönüp `geri-yukle`. Yeni sürümün yedeğini boş kurulumda `geri-yukle`, ardından 2FA koduyla giriş.
   - `demo`, ardından `python3 deneme.py https://ALAN_ADI PAROLA`.
   - İzin listesinde olmayan bir adresin 403 aldığı.
   - 80/443 Nginx Proxy Manager'dayken `kur`: panel onun arkasında açılıyor, izin listesi ziyaretçinin gerçek adresine göre çalışıyor.
4. Commit'le ve yükle. Kullananlar `sudo git pull` ve `sudo ./gib.sh guncelle` ile geçer.

## Denerken

- Sunucunun kendisinden gelen istek bilerek 403 alır. Dış ziyaretçiyi başka bir makineyle veya `ip netns` ile taklit et.
- Panel, `curl` gibi araçların `User-Agent` bilgisine de 403 verir.
- Gerçek kipte 2FA zorunludur, kodu kurulumda gösterilen anahtardan üret. Aynı kod iki kez geçmez. Bir adresten dakikada 10 giriş denemesi yapılabilir (429), 5 yanlış deneme hesabı 15 dakika kilitler (423).
- Satır güvenliği `sa` hesabına da uygulanır. `sqlcmd` ile tabloya bakmadan önce `EXEC sys.sp_set_session_context N'SystemContext', 1` çalıştır, yoksa tablo boş görünür.
- `1234567890` deneme firmasının vergi numarasıdır. Gerçek kipte bu numarayla açılan firmaya giriş yapılamaz.
- Gerçek alan adı yoksa `.env` içinde `TLS_AYARI="tls internal"` kullan.
- Nginx Proxy Manager (`jc21/nginx-proxy-manager`) arkasında sahte `X-Real-IP` başlığını Cloudflare aralığından (ör. 104.16.0.0/13) ve yerel ağdan gelen istekle de dene. README'deki `set_real_ip_from` satırı bunun içindir. IPv6 olmayan ortamda NPM `DISABLE_IPV6=true` ister.
- Yavaş diski `blkio_config` ile (60 IOPS, 6 MB/sn), soğuk önbelleği `echo 3 > /proc/sys/vm/drop_caches` ile taklit et. SQL Server'ın ilk açılışı dakikalar sürer; zaman sınırlarını kısaltma.
- SQL Server'ın ilk açılışını `docker kill` ile yarıda kesip yeniden başlat: `docker/db-baslat.sh` baştan başlamalı, sunucu ve veritabanı `Turkish_CI_AS` olmalı.
- Claude Code'un bulut oturumunda `dockerd` elle başlatılır ve derleme bir ağ vekilinden geçer. Vekil ayarını ve sertifikası eklenmiş `dotnet/sdk`, `dotnet/aspnet` imajlarını depo dışındaki bir compose dosyasıyla ver (`COMPOSE_FILE=compose.yaml:/yol/ek.yaml`; `build.args`, `build.network: host`, `build.additional_contexts`).
