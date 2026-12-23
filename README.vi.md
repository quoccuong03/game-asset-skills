# Skill làm asset game cho AI viết code

[English](README.md)

Hai skill mình dùng với Claude Code để làm và phát hành game Unity nhỏ.

- **`blender-quality-gate`**: đo file GLB/FBX bằng code trong Blender, render ảnh kiểm tra, rồi để một agent khác chấm. Agent dựng model không được tự chấm mình.
- **`unity-mobile-release`**: build iOS/Android bằng dòng lệnh, mở app thật trên máy ảo để chắc nó không văng, rồi mới đưa lên TestFlight.

## Cài đặt

```bash
npx skills add quoccuong03/game-asset-skills
```

Sau đó chạy `scripts/fetch_upstream.sh` trong thư mục `blender-quality-gate` vừa cài, để tải các script gốc và [Asset Checker](https://github.com/quoccuong03/asset-checker) ở đúng một commit cố định. Asset Checker cần Node.js 22 trở lên; không có thì bước đó được bỏ qua.

Cách cài tay, giới hạn và ghi công tác giả gốc: xem [README.md](README.md).
