#!/usr/bin/env python3
"""Deneme kipindeki paneli baştan sona dener: giriş, fatura, onay, imza, sahte gönderim, PDF, müşteri bağlantısı.

Kullanım: python3 deneme.py https://fatura.firma.com PAROLA [-k]

PAROLA, "./gib.sh demo" komutunun yazdığı paroladır. İzin listesindeki bir bilgisayardan çalıştırın;
sunucunun kendisi listede değildir. -k, Caddy'nin kendi sertifikası kullanılıyorsa denetimi kapatır.
"""
import json
import ssl
import sys
import urllib.error
import urllib.request
import uuid

FATURA = {
    "profile": "TEMELFATURA", "typeCode": "SATIS", "currency": "TRY",
    "customer": {"taxId": "11111111111", "kind": "NaturalPerson", "title": "Ayşe Yılmaz", "firstName": "Ayşe",
                 "familyName": "Yılmaz", "street": "Çınar Sokak", "buildingNumber": "5", "district": "Şişli",
                 "city": "İstanbul", "email": "ayse@example.com"},
    "lines": [{"name": "Web hosting – yıllık (ığüşöç İĞÜŞÖÇ)", "quantity": 1, "unitPrice": 1000, "vatRate": 20}],
}

argumanlar = [a for a in sys.argv[1:] if a != "-k"]
if len(argumanlar) != 2:
    sys.exit(__doc__)
adres, parola = argumanlar[0].rstrip("/"), argumanlar[1]
tls = ssl._create_unverified_context() if "-k" in sys.argv else None
# Panel, curl gibi araçların kimliğini görünce 403 verir.
basliklar = {"User-Agent": "Mozilla/5.0 deneme.py", "Content-Type": "application/json"}


def iste(yontem, url, govde=None):
    istek = urllib.request.Request(url, method=yontem, data=None if govde is None else json.dumps(govde).encode(),
                                   headers={**basliklar, "Idempotency-Key": str(uuid.uuid4())})
    try:
        with urllib.request.urlopen(istek, timeout=60, context=tls) as yanit:
            return yanit.read()
    except urllib.error.HTTPError as e:
        sys.exit(f"HATA: {yontem} {url} -> {e.code}\n{e.read()[:500].decode(errors='replace')}")
    except urllib.error.URLError as e:
        sys.exit(f"HATA: {url} açılamadı: {e.reason}")


def api(yontem, yol, govde=None):
    return json.loads(iste(yontem, f"{adres}/v3/api/{yol}", govde))


def denetle(ad, kosul):
    print(("tamam  " if kosul else "HATA   ") + ad)
    if not kosul:
        sys.exit(1)


oturum = api("POST", "auth/login", {"userCode": "yonetici", "password": parola})
basliklar["Authorization"] = "Bearer " + oturum["accessToken"]
denetle("giriş", True)
denetle("sistem hazır", api("GET", "system/readiness")["ready"])

no = api("POST", "invoices", FATURA)["id"]
for adim in ("submit", "approve", "sign", "transmit", "refresh-status"):
    son = api("POST", f"invoices/{no}/{adim}", {})
denetle(f"fatura {son['documentNumber']} oluşturuldu, imzalandı, gönderildi", son["status"] in ("Sent", "Delivered"))
denetle("XML imzalı", b"SignatureValue" in iste("GET", f"{adres}/v3/api/invoices/{no}/ubl"))
pdf = iste("GET", f"{adres}/v3/api/invoices/{no}/pdf")
denetle("PDF'i Chrome üretti", pdf.startswith(b"%PDF") and b"Skia/PDF" in pdf)

baglanti = next(v for v in api("GET", f"invoices/{no}/share-link").values() if isinstance(v, str) and "/f/" in v)
del basliklar["Authorization"]
denetle("müşteri bağlantısı girişsiz açılıyor", b"<html" in iste("GET", baglanti).lower())
