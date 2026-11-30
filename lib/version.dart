/// Uygulama versiyonu. Her revizyonda artırılır ve aşağıdaki listeye yeni bir kayıt eklenir.
/// Biçim: YYAA.NN  (örn. 2611.04 = 2026 Kasım, o aydaki 4. versiyon)
const appVersion = '2611.04';

class ChangeEntry {
  final String version;
  final String date;
  final List<String> items;
  const ChangeEntry(this.version, this.date, this.items);
}

/// En yeni versiyon en üstte.
const changelog = <ChangeEntry>[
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
