# Flutter Mobile Client (`pogoda`)

Android/Linux Flutter client displaying 3-day interactive hourly meteograms (`fl_chart`), GPS location + reverse geocoding (`geolocator` + Nominatim/Open-Meteo), and Polish weather summaries.

## Running Locally

From `mobile/`:

```bash
flutter create . --project-name pogoda
flutter pub get
flutter run --dart-define=WEATHER_API_URL=http://<YOUR_OCI_HOST>:8000/weather
```

> Note: `flutter create .` generates the platform `android/` and `linux/` runner directories without overwriting `lib/main.dart` or `pubspec.yaml`.
> On Android, ensure `android/app/src/main/AndroidManifest.xml` includes:
> - `<uses-permission android:name="android.permission.INTERNET" />`
> - `<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />`
> - `<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />`
> - `android:usesCleartextTraffic="true"` (only when testing plain HTTP before TLS/HTTPS is configured on Nginx).

## Building Release APK

```bash
flutter build apk --release --dart-define=WEATHER_API_URL=https://<YOUR_DOMAIN>/weather
```
