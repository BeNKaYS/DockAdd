<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="DockAdd simgesi">
</p>

<h1 align="center">DockAdd</h1>

<p align="center">
  macOS Dock'undaki uygulamaları boşluk ve çizgilerle gruplamak için küçük bir SwiftUI uygulaması.
</p>

---

Dock kalabalıklaştıkça uygulamaları bulmak zorlaşır. DockAdd, Dock'unun bir önizlemesini gösterir. Uygulamaların arasına **boşluk** ya da **isimli, renkli çizgi** koyup onları "Yapay Zeka", "İletişim", "Geliştirme" gibi gruplara ayırmanı sağlar. Uygulamaları türlerine göre otomatik gruplamayı da önerebilir.

## Özellikler

- **Boşluk ve çizgi ekleme:** macOS'un kendi küçük ve geniş boşluklarının yanında, Dock'ta normalde olmayan dikey bir **çizgi ayraç**.
- **İsimli ayraçlar:** Çizgiye bir ad ver; Dock'ta fareyle üstüne gelince grubun adı görünür.
- **Çizgi stilleri:** 9 renk, 3 kalınlık (ince, orta, kalın), 3 uzunluk (kısa, orta, uzun). Varsayılan stili tek tıkla bütün çizgilere uygulayabilirsin.
- **Sürükle-bırak:** Önizlemede simgeleri sürükleyerek sırala. Finder'dan uygulama sürükleyip Dock'a ekle, sağ tıklayıp kaldır.
- **Otomatik gruplama:** Uygulamaları paket kimliklerine, adlarına ve App Store kategorilerine göre tarayıcılar, yapay zeka, iletişim, geliştirme gibi gruplara ayırır.
- **Grupları düzenle:** Mevcut dizilimini ayraçlardan bölerek gruplar hâlinde açar. Uygulamaları gruplar arasında sürükle, grupları yeniden adlandır, sırala, yeni grup aç.
- **Toparla:** Yan yana duran ayraçları teke indirir, baştaki ve sondakileri siler.
- **Güvenli uygulama:** Hiçbir değişiklik sen **Dock'a Uygula** demeden yazılmaz. Her uygulamadan önce Dock ayarların otomatik yedeklenir ve **Yedekler** menüsünden tek tıkla geri dönülebilir.

## Gereksinimler

- macOS 14 veya üzeri (macOS 27 üzerinde geliştirildi)
- Swift 5.10+ derleyicisi. Xcode gerekmez, Komut Satırı Araçları yeterli:

  ```sh
  xcode-select --install
  ```

## Kurulum

```sh
git clone <depo-adresi> DockAdd
cd DockAdd
./build.sh
cp -R build/DockAdd.app /Applications/
```

`build.sh` sürüm derlemesi yapar, `build/DockAdd.app` paketini oluşturur ve yerel (ad-hoc) olarak imzalar.

> Uygulama Apple tarafından imzalanmadığı için ilk açılışta macOS uyarı verebilir. Kendi bilgisayarında derlediğin sürümde bu genellikle çıkmaz; çıkarsa uygulamaya sağ tıklayıp **Aç** de.

## Kullanım

1. DockAdd'i aç. Pencerede Dock'undaki uygulamaların önizlemesi görünür.
2. İki simge arasındaki **+** işaretine tıklayıp **Küçük boşluk**, **Geniş boşluk**, **Çizgi** ya da **Uygulama ekle…** seç.
3. Bir çizgiye **sağ tıklayıp** isim ver, renk, kalınlık ve uzunluk seç, türünü değiştir ya da kaldır.
4. İstersen sağ üstten **Otomatik Grupla** veya **Grupları Düzenle** ile gruplamayı toplu yap, sonra **Taslağa Uygula** de.
5. Sonuçtan memnunsan **Dock'a Uygula**ya bas. Dock bir an kapanıp yeni düzenle açılır.

Vazgeçmek için **Vazgeç**, eski bir düzene dönmek için **Yedekler** menüsünü kullan.

## Nasıl çalışır?

DockAdd, Dock'un tercih dosyasındaki (`com.apple.dock`) `persistent-apps` listesini düzenler ve ardından Dock'u yeniden başlatır.

- **Boşluklar** macOS'un yerleşik `small-spacer-tile` ve `spacer-tile` öğeleridir.
- **Çizgiler** için macOS'ta yerleşik bir seçenek yoktur. DockAdd her çizgi için açılınca hemen kapanan, simgesi dikey bir çizgi olan minik bir uygulama paketi üretir. Dock aynı uygulamayı iki kez göstermediği için her çizgi ayrı bir pakettir. Paketin dosya adı, Dock'ta üstüne gelince görünen isimdir.
- macOS 26 ve sonrası, paketin içindeki şeffaf simgeleri gri bir kutunun içine koyar. Bunu aşmak için çizginin simgesi Finder'ın "özel simge" yöntemiyle atanır; böylece Dock'ta yalnızca çizgi görünür.

### Dosyalar

| Konum | İçerik |
|---|---|
| `~/Library/Application Support/DockAdd/Dividers/` | Çizgi ayraç paketleri. Dock'tan kaldırılanlar bir sonraki uygulamada silinir. |
| `~/Library/Application Support/DockAdd/Icons/` | Her stil için üretilmiş çizgi simgeleri (önbellek) |
| `~/Library/Application Support/DockAdd/Backups/` | Her uygulamadan önce alınan Dock yedekleri (`.plist`) |

Bir yedeği elle geri yüklemek için:

```sh
defaults import com.apple.dock ~/Library/Application\ Support/DockAdd/Backups/<yedek>.plist
killall Dock
```

## Sınırlamalar

- Bir çizgi Dock'ta bir simge genişliği kadar yer kaplar. Dock'un kendi uygulama/klasör ayracı kadar ince bir yer tutmaz.
- Çizgiye tıklanırsa kısa bir an zıplar ve hiçbir şey yapmaz.
- Şimdilik yalnızca Dock'un uygulamalar bölümü düzenlenir. Sağdaki klasör ve belge bölümüne dokunulmaz.
- Otomatik gruplama tahmine dayanır. Tanımadığı uygulamaları **Diğer** grubuna koyar; bunları elle taşıyabilirsin.

## Proje yapısı

```
DockAdd/
├── Package.swift
├── build.sh                  # Derler ve DockAdd.app paketini oluşturur
├── Resources/
│   └── AppIcon.icns
└── Sources/DockAdd/
    ├── DockAddApp.swift      # Uygulama girişi
    ├── ContentView.swift     # Arayüz: önizleme, sürükle-bırak, gruplama penceresi
    ├── DockStore.swift       # Dock tercihlerini okuma/yazma, taslak, yedekler
    ├── DividerFactory.swift  # Çizgi ayraç paketlerini ve simgelerini üretir
    ├── DividerStyle.swift    # Renk, kalınlık, uzunluk
    └── GroupSuggester.swift  # Otomatik gruplama kuralları
```

> Not: Komut Satırı Araçları SwiftUI'nin makro eklentilerini içermediği için kodda `@State` yerine `ObservableObject` kullanılır. Bu sayede proje Xcode olmadan derlenir.
