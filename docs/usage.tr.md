# DiskSift kullanım kılavuzu

DiskSift, dosya ve klasörlerin disk kullanımını inceleyip seçilen öğeleri
işletim sisteminin Çöp Kutusu'na veya Geri Dönüşüm Kutusu'na taşıyan bir komut
satırı aracıdır. Varsayılan sürüm Python ile Windows, Linux ve macOS üzerinde
çalışır.

## Gereksinimler ve platformlar

- Python 3.10 veya üstü gerekir. Taşınabilir sürüm yalnızca Python standart
  kütüphanesini kullanır.
- Windows'ta öğeler Windows Shell aracılığıyla Geri Dönüşüm Kutusu'na taşınır.
- Linux'ta FreeDesktop Çöp Kutusu düzeni kullanılır. Birim güvenli, aynı birim
  üzerinde ve üzerine yazmadan taşıma işlemini desteklemiyorsa işlem başarısız
  olur.
- macOS'ta öğeler Finder aracılığıyla Çöp Sepeti'ne taşınır.

Taşınabilir sürümde tarama ve onaylı taşıma komutları vardır. Eski Objective-C
sürümü yalnızca macOS'te `make legacy-macos` ile derlenebilir; daha gelişmiş
etkileşimli arayüzü içerir. Taşınabilir sürümde oturum içi geri alma ve özel
alan tahmini yoktur. Taşınan öğeleri işletim sisteminin kendi Çöp Kutusu veya
Geri Dönüşüm Kutusu arayüzünden geri yükleyin.

## Kurulum

macOS veya Linux'ta `make` ve Python 3.10+ kuruluysa:

```sh
make
make install
```

Varsayılan kurulum yolu `~/.local/bin` dizinidir. Gerekirse bu dizini PATH'e
ekleyin. Kurulum önekini `make install PREFIX=/istediğiniz/yol` ile
değiştirebilirsiniz. Windows'ta Makefile'ın kurulum hedefi Unix benzeri bir
`make` ve `install` ortamı bekler; betiği doğrudan `py -3` ile çalıştırın.

## Kullanım

Depo içinden doğrudan çalıştırma:

```sh
python3 portable/disksift.py --help
python3 portable/disksift.py scan ~/Downloads
python3 portable/disksift.py scan ~/Downloads --json
python3 portable/disksift.py scan ~/Downloads --exclude node_modules --exclude .cache
python3 portable/disksift.py browse ~/Downloads --exclude node_modules
python3 portable/disksift.py trash ~/Downloads/eski-arsiv.zip --confirm TRASH
python3 portable/disksift.py restore ~/.local/share/Trash/files/eski-arsiv.zip
```

Windows'ta `python3` komutu yoksa `py -3 portable\disksift.py ...` kullanın.
Kurulumdan sonra `python3 portable/disksift.py` yerine `disksift` yazabilirsiniz.

Terminal etkileşimliyse parametresiz `disksift` ev dizinini açar. Ok tuşu
desteği yoktur; ekrandaki liste numaralarını ve komutları yazın:
Etkileşimli ekranda sınıf etiketleri renklidir; boyut çubukları öğeleri
birbiriyle karşılaştırmayı, klasör toplamı ve birimdeki boş alan da genel
durumu hızlıca görmeyi sağlar. Ayrıca ad ve yaygın uzantılara göre geliştirme,
önbellek, medya, uygulama ve kişisel dosya grupları için yaklaşık dağılım
gösterilir. Bu gruplama tahmindir, dosya içeriğini taramaz. Çıktı dosyaya
yönlendirilirse veya `NO_COLOR` ayarlıysa renkler kapatılır.

