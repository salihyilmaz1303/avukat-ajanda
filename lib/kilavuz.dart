// Uygulama içi kullanım kılavuzu ve "Adalet Terazisi" yardımcısının
// internetsiz cevap motoru (anahtar kelime eşleştirme).

class KilavuzMaddesi {
  final String baslik;
  final String metin;
  final List<String> anahtarlar;
  final String? hedef; // yardim.dart'taki ekran kimliği
  final String? hedefEtiketi;
  const KilavuzMaddesi(
    this.baslik,
    this.metin,
    this.anahtarlar, {
    this.hedef,
    this.hedefEtiketi,
  });
}

const kilavuz = <KilavuzMaddesi>[
  KilavuzMaddesi(
    'Ofis olarak birlikte çalışma',
    'Yönetici: Ayarlar → Kullanım türü → "Yönetici olarak ofis kur". Ofis '
        'verisi yöneticinin kendi Google Drive\'ında durur. Yönetici '
        'Paneli\'nin Ekip sekmesinden kişi ekleyip davet mesajını gönderin. '
        'Çalışan: "Davetle katıl"ı seçip mesajı yapıştırır ve yalnız '
        'kendisine atanan dosya, iş ve tebligatları görür. Çalışanların '
        'gönderdikleri, yöneticinin uygulaması bir cihazda açıkken işlenir.',
    ['ofis', 'kurumsal', 'yönetici', 'patron', 'davet', 'ekip', 'çalışan'],
  ),
  KilavuzMaddesi(
    'Emsal karar arama',
    'Ana sayfanın üstündeki tokmak simgesine basın. Anahtar kelimeleri yazın, '
        'Yargıtay, UYAP Emsal (istinaf ve ilk derece) ya da Danıştay\'ı seçin. '
        'Tam ifade için tırnak ("kesin süre"), dışlamak için eksi (-ceza) '
        'kullanın. Kararı açınca kelimeler sarıyla işaretlenir; "Dosyaya '
        'kaydet" ile kararı dosyanın Belgeler sekmesine eklersiniz.',
    ['emsal', 'içtihat', 'yargıtay', 'danıştay', 'karar ara', 'emsal karar'],
  ),
  KilavuzMaddesi(
    'Genel arama',
    'Ana sayfanın üstündeki büyüteçle müvekkil adı, esas no, mahkeme, not, '
        'görüşme ve belge adlarında arayın. "Belgelerin içinde de ara"yı '
        'açarsanız PDF, UDF ve Word belgelerinin metni de taranır.',
    ['ara', 'arama', 'bul', 'müvekkil bul', 'esas no ara'],
  ),
  KilavuzMaddesi(
    'Aylık özet',
    'Ana sayfanın üstündeki grafik simgesi: seçtiğiniz aydaki duruşmalar, '
        'son günler, beklenen taksitler, alınan ücret ve avanslar, masraflar.',
    ['aylık', 'özet', 'rapor', 'ay', 'gelir', 'tahsilat'],
  ),
  KilavuzMaddesi(
    'Google / Outlook takvimine aktarma',
    'Ana sayfanın üstündeki paylaş simgesiyle duruşmalar ve son günler bir '
        'takvim dosyasına (.ics) kaydedilir. Outlook\'ta açıp ekleyin; Google '
        'Takvim\'de bilgisayardan Ayarlar → İçe aktar ile yükleyin. Tekrar '
        'aktarınca kayıtlar çoğalmaz.',
    ['takvim', 'google takvim', 'outlook', 'aktar', 'ics', 'senkron'],
  ),
  KilavuzMaddesi(
    'Adli tatil ve resmî tatiller',
    'Son gün hafta sonu, resmî tatil ya da bayrama düşerse ilk iş gününe '
        'kayar. Adli tatile (20 Temmuz–31 Ağustos) düşen süreler hukukta 7 '
        'Eylül\'e (HMK 104), ceza dosyalarında 3 Eylül\'e (CMK 331) uzar. '
        'Acele işlerde uzama olmaz; Ayarlar → Görünüm\'den kapatabilir ya da '
        'son günü elle düzeltebilirsiniz.',
    ['adli tatil', 'tatil', 'bayram', 'uzatma', 'hmk 104'],
  ),
  KilavuzMaddesi(
    'Yeni dosya ekleme',
    'Dosyalar sekmesinde sağ alttaki + düğmesine basın. Esas no, mahkeme, '
        'müvekkil ve müvekkil sıfatını (davacı, davalı vb.) girin. Müvekkil '
        'sıfatı, zabıttan iş çıkarırken hangi sürenin size ait olduğunu '
        'anlamak için kullanılır.',
    ['dosya', 'ekle', 'yeni', 'dava', 'esas', 'oluştur', 'aç'],
    hedef: 'dosyalar',
    hedefEtiketi: 'Dosyalara git',
  ),
  KilavuzMaddesi(
    'Duruşma ekleme ve sonuç girme',
    'Dosyanın Duruşmalar sekmesinden "Duruşma ekle" ile tarih, saat ve salonu '
        'girin. Duruşma geçince ana sayfada "Sonuç girilmedi" listesinde çıkar; '
        '"Sonuç gir" ile ara kararı yazar, sonraki duruşmayı ve verilen süreyi '
        'eklersiniz.',
    ['duruşma', 'sonuç', 'ara karar', 'celse', 'ertele', 'tarih', 'salon'],
  ),
  KilavuzMaddesi(
    'Zapttan yapılacakları otomatik çıkarma',
    'Duruşmadan çıkınca "Sonuç gir" ekranındaki kutudan zabıt dosyasını '
        '(PDF, UYAP .udf veya Word) seçin ya da metnini yapıştırın. Uygulama '
        '"GEREĞİ DÜŞÜNÜLDÜ" maddelerini okur; size verilen süreleri ve sonraki '
        'duruşmayı takviminize kaydeder, karşı tarafa verilen süreleri ayrıca '
        'listeler. Taranmış PDF\'lerde metin okunamaz, metni yapıştırın.',
    [
      'zabıt',
      'zapt',
      'zaptı',
      'tutanak',
      'gereği düşünüldü',
      'otomatik',
      'iş çıkar',
      'pdf',
      'udf',
    ],
  ),
  KilavuzMaddesi(
    'Süre hesabı nasıl yapılır?',
    'Süre, tebliğ tarihinden başlar. Gün süreleri ertesi günden sayılır; '
        'hafta ve ay süreleri aynı gün adına/tarihine denk gelir. Son gün hafta '
        'sonu veya resmi tatile denk gelirse ilk iş gününe kayar. Adli tatile '
        '(20 Temmuz - 31 Ağustos) denk gelen süreler için uyarı gösterilir. '
        'Hesap öneridir, kesin süreleri mutlaka kontrol edin.',
    [
      'süre',
      'hesap',
      'son gün',
      'tatil',
      'adli tatil',
      'bayram',
      'kesin süre',
      'hafta',
      'ay',
    ],
  ),
  KilavuzMaddesi(
    'Tebligat geldi: son günü hesaplama',
    'Yapılacaklar ekranındaki zarf simgesine ya da ana sayfadaki + menüsünde '
        '"Tebligat geldi"ye basın. Hazır sürelerden birini (cevap dilekçesi, '
        'istinaf vb.) seçin. E-tebligatsa "UETS" anahtarını açıp UETS\'ye ulaştığı '
        'günü girin; tebliğ tarihi otomatik olarak 5 gün sonrası hesaplanır.',
    ['tebligat', 'tebliğ', 'geldi', 'cevap', 'istinaf', 'temyiz', 'son gün'],
    hedef: 'tebligat',
    hedefEtiketi: 'Tebligat gir',
  ),
  KilavuzMaddesi(
    'UETS\'den tebligat çekme',
    'Yapılacaklar ekranındaki bulut simgesine basın; UETS uygulamanın içinde '
        '(telefonda ve bilgisayarda) açılır. e-Devlet, e-imza veya mobil imza '
        'ile girin ve "Açılmamışları çek"e (ya da "Tümünü çek"e) basın. '
        'Uygulama tebligat listesini okur, açtığınız ya da indirdiğiniz tebligat ve üst yazı PDF\'lerini '
        '"Tebligatlarım"a kaydeder, esas numarasından dosyayı bulur, '
        'tebligattaki süreyi (ör. "2 hafta içinde") okuyup son günü '
        'tebliğ tarihinden (UETS\'ye ulaşma + 5 gün) hesaplar. Süreyi '
        '"Süreyi düzenle" ile değiştirebilirsiniz.',
    [
      'uets',
      'e-tebligat',
      'elektronik tebligat',
      'çek',
      'giriş',
      'mobil imza',
      'e-devlet',
      'üst yazı',
      'tebligatlarım',
    ],
    hedef: 'uets',
    hedefEtiketi: 'UETS\'yi aç',
  ),
  KilavuzMaddesi(
    'Tebligatlarım',
    'UETS\'den çekilen her tebligat, belgeleri (tebligat + üst yazı), '
        'bağlı olduğu dosya ve son günüyle birlikte burada durur. Dosya '
        'bulunamadıysa "Dosyaya bağla" ile seçin; belge dosyanın Belgeler '
        'sekmesine de eklenir.',
    ['tebligatlarım', 'tebligat klasörü', 'üst yazı', 'tebligat pdf'],
    hedef: 'tebligatlarim',
    hedefEtiketi: 'Tebligatlarım\'ı aç',
  ),
  KilavuzMaddesi(
    'Müvekkil görüşme kaydı',
    'Ana sayfadaki + düğmesinden "Müvekkil görüşmesi"ni seçin ya da '
        'müvekkilin kişi sayfasından "Görüşme kaydı ekle"ye basın. Hazır '
        'sorular gelir; siz cevapları yazarsınız. Sonra görüşmeyi açınca '
        'soru ve cevaplar numaralı ve okunaklı görünür, metni kopyalayabilirsiniz. '
        'Soruları "Soru şablonları"ndan değiştirebilir, farklı konular için '
        'yeni şablonlar açabilirsiniz.',
    ['görüşme', 'müvekkil görüşme', 'soru', 'şablon', 'mülakat', 'cevap'],
    hedef: 'gorusmeler',
    hedefEtiketi: 'Görüşmelere git',
  ),
  KilavuzMaddesi(
    'Danışmanlık ve sözleşme işleri',
    'Esas numarası ve mahkemesi olmayan işler için ana sayfadaki + '
        'düğmesinden "Danışmanlık / sözleşme işi"ni seçin ya da yeni dosyada '
        'türü "Danışmanlık" veya "Sözleşme hazırlama" yapın. Esas no ve '
        'mahkeme boş kalabilir; işin konusunu yazmanız yeterli.',
    ['danışmanlık', 'sözleşme', 'esas no yok', 'mahkemesiz', 'hukuki görüş'],
    hedef: 'dosyalar',
    hedefEtiketi: 'Dosyalara git',
  ),
  KilavuzMaddesi(
    'E-posta ve SMS\'ten otomatik tebligat yakalama',
    'Ayarlar → UETS bölümünden Gmail\'i bağlayın ve/veya SMS takibini açın. '
        'UETS\'den "adınıza tebligat ulaştı" bildirimi geldiğinde uygulama '
        'kendiliğinden "UETS tebligatı geldi" kaydı açar ve tebliğ tarihini '
        'hesaplar. Aynı tebligat hem e-posta hem SMS ile gelirse tek kayıt '
        'olur. Hatalı kayıtları "Otomatik yakalanan tebligatlar" ekranından '
        'silebilirsiniz. Kontrol uygulama açıkken birkaç dakikada bir yapılır.',
    [
      'e-posta',
      'eposta',
      'mail',
      'gmail',
      'sms',
      'mesaj',
      'otomatik',
      'yakala',
    ],
    hedef: 'otomatik',
    hedefEtiketi: 'Yakalanan tebligatlar',
  ),
  KilavuzMaddesi(
    'UYAP\'tan dosya ve duruşma çekme',
    'Dosyalar ekranındaki banka simgesine basın. UYAP Avukat Portalı\'na '
        'e-imza veya mobil imza ile girip "Dosyaları çek"e basın: bütün '
        'dosyalarınızı kaydedebilir, evraklarıyla birlikte çekebilir ya da '
        'yalnız UYAP\'ta açtığınız dosyanın evraklarını indirebilirsiniz. '
        'Sonunda alınamayan bir şey varsa listesi gösterilir.',
    ['uyap', 'portal', 'dosya çek', 'duruşma çek', 'e-imza', 'aktar'],
    hedef: 'uyap',
    hedefEtiketi: 'UYAP\'ı aç',
  ),
  KilavuzMaddesi(
    'Belge (PDF) yükleme',
    'Dosyanın Belgeler sekmesinde "Belge yükle" ile dilekçe, ara karar, '
        'bilirkişi raporu gibi belgeleri ekleyin. Türüne göre gruplanır; '
        'açabilir veya indirebilirsiniz.',
    ['belge', 'pdf', 'yükle', 'dilekçe', 'rapor', 'indir', 'dosya ekle'],
  ),
  KilavuzMaddesi(
    'Masraf, avans ve ücret takibi',
    'Dosyanın "Masraf / Ücret" sekmesinde harç, avans ve diğer masrafları '
        'makbuzuyla ekleyin. Ücret anlaşması ve taksitleri girerseniz kalan '
        'alacak ve vade tarihleri hesaplanır; müvekkilden istenecek toplam '
        'otomatik çıkar.',
    [
      'masraf',
      'harç',
      'avans',
      'ücret',
      'taksit',
      'vekalet',
      'para',
      'makbuz',
      'tahsilat',
      'alacak',
    ],
  ),
  KilavuzMaddesi(
    'Bildirimler ve hatırlatmalar',
    'Ayarlar → Bildirimler → "Bildirim zamanları"ndan süre bildiriminin '
        'kaç gün önce başlayacağını ve saatini, duruşma ve taksit '
        'hatırlatmalarını ayarlayın. Bildirime dokununca ilgili iş açılır.',
    ['bildirim', 'hatırlat', 'alarm', 'uyarı', 'saat', 'gün önce'],
    hedef: 'bildirim',
    hedefEtiketi: 'Bildirim zamanları',
  ),
  KilavuzMaddesi(
    'Telefon ve bilgisayar eşitlemesi (Google Drive)',
    'Ayarlar → Eşitleme → "Bağlan" ile her iki cihazda da Google hesabınızı '
        'bağlayın. Veriler Drive\'ınızda yalnızca bu uygulamanın görebildiği '
        'gizli bir klasörde tutulur; değişiklikler birkaç saniye içinde '
        'gönderilir, diğer cihaz birkaç dakika içinde alır.',
    [
      'eşitle',
      'senkron',
      'drive',
      'google',
      'telefon',
      'bilgisayar',
      'pc',
      'aktar',
    ],
    hedef: 'ayarlar',
    hedefEtiketi: 'Ayarlara git',
  ),
  KilavuzMaddesi(
    'Yedekler ve geri yükleme',
    'Uygulama her gün ilk açılışta ve her güncellemeden önce verilerinizi '
        'otomatik yedekler. Ayarlar → Yedek → "Otomatik yedekler"den eski bir '
        'hâle dönebilirsiniz. İsterseniz yedeği dosyaya da kaydedebilirsiniz.',
    ['yedek', 'geri yükle', 'kayıp', 'silindi', 'eski', 'kurtar'],
    hedef: 'yedekler',
    hedefEtiketi: 'Otomatik yedekler',
  ),
  KilavuzMaddesi(
    'Güncelleme',
    'Uygulama her açılışta yeni sürüm olup olmadığına bakar. "Güncelle" '
        'derseniz kendini günceller; "Bu sürümü atla" ile sorunlu bir sürümü '
        'atlayabilirsiniz. Verileriniz güncellemeden etkilenmez.',
    ['güncelle', 'sürüm', 'versiyon', 'yeni sürüm', 'kur'],
  ),
  KilavuzMaddesi(
    'Parmak izi ile kilit',
    'Ayarlar → Güvenlik bölümünden "Parmak izi ile kilit"i açın. Uygulama '
        'açılışta ve belirlediğiniz süre arka planda kaldıktan sonra parmak '
        'izi (bilgisayarda Windows Hello) ister. Parmak izi yoksa cihazın '
        'kendi PIN\'i kullanılabilir.',
    ['kilit', 'parmak', 'şifre', 'güvenlik', 'hello', 'yüz', 'pin'],
    hedef: 'ayarlar',
    hedefEtiketi: 'Ayarlara git',
  ),
  KilavuzMaddesi(
    'Görünüm: yazı boyutu, açılış ekranı',
    'Ayarlar → Görünüm bölümünden yazı boyutunu, uygulamanın hangi ekranla '
        'açılacağını, ana sayfadaki yaklaşan süre aralığını ve animasyonları '
        'ayarlayabilirsiniz.',
    ['yazı', 'boyut', 'büyük', 'küçük', 'görünüm', 'animasyon', 'açılış'],
    hedef: 'ayarlar',
    hedefEtiketi: 'Ayarlara git',
  ),
  KilavuzMaddesi(
    'Kişiler',
    'Müvekkil, karşı taraf, karşı vekil, bilirkişi gibi kişileri Kişiler '
        'ekranından ekleyin; dosyalara bağlayın. Kişiye dokununca telefon ve '
        'e-postasına tek tıkla ulaşırsınız, müvekkilin tüm dosyaları ve '
        'alacağı görünür.',
    ['kişi', 'müvekkil', 'karşı taraf', 'telefon', 'rehber', 'bilirkişi'],
  ),
  KilavuzMaddesi(
    'Takvim',
    'Takvim sekmesi duruşmaları ve süre son günlerini ay görünümünde '
        'renkli gösterir. Bir güne dokununca o günün listesi açılır.',
    ['takvim', 'ajanda', 'ay', 'gün', 'program'],
  ),
  KilavuzMaddesi(
    'Ana ekran widget\'ı (Android)',
    'Telefonun ana ekranında boş bir yere uzun basın, "Widget\'lar"ı seçin '
        've listeden Avukat Ajanda\'yı sürükleyip bırakın. Widget önümüzdeki '
        '7 günün duruşmalarını ve son günü yaklaşan süreleri gösterir; '
        'dokununca uygulama açılır. Uygulamada değişiklik yaptıkça güncellenir.',
    ['widget', 'ana ekran', 'masaüstü', 'kısayol', 'ekran'],
  ),
  KilavuzMaddesi(
    'Yapay zekâ asistanı',
    'Yapay zekâ bölümü henüz kullanıma kapalıdır. İleride ücretsiz yapay '
        'zekâ modelleriyle birlikte eklenecek.',
    ['yapay zeka', 'yapay zekâ', 'ai', 'chatgpt', 'asistan', 'llm'],
    hedef: 'yapayzeka',
    hedefEtiketi: 'Yapay zekâ bölümü',
  ),
];

