# DiskSift kullanım kılavuzu

## Homebrew ile kurulum

```sh
brew tap abdullahkabakk/tap
brew trust --formula abdullahkabakk/tap/disksift
brew install abdullahkabakk/tap/disksift
```

Yalnızca DiskSift formülüne güven verilir. Yardım için `disksift --help`
çalıştırın. Güncellemek için `brew upgrade disksift` kullanın.

## Kaynaktan derleme

```sh
make
./build/disksift
```

Komutu her klasörden kullanmak için `make install` çalıştırın.
`~/.local/bin` PATH içinde değilse terminalde `export PATH="$HOME/.local/bin:$PATH"`
çalıştırın. Kalıcı kullanım için satırı kabuk ayarlarınıza ekleyin.

```sh
disksift ~/Downloads
disksift scan ~/.npm
disksift /
```

Kök ve ev dizini taramaları uzun sürebilir. Araç yönetici izni istemez.
macOS gizlilik kısıtlamaları bazı klasörlerin eksik görünmesine yol açabilir.

## Gezinme

Varsayılan dil İngilizcedir. Türkçe için `DISKSIFT_LANG=tr disksift`
çalıştırın.

- Ok tuşları ve Enter ile öğe seçin veya `3` ile klasöre girin.
- `i 3` boyutu, sınıflandırmayı ve olası alan kullanım nedenini gösterir.
- `e 3` dosya sisteminin bildirdiği özel alanı tahmin eder.
- `t 3` önizleme ve Çöp Sepeti onayı ister.
- `u` bu oturumda taşınan son öğeyi geri yükler.
- `/ ad` arar, `f candidate` filtreler, `f clear` filtreyi kaldırır.
- `b` geri döner, `r` yeniden tarar, `n` ve `p` sayfa değiştirir.
- `q` çıkar.

Kırmızı **PROTECTED** öğeler taşınamaz. Sarı **CAUTION** kişisel veya proje
verisi olabilir. Yeşil **CANDIDATE** etiketi önbellek ya da derleme çıktısı
tahminidir. Adayların içeriğini kontrol edin. Bağlantılar, özel dosyalar ve
hassas içerik taşıma işlemini engelleyebilir.

Boyutlar ayrılmış disk bloklarına dayanır. APFS paylaşımı ve anlık görüntüler
nedeniyle gerçek boşalan alan farklı olabilir. `e` tahmini bazı dosya
sistemlerinde kullanılamaz. Geri yükleme mevcut bir dosyanın üzerine yazmaz.
