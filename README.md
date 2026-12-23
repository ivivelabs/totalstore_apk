# KenaBecha merchant app

Flutter app for KenaBecha store owners and staff. App ID on every platform: `com.kenabecha.store`.

## Run

```
flutter run                                                                      # live server
flutter run --dart-define=API_URL=http://192.168.3.179:8000/api/v1/mobile        # local server (debug/profile only)
```

## Release for Google Play

1. Create the upload key once and keep a backup outside this repository. Losing it means asking Google for a reset.

   ```
   keytool -genkey -v -keystore ~/kenabecha-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. Create `android/key.properties` (ignored by git):

   ```
   storeFile=/absolute/path/to/kenabecha-upload.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```

   Without this file the release build is signed with the debug key, which Google Play refuses.

3. In the Firebase console add an Android app with package name `com.kenabecha.store` and save its
   `google-services.json` in `android/app/`. Until then the build prints a warning and push notifications are off.

4. Raise `version` in `pubspec.yaml` (and `appVersion` in `lib/screens/more.dart`; a test compares them), then:

   ```
   flutter test && flutter build appbundle
   ```

5. On the server set `MERCHANT_APP_ANDROID_PACKAGE=com.kenabecha.store`, so invite links open this app.
