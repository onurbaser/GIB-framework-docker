# GIB-framework-docker

[GIB Framework](https://github.com/hamzadenizyilmaz/GIB-Framework) e-Fatura / e-Arşiv panelini (v7.5.7) Linux sunucuda Docker ile çalıştırır. Proje Windows Server ve IIS için yazılmıştır. Buradaki kurulum onu beş küçük [yamayla](#yamalar) Linux'ta derler, yanına SQL Server Express'i ve HTTPS için Caddy'yi ekler.

> [!CAUTION]
> Resmî bir ürün değildir; ne GİB'le ne de projenin yazarıyla bağlantısı vardır. **Bugünkü hâliyle gerçek fatura kesmeye hazır değildir**, nedenleri [aşağıda](#gerçek-fatura-kesilebilir-mi). Yazar da bağımsız kontroller tamamlanmadan gerçek fatura kesilmemesi için [uyarıyor](https://github.com/hamzadenizyilmaz/GIB-Framework#readme). Bu Docker kurulumu gerçek GİB bağlantısı, gerçek mali mühür ve gerçek HSM ile **denenmedi**. Ayrıntı: [Neler denendi](#neler-denendi)

## Teşekkür

Bu depo, [Hamza Deniz Yılmaz](https://github.com/hamzadenizyilmaz)'ın geliştirdiği [GIB Framework](https://github.com/hamzadenizyilmaz/GIB-Framework) sayesinde var. Panel, API, veritabanı ve e-belge işlemlerinin tamamı o projenin emeğidir; buradaki katkı yalnız Docker kurulumu ve beş küçük yamadır. Bu kadar kapsamlı bir çalışmayı açık kaynak olarak paylaştığı için kendisine çok teşekkür ederiz.

Projeyi beğendiyseniz yıldızınızı ve desteğinizi [ana depoya](https://github.com/hamzadenizyilmaz/GIB-Framework) verin. Docker kurulumuyla ilgili sorunları ise ana projeye değil, bu depoya yazın.

## Gerçek fatura kesilebilir mi?

Bugünkü hâliyle hayır. Paneli tanımak, denemek ve geliştirmek için kurun.

| Konu | Durum |
|---|---|
| Alıcı kontrolü | Panel, alıcının e-Fatura kullanıcısı olup olmadığına GİB'in kayıtlı kullanıcı listesinden bakar. Liste dosyası (`EFatura:DirectoryPath`) en çok bir saatlik olmalıdır. Liste yoksa VKN'li veya TCKN'li alıcıya taslak bile açılmaz, yalnız nihai tüketiciye (`11111111111`) fatura hazırlanır. |
| e-Fatura mükellefi | Panel GİB'in canlı e-Fatura portalına bağlanamaz, özel entegratörleri de desteklemez. Özel entegratörle çalışan mükellef GİB portalını ve doğrudan bağlantıyı zaten [kullanamaz](https://ebelge.gib.gov.tr/dosyalar/kilavuzlar/e-Fatura_Uygulamasi_Ozel_Entegrasyon_Kilavuzu_v1.14.pdf). |
| GİB'e doğrudan bağlantı | Panelde var, gerçek GİB'le denenmedi. GİB'in izni gerekir ([VUK 509, V.1.3](https://cdn.gib.gov.tr/api/gibportal-file/file/getFile?objectKey=MEVZUAT_TEBLIGLER%2FUNIVERSAL%2F2026%2FMEVZUAT_TEBLIGLER_2026_VukTeb509_Guncel.pdf)). e-Arşiv için 7/24 çalışan sistem ve üç ISO belgesi istenir ([başvuru kılavuzu, 2.2](https://ebelge.gib.gov.tr/dosyalar/kilavuzlar/e-ArsivBasvuruKilavuzu.V.1.8.pdf)). |
| e-Arşiv portalı | Panel belgeyi "5000/30000" türünde açar. GİB bu türü e-Fatura ve e-Arşiv uygulamalarına [kayıtlı olmayanlar](https://ebelge.gib.gov.tr/dosyalar/kilavuzlar/e-Arsiv_Fatura_5bin-30binTL_Fatura_Duzenleme_Kilavuzu.pdf) için sunar. |
| Sunucunun yeri | e-Belgeler Türkiye'de saklanmak zorundadır, yurt dışında yalnız ikinci kopya tutulabilir ([VUK 509, VI](https://cdn.gib.gov.tr/api/gibportal-file/file/getFile?objectKey=MEVZUAT_TEBLIGLER%2FUNIVERSAL%2F2026%2FMEVZUAT_TEBLIGLER_2026_VukTeb509_Guncel.pdf)). |

## Gereksinimler

- x86-64 Linux sunucu, Docker Engine ve Compose 2.24 veya yenisi. Docker Desktop ve rootless Docker desteklenmez.
- 4 GB bellek, 20 GB boş disk.
- Sunucuyu gösteren bir alan adı. Yalnız A kaydı olsun; AAAA (IPv6) kaydı ve Cloudflare proxy'si (turuncu bulut) olmasın.
- İnternetten erişilebilen 80 ve 443 portları. Bu portlar Nginx Proxy Manager gibi başka bir web sunucusundaysa panel [onun arkasında çalışır](#sunucuda-başka-web-sunucusu-varsa).

## Kurulum

```bash
sudo git clone https://github.com/onurbaser/GIB-framework-docker.git /opt/GIB-framework-docker
cd /opt/GIB-framework-docker
sudo ./gib.sh kur
```

Betik panelin alan adını ve panele girecek IP adresini sorar, imajları derler (ilk seferde 5-15 dakika), sonunda adresi ve **kurulum anahtarını** yazar. Yavaş diskte SQL Server'ın ilk açılışı da birkaç dakika sürer. Adresi tarayıcıda açıp formu doldurun: firma, platform yöneticisi, firma sahibi. Form bir kez çalışır, sonra kapanır.

Platform yöneticisi ve firma sahibi ilk girişte iki adımlı doğrulamayı (2FA) kurmadan devam edemez. Telefonunuzda Google Authenticator gibi bir doğrulama uygulaması hazır olsun. Panelin yalnız bir kez gösterdiği 8 kurtarma kodunu da saklayın; telefona erişemezseniz onlarla girersiniz.

Önce yalnız bakmak isterseniz `sudo ./gib.sh demo` örnek firma ve sahte imzayla, 2FA istemeyen ayrı bir deneme kurulumu açar, `sudo ./gib.sh demo-sil` onu tümüyle siler.

Kurulum Microsoft SQL Server Express'i indirir ve lisans koşullarını sizin adınıza kabul eder (`ACCEPT_EULA`).

GIB Framework varsayılan ayarıyla GİB'e belge göndermez (`Providers:PortalOnly`). Bu depo o ayara dokunmaz.

## Sunucuda başka web sunucusu varsa

80 veya 443 portu doluysa `kur` ve `demo` bunu görür: Caddy'yi açmaz, paneli internete kapalı bir iç adreste başlatır ve adresi yazar, örneğin `http://172.17.0.1:14080`. Siz de web sunucunuzda alan adını bu adrese yönlendirirsiniz.

**Nginx Proxy Manager** için **Hosts > Proxy Hosts > Add Proxy Host**:

| Sekme | Alan | Değer |
|---|---|---|
| Details | Domain Names | panelin alan adı |
| | Scheme, Forward Hostname / IP, Forward Port | `http`, `172.17.0.1`, `14080` |
| | Cache Assets, Block Common Exploits | kapalı |
| SSL | SSL Certificate | *Request a new Certificate* |
| | Force SSL, HTTP/2 Support | açık |
| ⚙ (eski sürümlerde Advanced) | Custom Nginx Configuration | `set_real_ip_from 127.0.0.1;` |

Son satırı atlamayın. Nginx Proxy Manager, yerel ağdan veya Cloudflare adreslerinden gelen isteğin kendi IP'sini bildirmesine izin verir. Bu satır olmadan o yoldan gelen biri kendini izinli adres gibi gösterebilir. Satırın yeri SSL sekmesinin sağındaki ⚙'dir; *Custom Locations* içindeki kutuda etkisi olmaz.

*Cache Assets* açık kalırsa panelin dosyaları izinli olmayanlara da verilir, onların aldığı 403 yanıtı da 30 dakika boyunca size gösterilebilir.

Kaydı sunucuda şöyle denetleyin. `IZINLI_IP` yerine izin listenizdeki bir adresi, `SUNUCU_IP` yerine sunucunun yerel adresini yazın:

```bash
for ip in IZINLI_IP 192.0.2.1; do
  curl -sk -o /dev/null -w "$ip: %{http_code}\n" -A Mozilla/5.0 -H "X-Real-IP: $ip" --resolve fatura.firma.com:443:SUNUCU_IP https://fatura.firma.com/app/
done
```

İki satırda aynı kod çıkmalı. Biri 200, öteki 403 ise ⚙ satırı eksik veya yanlış yerdedir.

**Başka bir web sunucusu** ziyaretçinin adresini `X-Forwarded-For`, protokolü `X-Forwarded-Proto` başlığıyla iletmelidir. Sunucu ayrı bir makinedeyse `.env` içindeki `VEKIL_ADRESI` bu makinenin yerel IP'si olmalı, `uygulama.env` dosyasında da `ReverseProxy__KnownProxies__0=WEB-SUNUCUSUNUN-IP'si` bulunmalıdır.

Bu düzende izin listesi ziyaretçinin adresini web sunucusundan öğrenir. Aynı sunucudaki başka bir konteyner ele geçirilirse kendini izinli adres gibi gösterebilir; panele girmek için yine parola gerekir.

Kurulu bir paneli sonradan bu düzene geçirmek için `.env` dosyasına şu iki satırı ekleyip `sudo ./gib.sh kur` çalıştırın. Geri dönmek için satırları silip aynı komutu çalıştırın.

```
COMPOSE_FILE=compose.yaml:compose.vekil.yaml
VEKIL_ADRESI=172.17.0.1:14080
```

Web sunucusunun arkasına koymak yerine bu kuruluma ayrı bir IP verebilirsiniz: `.env.example` dosyasını `.env` adıyla kopyalayın, `DINLEME_IP` satırını doldurun, sonra `kur` çalıştırın.

## Panele kimler girebilir

Panel yalnız izin listesindeki IPv4 adreslerine açıktır, başkası 403 görür. Müşteriye gönderilen fatura bağlantıları (`/f/…`) herkese açıktır.

```bash
sudo ./gib.sh ip-ekle 85.1.2.3
```

- Liste panelde **Ayarlar > Güvenlik > IP Erişimi** sayfasından da yönetilir. Orada kendinizi dışarıda bırakırsanız yukarıdaki komut sizi geri alır.
- Webhook gönderen sitelerin (e-ticaret, pazaryeri) IP'leri de listede olmalıdır.
- Alan adında Cloudflare proxy'sini (turuncu bulut) açmayın. Ziyaretçinin gerçek adresi kaybolur ve panel herkese 403 verir.

## Yedek

```bash
sudo ./gib.sh yedekle
```

`yedek/gib-TARİH-SAAT.tar` dosyasına veritabanı, panel verileri, ayarlar ve **bütün parolalarla anahtarlar** girer. Dosya şifreli değildir, güvenli yerde saklayın. Son 14 yedek tutulur (`YEDEK_ADEDI`).

Her gece almak için `/etc/cron.d/gib-yedek` dosyası:

```
30 3 * * * root /opt/GIB-framework-docker/gib.sh yedekle > /dev/null
```

Geri yüklemek için, aynı sunucuda veya bu depoyu aldığınız boş bir sunucuda:

```bash
sudo ./gib.sh geri-yukle yedek/gib-20260101-033000.tar
```

Yeni sunucuda önce `kur` çalıştırmayın; ayarlar da yedekten gelir. Alan adının A kaydını yeni sunucuya çevirmeyi unutmayın.

**NAS'a yedek:** Paylaşımı sunucuda bir klasöre bağlayın, `.env` dosyasında `YEDEK_KLASORU` olarak yazın ve `sudo ./gib.sh kur` çalıştırın. Örnek `/etc/fstab` satırı:

```
//nas/yedek  /mnt/gib-yedek  cifs  credentials=/root/.nas,uid=1654,gid=1654,file_mode=0600,dir_mode=0700,_netdev,nofail  0  0
```

**Panelin kendi yedeği** (Ayarlar > Sistem > Yedekleme & geri yükleme) için sağlayıcı olarak *Yerel Disk*, klasör olarak `/yedek` seçin; dosyalar `yedek/panel` klasörüne yazılır. Profile en az 12 karakterli bir yedek parolası verin ve parolayı sunucunun dışında saklayın, o olmadan yedek açılmaz. Bu yedekte şifreleme anahtarları yoktur, `gib.sh yedekle` yerine geçmez. *NAS / SMB* seçeneği Linux'ta çalışmaz.

## Güncelleme

```bash
cd /opt/GIB-framework-docker
sudo git pull
sudo ./gib.sh guncelle
```

Yeni imajları hazırlar, yedek alır, veritabanını yükseltir. Uygulama bu sırada kısa süre kapalı kalır. Bu depoda yenilik olmasa da ayda bir çalıştırın: SQL Server, .NET, Chrome ve Caddy'nin güvenlik güncellemeleri böyle gelir. Panelin kendi güncelleyicisi Windows içindir, burada kapalıdır.

Bunu her ay kendiliğinden yapmak için `/etc/cron.d/gib-guncelle` dosyası:

```
30 1 1 * * root cd /opt/GIB-framework-docker && { git pull && ./gib.sh guncelle; } > /var/log/gib-guncelle.log 2>&1
```

Saat sunucunun saatidir ve gece yedeğinden uzak olmalıdır, iki işlem aynı anda çalışmaz. Güncelleme yarıda kalırsa nedeni `/var/log/gib-guncelle.log` dosyasındadır.

Geri dönmek için depoda eski sürüme geçin (`sudo git checkout`) ve güncellemeden hemen önce alınan yedeği geri yükleyin.

**v7.5.7 dokuz güvenlik açığını kapatır** ([değişiklik günlüğü](https://github.com/hamzadenizyilmaz/GIB-Framework/blob/v7.5.7/CHANGELOG.md)), bu güncellemeyi geciktirmeyin. Ardından:

- Platform yöneticisi ve firma sahibi ilk girişte [2FA kurar](#kurulum).
- Panelin kendi yedeğini kullanıyorsanız profillere yedek parolası girin. Parolasız şifreli profiller artık yedek almaz.
- Yedek, kullanıcı, API anahtarı ve sistem ayarı işlemleri, son 10 dakikada girilmediyse şifreyi yeniden sorar.
- Webhook, WHMCS, WISECP veya WooCommerce'den gelen faturalar kendiliğinden resmîleşiyorsa firma sahibi hesabıyla entegrasyonun *Resmileştirme isteğini kabul et* ayarını ve otomatik onayı açın. Yoksa faturalar onay bekler.

Ana proje yeni sürüm yayımladıkça bu depo da denenip güncellenir. Depoyu yöneten için adımlar [CLAUDE.md](CLAUDE.md) dosyasında.

## Mali mühür

**USB kart** sunucuya değil, bir Windows bilgisayara takılır ve projenin masaüstü uygulamasıyla kullanılır: [e-imza kılavuzu](https://github.com/hamzadenizyilmaz/GIB-Framework/blob/v7.5.7/docs/e-imza.md).

**HSM** için üreticinin Linux x64 PKCS#11 kitaplığını `hsm/` klasörüne, PIN'i `gizli/hsm_pin` dosyasına koyun. `.env` dosyasına şunları ekleyip `sudo ./gib.sh kur` çalıştırın. `COMPOSE_FILE` satırı zaten varsa yenisini yazmayın, sonuna `:compose.hsm.yaml` ekleyin.

```
COMPOSE_FILE=compose.yaml:compose.hsm.yaml
HSM_KITAPLIK=liburetici.so
HSM_ETIKET=token-etiketi
```

Kitaplığın istediği ortam değişkenlerini `uygulama.env` dosyasına yazın. Anahtar firmaya panelden atanır: **Ayarlar > E-İmza / Mali Mühür > İmzalama ayarları > Sunucuda bulunan anahtarlar**. Uygulama bu sırada sertifikanın iptal durumunu sorguladığı için sunucunun Kamu SM adreslerine 80 portundan çıkabilmesi gerekir.

## Ayarlar

- `.env`: kurulumun ayarları. Açıklamalı liste [.env.example](.env.example) dosyasında.
- `uygulama.env`: GIB Framework'ün kendi ayarları, her satırda bir `Bölüm__Ayar=değer`. Adlar projenin [kurulum kılavuzunda](https://github.com/hamzadenizyilmaz/GIB-Framework/blob/v7.5.7/install.md). Buraya yazılan değer paneldekinin yerine geçer.
- `gizli/`: kurulumun ürettiği parolalar ve anahtarlar. Silinirse veriler okunamaz.

Değişiklikten sonra `sudo ./gib.sh kur` çalıştırın.

## Sorun giderme

| Sorun | Çözüm |
|---|---|
| Panel 403 veriyor | `sudo docker compose logs app \| grep -E "engellendi\|reddedildi"` uygulamanın gördüğü adresi gösterir. Kendi adresinizse `ip-ekle` ile ekleyin; değilse önde Cloudflare proxy'si veya adresinizi iletmeyen bir web sunucusu vardır. |
| Nginx Proxy Manager 502 veriyor | `sudo docker compose ps` çıktısında `app` satırı `healthy` olmalı. Öyleyse yönlendirdiğiniz adresi `.env` içindeki `VEKIL_ADRESI` ile karşılaştırın. |
| Sertifika alınamıyor | `sudo docker compose logs caddy`. A kaydı bu sunucuyu göstermeli, AAAA kaydı olmamalı, 80 ve 443 dışarıdan açık olmalı. |
| Derleme GİB paketinin özeti yüzünden duruyor | GİB şema paketini yenilemiştir. İnceledikten sonra `.env` dosyasına `GIB_SEMA_ONAYI=1` yazın. |
| "Güncel e-Fatura posta kutusu listesi doğrulanamadı" | GİB'in kayıtlı kullanıcı listesi yüklü değil: [Gerçek fatura kesilebilir mi?](#gerçek-fatura-kesilebilir-mi) |
| İlçe listesi gelmiyor | TKGM servisini Aralık 2026'da yeniledi. Yeni adres bu depoda var: `sudo git pull`, sonra `sudo ./gib.sh guncelle`. |
| Mahalle listesi boş | TKGM mahalleleri artık yalnız e-Devlet girişiyle veriyor. Mahalleyi elle yazın. |
| Doğrulama kodu kabul edilmiyor | Kod saate bağlıdır: `timedatectl` çıktısında `System clock synchronized: yes` yazmalı, telefonun saati de otomatik ayarlanmalı. Her kod bir kez geçer, sıradakini bekleyin. Beş yanlış denemeden sonra hesap 15 dakika kilitlenir. |
| Telefon ve kurtarma kodları kayboldu | `sudo ./gib.sh 2fa-sifirla KULLANICI`. Kullanıcı parolasıyla girer ve 2FA'yı yeniden kurar. |
| Günlükte "Chrome'un korumalı alanına izin vermiyor" yazıyor | Sunucunun çekirdek veya AppArmor ayarı engelliyor. PDF'ler yine hazırlanır, yalnız Chrome'un kendi koruması kapalı kalır. |

## Yamalar

Kod bu depoda durmaz; derleme sırasında projenin kendi deposundan, sabit bir commit'ten indirilir ve `yamalar/` klasöründekiler uygulanır.

| Yama | Neden |
|---|---|
| `01-hsm-linux` | HSM kodu Windows'un bellek düzenine göre yazılmış. Linux'ta ilk erişimde uygulamayı çökertiyor. |
| `02-gib-sema-betigi` | Resmî GİB şemalarını indiren betik Linux klasör yollarında duruyor. |
| `03-smb-yedek-uyarisi` | Linux'ta NAS / SMB yedeği hiçbir yere gitmeden "başarılı" görünüyor. Yama açık bir hata verdirir. |
| `04-anahtar-sifreleme` | Paneldeki parolaları koruyan anahtarlar Linux'ta şifresiz saklanıyor. Yama onları bir sertifikayla şifreler. |
| `05-yonetici-2fa` | Platform yöneticisi 2FA'yı kuramıyor: sayfa durmadan kendini yenilediği için kurulum düğmesi çıkmıyor. |

Ayrıca uygulama SQL Server'a yönetici olarak değil kısıtlı bir hesapla bağlanır: tablo silemez, fatura ve denetim kayıtlarını koruyan kuralları kapatamaz. (Fatura durum geçmişi tablosu bunun dışındadır; panelin geri yükleme özelliği orada daha geniş yetki ister.) Konteyneri salt okunurdur ve ek yetkisi yoktur. Chrome faturayı kendi korumalı alanında açar; `docker/seccomp.json` bunun için Docker'ın sistem çağrısı süzgecine iki izin ekler.

## Neler denendi

Hepsi Ubuntu 24.04 üzerinde, Docker 29 ve Compose 5 ile.

**v7.5.7, 1 Ocak 2027:**

- Sıfırdan kurulum, tarayıcıdaki ilk kurulum formu, 2FA kurulumu, kurtarma kodu ve `2fa-sifirla`
- Nginx Proxy Manager 2.17'nin arkasında v7.5.6'dan güncelleme, eski sürüme dönüş ve yeniden güncelleme (sonuncusu en eski desteklenen Compose 2.24 ile)
- İzin listesi: yabancı adres, sahte `X-Forwarded-For` ve `X-Real-IP`, `ip-ekle`
- PDF'in Chrome'un korumalı alanında hazırlanması, bu alana izin verilmeyen sunucuda da gelmesi
- Yedek ve boş sunucuda geri yükleme, panelin kendi yedeği ve geri yüklemesi
- Deneme kipinde fatura: oluşturma, onay, imza, (sahte) gönderim, PDF, müşteri bağlantısı
- Yazılım HSM'i (SoftHSM) ile fatura imzası

**v7.5.6, 28-30 Aralık 2026** (v7.5.7 ile yeniden denenmedi):

- Docker'ın yeniden başlaması; yavaş diskte kurulum (saniyede 60 işlem, 6 MB), SQL Server'ın ilk açılışının yarıda kesilmesi
- Kurulu paneli Nginx Proxy Manager'ın arkasına alma, geri çıkarma
- Veritabanı dosyası bozukken geri yükleme, disk doluyken yedek
- SQL Server 2022 ve 2025, 2022'den 2025'e geçiş
- Sertifikanın kendiliğinden alınması (Let's Encrypt yerine yerel bir ACME sunucusuyla)
- İl ve ilçe listesinin TKGM'den gelmesi

**Denenmedi:** gerçek GİB bağlantısı, gerçek mali mühür ve HSM, USB kartla imza, Caddy ile gerçek alan adı ve Let's Encrypt, NAS bağlantısı, e-posta ve SMS, pazaryeri bağlantıları. Windows'taki bir kurulumdan taşıma da denenmedi; oradaki şifreli ayarlar Windows'a bağlı olduğu için panelde yeniden girilmeleri gerekir.

## Lisans

GIB Framework'ün telif hakkı Hamza Deniz Yılmaz'a aittir. Bu depo da onun gibi [GPL-3.0](LICENSE) ile lisanslıdır. Derleme sırasında indirilen SQL Server Express, Google Chrome ve GİB şema paketleri kendi lisanslarına tabidir. `docker/seccomp.json`, Docker'ın [varsayılan süzgecinden](https://github.com/moby/profiles/blob/8c7b0d245fcc96dcb12ded02e1c2a976933cda90/seccomp/default.json) türetilmiştir ([Apache-2.0](docker/seccomp.LICENSE)).
