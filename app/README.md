# zeekr_dash — 极氪看板 Flutter App

这是 ZeekrDash v3 的 Flutter 客户端（界面 / 状态 / 平台接线）。设计 token、组件与页面均在 `lib/`，测试在 `test/`。仓库级安装、构建、密钥与 CI 说明见[根 README](../README.md)。

```powershell
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter run -d chrome          # 无密钥时使用演示数据
```

真车构建需先在仓库根生成 `dart_defines.local.json`（`python scripts/make_dart_defines.py`），再在本目录用 `--dart-define-from-file=..\dart_defines.local.json`；密钥不写进源码或提交。当前目录是单一界面真源，不要从历史 v2 Swift / HTML 分支反向覆盖。