String _sade(String s) => s
    .replaceAll('İ', 'i')
    .replaceAll('I', 'ı')
    .toLowerCase()
    .replaceAll('â', 'a')
    .replaceAll(RegExp(r"[^a-zçğıöşü0-9\- ]"), ' ');

/// Soruya en uygun kılavuz maddelerini (en iyi önce) döndürür.
List<KilavuzMaddesi> kilavuzAra(String soru, {int adet = 3}) {
  final s = _sade(soru);
  final kelimeler = s
      .split(RegExp(r'\s+'))
      .where((k) => k.length >= 3)
      .toList();
  if (kelimeler.isEmpty) return const [];
  final puanlar = <(KilavuzMaddesi, int)>[];
  for (final m in kilavuz) {
    var puan = 0;
    for (final a in m.anahtarlar.map(_sade)) {
      if (s.contains(a)) {
        puan += a.contains(' ') ? 6 : 4;
      } else if (kelimeler.any(
        (k) =>
            k.length >= 4 &&
            (a.startsWith(k.substring(0, 4)) || k.startsWith(a)),
      )) {
        puan += 2;
      }
    }
    final b = _sade(m.baslik);
    for (final k in kelimeler) {
      if (b.contains(k)) puan += 2;
    }
    if (puan > 0) puanlar.add((m, puan));
  }
  puanlar.sort((a, b) => b.$2.compareTo(a.$2));
  return puanlar.take(adet).map((e) => e.$1).toList();
}
