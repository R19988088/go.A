# MyGo 云音乐 · Flutter（Android）

这是原有 Compose 版 MyGo 云音乐的完整 Flutter 重写。包名、签名、版本号与旧版一致，可直接覆盖安装，并继承旧版的登录状态、资料库缓存、音质设置与音频缓存。

- 包名：`dev.mygo.cloudmusic`
- 版本：`0.1.0-mobile` / versionCode `1`
- 渲染：Impeller（Manifest 已写死 `EnableImpeller=true`）
- 玻璃：顶栏渐变模糊与浮条折射均为 `BackdropFilter` + 自写 GLSL，没有截图、定时快照或 `ImageFilter.blur` 兜底
- 播放：原生 ExoPlayer ×2（在线/本地）+ 自写 ALAC 解码，256 MB 流缓存
- 游戏模式：右上菜单里的开关，打开后浮条右侧多一个同款液态玻璃手柄按钮；点进去是自由场下落音游（两档：专家 / 资深玩家，按档记最高分，背景用封面主题色）。谱面直接采用 OPUS（github.com/ZHFred/opusgame）的生成器：Kotlin 端把 PCM 重采样到 22.05 kHz，做 1024 点 STFT（512 hop、Hann），取旋律带 300–5000 Hz 的谱通量找击打点（阈值 `mean + k·std`，k 先按 1.15，稀疏时再按 0.55 补一趟），按强度取前 `max(30, 5·秒数)` 个，再用五次谐波打分（带次谐波惩罚）定音高；长按靠旋律带能量判断 sustain，滑键来自快速音阶跑动，x 由 `0.5·音高排名 + 0.5·亮度排名` 落在 0.07–0.93。资深档 = 专家谱原样保留 + 按原算法补音：候选只取八分音符网格上的旋律弱击打与全带宽重音，音高用该时刻的音频或最近的专家音符，x 按专家音符的音高插值，避让长按区间并按 0.06 s / 0.13 x 错位。判定窗为 OPUS 的 50/100/150 ms 双侧对称；命中音由 SoundPool 播放 60 ms 合成敲击；长按按住后音符在判定线上被抽干，不会垂到线以下。歌词与 BPM 网格只在解码失败时兜底

## 目录

```
lib/
  app.dart                 登录门禁、三级栈、浮条、播放器页、返回
  data/                    Weapi、接口、Store、Session、缓存、原生通道
  features/                login / home / collection / song / player
  game/                    谱面生成、判定与分数、游戏页
  widgets/                 capsule、top_blur、glass_lens、game_orb、cover、glyph、nav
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

- `dart analyze lib test integration_test`：只剩 `cover_skin.dart` 里一条早已存在的重复 import 警告
- `flutter test`：61 个单元/Widget 测试全部通过
- debug / release APK：本机构建、包名、versionCode、签名、Impeller、覆盖签名一致性均已核对
- 真机（小米 14 Ultra，120 Hz）：游戏模式已装机验收——专家 / 资深玩家两档可切，资深档在同一首歌上 1036 → 1584 个音符，命中音可闻，长按停在判定线上
