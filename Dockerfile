# GIB Framework'ün kaynak kodu bu depoda değildir. Aşağıdaki commit derleme
# sırasında indirilir, yamalar/ klasöründeki düzeltmeler uygulanır ve derlenir.
# v7.5.7 (01.01.2027)
ARG GIB_COMMIT=07a772c700b79c94b9b1e80617e89103788e9482
ARG MSSQL_SURUM=2022-latest

FROM node:24-bookworm-slim AS node

# ---------------------------------------------------------------- kaynak kod
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS kaynak
ARG GIB_COMMIT
WORKDIR /src
RUN git init -q . \
 && git fetch -q --depth 1 https://github.com/hamzadenizyilmaz/GIB-Framework.git "$GIB_COMMIT" \
 && git checkout -q --detach FETCH_HEAD
COPY yamalar/ /yamalar/
RUN git apply /yamalar/*.patch

# ------------------------------------------------- resmî GİB şemaları (UBL-TR)
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS semalar
# GİB paketi değiştirirse betik durur. İnceledikten sonra kabul etmek için 1 yapın.
ARG GIB_SEMA_ONAYI=
COPY --from=kaynak /src/GIBFramework/Scripts/ /betik/
RUN pwsh -NoProfile -File /betik/Install-GibOfficialSchemas.ps1 -TargetDir /sema/Gib ${GIB_SEMA_ONAYI:+-AcceptChangedPackage}

# ------------------------------------------------------------------- derleme
FROM kaynak AS derleme
COPY --from=node /usr/local/bin/node /usr/local/bin/
COPY --from=node /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/npm
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm
# NU190x: bir NuGet paketine sonradan güvenlik uyarısı yayımlanırsa derleme durmasın, uyarı versin.
RUN --mount=type=cache,target=/root/.nuget/packages --mount=type=cache,target=/root/.npm \
    dotnet publish GIBFramework/GIBFramework.csproj -c Release -o /cikti \
      "-p:WarningsNotAsErrors=NU1901%3BNU1902%3BNU1903%3BNU1904"

# ------------------------------------------- veritabanını kuran tek seferlik iş
FROM mcr.microsoft.com/mssql/server:${MSSQL_SURUM} AS dbkur
COPY --from=kaynak /src/database/ /betik/
COPY --chmod=755 docker/db-kur.sh /usr/local/bin/db-kur
ENTRYPOINT ["db-kur"]

# ----------------------------------------------------------------- uygulama
FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS app
# Chrome, faturanın GİB görünümünü PDF'e çevirir. Google yeni sürüm yayımlayınca
# bu dosya değişir ve alttaki katman yeniden kurulur.
ADD https://dl.google.com/linux/chrome/deb/dists/stable/Release /etc/chrome-release
ADD --chmod=644 https://dl.google.com/linux/linux_signing_key.pub /etc/apt/keyrings/google.asc
RUN echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/google.asc] https://dl.google.com/linux/chrome/deb/ stable main" \
      > /etc/apt/sources.list.d/google-chrome.list \
 && apt-get update -q \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends \
      google-chrome-stable fonts-liberation fonts-dejavu-core fonts-crosextra-carlito curl jq \
 && rm -rf /var/lib/apt/lists/* \
 && install -d -o "$APP_UID" -g "$APP_UID" /data /yedek
COPY --from=semalar /sema/Gib/ /app/DAL/Gib/
COPY --from=derleme /cikti/ /app/
COPY --chmod=755 docker/app-baslat.sh /usr/local/bin/app-baslat
COPY --chmod=755 docker/ip-ekle.sh /usr/local/bin/ip-ekle
COPY --chmod=755 docker/chrome-pdf.sh /usr/local/bin/chrome-pdf
ENV HOME=/tmp GIB_PDF_BROWSER_PATH=/usr/local/bin/chrome-pdf
# TKGM il ve ilçe servisini Aralık 2026'da yeniledi, ana projedeki eski adres yanıt vermiyor.
ENV Locations__TkgmBaseUrl=https://cbsapi.tkgm.gov.tr/megsiswebapi.v8.1/api/idariYapi/
USER $APP_UID
WORKDIR /data
ENTRYPOINT ["app-baslat"]
