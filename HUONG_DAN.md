# Squat Coach – Hướng dẫn chạy

## 1. Tạo project Flutter

```bash
flutter create squat_coach
cd squat_coach
```

Chép 5 file `main.dart`, `exercise.dart`, `squat_analyzer.dart`, `pushup_analyzer.dart`, `pose_painter.dart` vào thư mục `lib/` (thay file `main.dart` cũ).

## 2. Thêm thư viện

```bash
flutter pub add camera google_mlkit_pose_detection flutter_tts
```

## 3. Cấu hình Android

Mở `android/app/build.gradle` (hoặc `build.gradle.kts`), trong `defaultConfig` đặt:

```
minSdkVersion 21
```

Mở `android/app/src/main/AndroidManifest.xml`, thêm dòng này phía trên thẻ `<application>`:

```xml
<uses-permission android:name="android.permission.CAMERA" />
```

## 4. Cấu hình iOS

Mở `ios/Runner/Info.plist`, thêm vào trong `<dict>`:

```xml
<key>NSCameraUsageDescription</key>
<string>App cần camera để kiểm tra tư thế tập squat của bạn</string>
```

Mở `ios/Podfile`, sửa dòng đầu thành:

```
platform :ios, '15.5'
```

## 5. Chạy app

Cắm điện thoại thật vào máy tính (máy ảo không có camera tốt) rồi chạy:

```bash
flutter run
```

## Cách tập để app nhận diện tốt

**Squat:** dựng điện thoại đứng, cao ngang hông, cách người 2–3 mét. Đứng **nghiêng sang một bên** để app thấy rõ góc gối và độ nghiêng lưng.

**Chống đẩy:** đặt điện thoại sát sàn, **ngang người bạn** (nhìn từ bên hông, giống hình mẫu), cách 1,5–2 mét. Cả người từ tay đến chân phải nằm trong khung hình.

Phòng cần đủ sáng. Bấm mũi tên trái/phải để đổi bài tập, bấm nút ✓ để kết thúc và xem kết quả.

## Chỉnh ngưỡng

Ngưỡng của squat nằm ở đầu file `squat_analyzer.dart`:

| Ngưỡng | Mặc định | Ý nghĩa |
|---|---|---|
| `depthAngle` | 95° | Góc gối nhỏ hơn mức này mới tính là đủ sâu |
| `maxTorsoLean` | 45° | Thân nghiêng quá mức này bị báo đổ người |
| `standingAngle` | 160° | Góc gối lớn hơn mức này tính là đã đứng thẳng |

Ngưỡng của chống đẩy nằm ở đầu file `pushup_analyzer.dart`:

| Ngưỡng | Mặc định | Ý nghĩa |
|---|---|---|
| `depthAngle` | 90° | Góc khuỷu tay nhỏ hơn mức này mới tính là xuống đủ sâu |
| `minBodyLine` | 160° | Góc vai–hông–cổ chân nhỏ hơn mức này bị báo võng hông hoặc nhô mông |
| `upAngle` | 155° | Góc khuỷu lớn hơn mức này tính là đã đẩy lên hết |

Số rep mục tiêu (ví dụ 20) đổi ở dòng `int get target => 20;` trong từng file.
