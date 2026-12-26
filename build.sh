set -e
flutter create --platforms android --org com.hub --project-name game_hub .
mkdir -p lib
cp main.dart lib/main.dart
cp MainActivity.kt android/app/src/main/kotlin/com/hub/game_hub/MainActivity.kt
sed -i 's|<application|<uses-permission android:name="android.permission.INTERNET"/>\n    <queries><intent><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent></queries>\n    <application|' android/app/src/main/AndroidManifest.xml
flutter pub get
flutter build apk --release
