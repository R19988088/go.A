# MyGo 云音乐 · Flutter（Android）

这是原有 Compose 版 MyGo 云音乐的完整 Flutter 重写。包名、签名、版本号与旧版一致，可直接覆盖安装，并继承旧版的登录状态、资料库缓存、音质设置与音频缓存。

- 包名：`dev.mygo.cloudmusic`
- 版本：`0.1.0-mobile` / versionCode `1`
- 渲染：Impeller（Manifest 已写死 `EnableImpeller=true`）
- 玻璃：顶栏渐变模糊与浮条折射均为 `BackdropFilter` + 自写 GLSL，没有截图、定时快照或 `ImageFilter.blur` 兜底
- 播放：原生 ExoPlayer ×2（在线/本地）+ 自写 ALAC 解码，256 MB 流缓存

## 目录

```
lib/
  app.dart                 登录门禁、三级栈、浮条、播放器页、返回
  data/                    Weapi、接口、Store、Session、缓存、原生通道
  features/                login / home / collection / song / player
  widgets/                 capsule、top_blur、glass、cover、glyph、nav
  theme/tokens.dart
android/app/src/main/       MainActivity、AudioBridge、Audio.kt、Alac.kt
shaders/                   progressive_blur.frag、glass_refraction.frag
test/                      单元 + Widget 测试
integration_test/          设备端启动冒烟（必须真机/模拟器 + Impeller）
docs/                      构建说明、设备验收清单、帧报告目录
```

## 构建

见 [`docs/构建与运行.md`](docs/构建与运行.md)。本机中文工程路径会让 `impellerc` 崩溃，必须按文档用 `subst M:` 映射后再构建，不能直接在中文路径下执行 `flutter build`。

## 验证现状

- `dart analyze lib test integration_test`：无问题
- `flutter test`：21 个单元/Widget 测试全部通过
- debug / release APK：本机构建、包名、versionCode、签名、Impeller、覆盖签名一致性均已核对
- 真机项目（120 Hz、冷启动、玻璃观感、ALAC、覆盖安装继承）本机无 Android 设备，尚未执行；逐项步骤与记录表见 [`docs/设备验证清单.md`](docs/设备验证清单.md)
