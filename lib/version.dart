/// Uygulama versiyonu. Her revizyonda artırılır ve aşağıdaki listeye yeni bir kayıt eklenir.
/// Biçim: YYAA.NN  (örn. 2611.05 = 2026 Kasım, o aydaki 5. versiyon)
const appVersion = '2612.01';

class ChangeEntry {
  final String version;
  final String date;
  final List<String> items;
  const ChangeEntry(this.version, this.date, this.items);
}

/// En yeni versiyon en üstte.
const changelog = <ChangeEntry>[
  ChangeEntry('2612.01', '04.12.2026', [
    'Derleme hatası düzeltildi: version.dart içindeki fazladan tırnak işareti kaldırıldı.',
  ]),
  ChangeEntry('2611.05', '30.11.2026', [
   'Kaydedilen Sayımlar ekranında bir sayım açıldığında sol üstte Kaydet butonu eklendi.',
    'Kaydet\'e basınca dosyanın nereye kaydedileceği soruluyor; sayım mevcut 44 kolonlu "Excel" şablonunda kaydediliyor.',
    'Excel oluşturma kodu ortak dosyaya (excel_export.dart) taşındı; sayım ekranı ve kaydedilen sayımlar aynı şablonu kullanıyor.',

    'Excel çıktısı sabit şablona geçirildi (44 kolonlu "Excel" sayfası, başlıklar değişmez).',
    'Barcode = okutulan barkod, ItemTypeCode = 1, ItemCode = ürün kodu, ColorCode = renk, ItemDim1Code = beden, Qty1 = miktar, UnitOfMeasureCode = AD.',
    'LineDescription = Lokasyon - Cihaz adı - Kullanıcı adı. Ürün adı, özellikler ve depo ITAtt01-ITAtt10 (Y kolonundan itibaren) kolonlarına yazılıyor.',
    'Kamera ekranında alt panel kamera görüntüsünün üstünden kaldırıldı, okutulan barkod ve ürün adı büyük yazıyla görünüyor.',
    'Tanımsız barkodda hata sesi aynı kalarak "Devam etmek istiyor musunuz?" penceresi (Evet/Hayır) eklendi. Hayır: barkod sayımdan çıkarılır ve sayım listesine dönülür.',
    'Versiyon geçmişi Ayarlar ekranında ayrı bir pencerede (kaydırmalı) gösteriliyor.',
  ]),
  ChangeEntry('2611.04', '30.11.2026', [
    'Sayım Excel\'e kaydedilirken kaydedilecek yer ve dosya adı kullanıcıya soruluyor.',
    'SP script dosyası (.txt) kaydedilirken kaydedilecek yer kullanıcıya soruluyor.',
    'SP script\'inde Barkod1, Barkod2, Barkod3, Barkod4 alanları yer alıyor.',
    'Uygulamaya versiyon numarası eklendi (ana ekranda ve ayarlarda görünür).',
    'Ayarlar ekranına versiyon geçmişi listesi eklendi.',
  ]),
  ChangeEntry('2611.03', '29.11.2026', [
    'Ürün verisine Barkod1-Barkod4 kolonları eklendi; bir barkod iki satırda bulunamaz.',
    'Okutmada onay sesi, tanımsız barkodda hata sesi eklendi; Ayarlar\'dan Ses aç/kapa.',
    'Kamera ekranında okunan barkod ve ürün adı gösteriliyor; tanımsız barkodda kırmızı "TANIMSIZ BARKOD OKUTTUNUZ" uyarısı.',
    'Listede ürüne dokununca tüm ürün bilgilerini gösteren pencere (Geri düğmeli) açılıyor.',
    'Yeni logo ve uygulama ikonu, ana ekranda logo arka plana yedirildi.',
    'Kamera çerçevesi küçültüldü.',
  ]),
];
