# SwipeClean Expo (alternatif)

Bu klasör, mevcut SwiftUI uygulamasını koruyan ayrı bir Expo / React Native denemesidir. Ekran görüntüsü ayıklama akışı iPhone 13 mini'de Expo Go ile QR kod üzerinden denenebilir.

## Windows bilgisayarda çalıştırma

1. Telefona mağazadan **Expo Go**'yu yükle.
2. Bilgisayar ve telefon aynı Wi-Fi ağına bağlı olsun.
3. Bu klasörde terminal açıp `npm install` çalıştır.
4. `npx expo start` çalıştır. iPhone kamerasıyla veya Android'de Expo Go içindeki QR tarayıcıyla terminaldeki kodu okut.

Fiziksel iPhone'da Expo SDK 57, Expo CLI ve Expo Go'nun aynı Expo hesabında oturum açmış olmasını ister. Bilgisayarda `npx expo login` çalıştır, Expo Go'da profil simgesinden aynı hesapla giriş yap ve hata ekranındaki **Try Again** düğmesine bas. Hesabın yoksa ücretsiz hesap açabilirsin.

Telefon aynı Wi-Fi ağına bağlı olduğu halde bağlanamazsa tunnel modunu kullanabilirsin. Bunun için bir kez `npm install --global @expo/ngrok` kurup `npx expo start --tunnel` çalıştır.

## Android'de deneme

Expo Go Android'de de aynı QR kodla çalışır. Android'de ekran görüntüleri `Screenshots` albümünden alınır; albüm cihazın Galeri uygulamasında oluşturulmuş olmalı. iOS'ta sistemin screenshot filtresi kullanılır. Android'in fotoğraf silme onayı cihaz sürümüne göre sistem penceresiyle gösterilir.

Telefon olmadan Windows'ta Android Studio sanal cihazı kurup `npx expo start` sonrasında terminalde `a` tuşuyla açabilirsin.

Expo Go'dan bağımsız kurulum dosyası üretmek için `npx eas-cli login`, `npx eas-cli build:configure` ve `npx eas-cli build -p android --profile preview` çalıştır. EAS sana telefona indirip kurabileceğin bir APK verir. Google Play'e gönderilecek sürüm için `production` profilindeki AAB kullanılır.

## Kapsam ve notlar

- Fotoğraflar yalnızca cihazın medya kütüphanesinden okunur; uygulama fotoğraf verisi için ağ çağrısı yapmaz.
- Sağ kaydır / Sakla ve sol kaydır / Sil kararları vardır. Silme kartı anında silmez; gözden geçirme ekranından sonra işletim sistemi onayı gerekir.
- Saklanan ekran görüntüsü AsyncStorage'da kalıcı olarak kaydedilir. Son 20 karar geri alınabilir.
- Türkçe ve İngilizce arayüz arasında başlıktaki düğmeyle geçiş yapılır.
- iOS'ta Expo Media Library'nin `screenshot` filtresi kullanılır; Android'de `Screenshots` albümü taranır.
- Expo Media Library API dosya boyutunu sunmadığı için bu alternatif sürüm kazanılan MB değerini göstermiyor. SwiftUI sürümündeki boyut özelliği korunmuştur.
- Expo Go iOS'ta uygulama kodunu QR ile yükler; bu, App Store/TestFlight imzalı uygulama paketi değildir.

Bu alternatif, Expo Go ile fiziksel cihazda denenmek üzere SDK 57 yapılandırması kullanır. Expo Go ve SDK sürümleri eşleşmelidir.

