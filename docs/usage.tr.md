# DiskSift kullanım kılavuzu

DiskSift, Windows, Linux ve macOS için komut satırı disk kullanım
gezginidir. Büyük dosya ve klasörleri bulabilir, inceleyebilir ve seçilen tek
bir öğeyi işletim sisteminin Çöp Kutusu'na veya Geri Dönüşüm Kutusu'na
taşıyabilirsiniz. Ana uygulama Rust ile yazılmıştır.

## Gereksinimler ve platform desteği

Kaynak koddan derlemek için Rust araç zinciri ve Cargo gerekir. Cargo derleme
bağımlılıklarını indirir. Python yedek uygulaması Python 3.10+ ve standart
kütüphane ile çalışır.

- Linux'ta öğeler kullanıcının FreeDesktop Çöp Kutusu'na taşınır. Başka bir
  birimdeki öğeler için birime özel Çöp Kutusu hedefleri henüz desteklenmez;
  taşıma bu durumda başarısız olabilir.
- Windows'ta öğeler Windows Shell üzerinden Geri Dönüşüm Kutusu'na taşınır.
- macOS'ta öğeler Finder üzerinden Çöp Sepeti'ne taşınır.
- `restore` komutu şimdilik yalnızca Linux Çöp Kutusu öğelerini geri yükler.
  Windows ve macOS'ta kendi Çöp Kutusu arayüzlerini kullanın.

## Derleme ve kurulum

Rust ve Cargo kuruluysa:

```sh
cargo build --release --manifest-path rust/Cargo.toml
cargo install --path rust
```

İlk komut release ikilisini derler. İkinci komut `disksift` komutunu Cargo'nun
ikili dizinine kurar; bu dizin PATH içinde olmalıdır. Linux ve macOS'ta Makefile
da kullanılabilir; `make install` varsayılan olarak `~/.local/bin` dizinine
kurulum yapar.

Make kullanmadan Rust sürümünü doğrudan çalıştırabilirsiniz:

```sh
cargo run --manifest-path rust/Cargo.toml -- --version
cargo run --manifest-path rust/Cargo.toml -- scan ~/Downloads
```

Python yedek sürümü:

```sh
make python-fallback
python3 portable/disksift.py scan ~/Downloads
```

Windows'ta `python3` komutu yoksa `py -3 portable\disksift.py ...` kullanın.
Python sürümünün özellikleri Rust ana uygulamasıyla tamamen aynı değildir.

## Etkileşimli kullanım

Terminal etkileşimliyse argümansız `disksift`, ev dizinini açar. İstem satırına
komut yazın:

| Komut | İşlem |
| --- | --- |
| `3` | Görünen listede 3. öğeyi aç; dosyaysa bilgi gösterir |
| `i 3` | 3. öğenin sınıfını, nedenini ve boyutlarını gösterir |
| `t 3` | Tek öğe için taşıma adımını başlatır; istemde `TRASH` yazıp onaylayın |
| `/ ad` | Görünen öğelerde ada göre arar |
| `f candidate`, `f caution`, `f protected` | Sınıfa göre süzer |
| `f clear` | Süzgeci kaldırır |
| `b` | Önceki klasöre döner |
| `r` | Geçerli klasörü yeniler |
| `q` | Çıkar |

Arayüz yazı tabanlıdır; ok tuşlarıyla gezinme yoktur. `n`/`p` ile sayfa
değiştirin, `s N` ile öğe seçin, `t` ile toplu taşıma önizlemesini açın ve
Linux'ta oturum içinde son Çöp Kutusu taşımasını `u` ile geri alın. Etkileşimli
terminalde tarama ilerlemesi gösterilir. Her sayfada en fazla 20 öğe vardır.

## Rapor ve doğrudan taşıma komutları

```sh
disksift scan [klasör] [--json] [--exclude AD]
disksift trash yol --confirm TRASH
disksift restore çöp-kutusu-yolu
```

Örnekler:

```sh
disksift scan ~/Downloads
disksift scan ~/Downloads --json --exclude node_modules
disksift trash ~/Downloads/eski-arsiv.zip --confirm TRASH
```

`scan`, verilen klasörün doğrudan öğelerini listeler ve klasörlerin boyutunu
alt öğelerini ölçerek hesaplar. Metin çıktısında en büyük 200 doğrudan öğe
gösterilir; JSON tüm doğrudan öğeleri içerir. `--exclude AD`, ada uyan
klasörleri hem üst düzey listeden hem de alt klasör ölçümünden çıkarır. Raporda
ayrılmış ve mantıksal bayt, sınıf, alt öğe sayısı ve eksik tarama durumu bulunur.
Bu rapor her alt dosyayı düz biçimde listeleyen tam bir envanter değildir.

`trash` komutu için `--confirm TRASH` zorunludur. Yolu kontrol edip onaylayın.
DiskSift öğeyi kalıcı olarak silmez ve Çöp Kutusu'nu boşaltmaz. Linux'ta
`restore`, kullanıcının Çöp Kutusu `files` dizinindeki öğe yolunu alır:

```sh
disksift restore "$HOME/.local/share/Trash/files/eski-arsiv.zip"
```

## Güvenlik ve ölçüm

DiskSift ölçüm sırasında sembolik bağlantıları izlemez. Dosya sistemi kökü,
ev dizininin tamamı, hassas yol parçaları, sembolik bağlantılar, özel dosyalar,
sabit bağlantılı dosyalar, okunamayan/eksik ağaçlar, dosya sistemi sınırı
geçişleri ve derinlik sınırını aşan ağaçlar taşınamaz. Hedef işletim sistemine
aktarılmadan hemen önce yeniden kontrol edilir. Windows ve macOS'un yerel Çöp
Kutusu API'leri yol kabul ettiğinden doğrulama ile taşıma arasında küçük bir
yarış aralığı kalabilir.

- **PROTECTED / KORUMALI:** Taşıma engellenir.
- **CAUTION / DİKKAT:** Kişisel veya proje verisi olabilir.
- **CANDIDATE / ADAY:** İsim temelli tahmine göre önbellek ya da yeniden
  üretilebilir çıktı olabilir; güvenli silme garantisi değildir.

Unix sistemlerinde boyut ayrılmış disk bloklarına, Windows'ta mantıksal boyuta
dayanır. Klasör toplamı okunabilen alt öğeleri kapsar. Anlık görüntüler,
klonlar, metaveriler, izin kısıtları ve Çöp Kutusu davranışı açılan gerçek
alanı değiştirebilir. Taşınan alan Çöp Kutusu boşaltılana kadar serbest
kalmayabilir. Rust sürümü özel/yalnızca bu öğeye ait alan tahmini yapmaz.

## Python yedek sürümü

`portable/disksift.py` standart kütüphane tabanlı yedek uygulamadır. Yardım için
`python3 portable/disksift.py --help` (Windows'ta `py -3`) kullanın. Tarama,
onaylı taşıma ve yazı tabanlı gezgin sunar; Rust ile aynı özelliklere sahip
değildir. Linux geri yükleme ve `--exclude` seçeneği Python sürümünde yoktur.
