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

- `3` klasöre girer veya dosyanın bilgisini gösterir.
- `i 3` boyutu, sınıflandırmayı ve olası alan kullanım nedenini gösterir.
- `s 3` öğeyi Çöp Sepeti'ne taşımak için onay ister.
- `g` geri döner, `y` yeniden tarar, `n` ve `p` sayfa değiştirir.
- `q` çıkar.

Kırmızı **KORUMALI** öğeler taşınamaz. Sarı **DIKKAT** kişisel veya proje
verisi olabilir. Yeşil **ADAY** etiketi önbellek ya da derleme çıktısı tahminidir.
Adayların içeriğini de kontrol edin. Alanı geri kazanmak için Çöp Sepeti'ni
Finder üzerinden boşaltmanız gerekebilir.

Boyutlar ayrılmış disk bloklarına dayanır. APFS paylaşımı ve anlık görüntüler
nedeniyle gerçek boşalan alan farklı olabilir.