| Komut | İşlem |
| --- | --- |
| `3` | Görünen listede 3. öğeyi aç; dosyaysa bilgisini gösterir |
| `i 3` | 3. öğenin sınıfını, nedenini ve boyutlarını gösterir |
| `s 3` | 3. öğeyi toplu temizlik için seçer veya seçimi kaldırır |
| `t 3` | Tek öğeyi önizler; taşımak için `TRASH` yazarak onay verin |
| `t` | Seçili öğeleri ve toplam ayrılmış alanı önizler; tek `TRASH` onayıyla taşır |
| `u` | Linux'ta bu oturumdaki son taşıma işlemini geri alır |
| `/ ad` | Görünen öğeleri ada göre arar |
| `f candidate`, `f caution`, `f protected` | Sınıfa göre süzer |
| `f clear` | Süzgeci kaldırır |
| `b` | Önceki klasöre döner |
| `r` | Geçerli klasörü yeniler |
| `n` / `p` | Sonraki / önceki sayfa |
| `q` | Çıkar |

`scan [klasör]` verilen klasörün doğrudan öğelerini listeler ve her klasörün
alt öğelerini ölçerek boyutunu hesaplar. Metin çıktısı en büyük 200 doğrudan
öğeyi gösterir. `--json` tüm doğrudan öğeleri ve her öğenin ayrılmış/mantıksal
baytını, alt öğe sayısını, sınıfını ve eksik tarama durumunu verir. Bu, bütün
dosya ağacını düz bir listeye döken envanter değildir.
`--exclude AD`, adı eşleşen öğeleri tüm derinliklerde atlar; birden çok kez
kullanılabilir. Terminalde tarama ilerlemesi gösterilir, `Ctrl+C` iptal eder.

Taşıma komutu da ayrıca kullanılabilir; `--confirm TRASH` zorunludur:

```sh
disksift trash ~/Downloads/eski-arsiv.zip --confirm TRASH
```

Yolu dikkatle kontrol edin. DiskSift dosyayı kalıcı silmez ve Çöp Kutusu'nu
boşaltmaz. Alan, Çöp Kutusu boşaltılana kadar serbest kalmayabilir. Linux'ta
`restore PATH` FreeDesktop metaverisini kullanarak öğeyi geri getirir; hedefte
dosya varsa üzerine yazmayı reddeder. Windows ve macOS'ta işletim sisteminin
Çöp Kutusu arayüzünü kullanın.

## Sınıflar, güvenlik ve ölçüm

- **PROTECTED / KORUMALI:** Taşıma engellenir.
- **CAUTION / DİKKAT:** Kişisel veya proje verisi bulunabilir.
- **CANDIDATE / ADAY:** Adına göre önbellek ya da yeniden üretilebilir çıktı
  olabileceğine dair tahmindir; güvenli silme garantisi değildir.

Taşınabilir sürüm; kök dizini, ev dizininin tamamını, hassas yol parçalarını,
sembolik bağlantıları, özel dosyaları, sabit bağlantıları, birim sınırı
geçişlerini, okunamayan/eksik ağaçları ve derinlik sınırını aşan dizinleri
taşımayı engeller. Bu kurallar her önemli dosyayı tanıyamaz. macOS'teki eski
Objective-C sürümünün kuralları taşınabilir sürümle tamamen aynı değildir.

Sembolik bağlantılar ölçüm sırasında izlenmez. Boyut, işletim sistemi
sağlıyorsa ayrılmış disk bloklarından; sağlamıyorsa mantıksal dosya boyutundan
hesaplanır. İzin kısıtları, dosya sistemi anlık görüntüleri, klonlar ve
metaveriler nedeniyle gösterilen toplam açılacak gerçek alanla farklı olabilir.
Taşınabilir sürüm özel veya yalnızca bu öğeye ait alan tahmini yapmaz.

Windows ve macOS geri yüklemeyi kendi masaüstü Çöp Kutusu arayüzlerinden
sağlar. Linux'ta taşıma FreeDesktop Çöp Kutusu'na yapılır; güvenli taşıma
sağlanamıyorsa DiskSift kopyalama veya üzerine yazma denemeden hata verir.
