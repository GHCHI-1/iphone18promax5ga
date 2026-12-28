# Changelog

所有重要变更均记录于此。版本号遵循 `<CFBundleShortVersionString> (build <CFBundleVersion>)`。

## [1.4.1] (build 15) - 2026-12-28

针对 `v1.4.0` 发布后的用户反馈做的精准修复与诊断增强。

### 修复
- **恢复「独立 5G 语音（VoNR）」开关**：四家运营商 Overlay 底稿及广电/移动/联通/电信安装逻辑统一显式写入 `ShowVoNRSwitch = YES`、`SupportsVoNR = YES`；卡片副行同步提示 `VoNR已开` / `VoNR隐藏`（方便电信/联通通话异常用户手动关闭 VoNR 测试回退 VoLTE）。
- **覆盖 iOS `27.3.1` 的 `74.0` Overlay 文件**：`installOtherCarrierForSlot:` 必写清单由 `73.0 / 74.0.2` 扩展为 **`73.0 / 74.0 / 74.0.2`**；手动 PLMN 软链若原指 `74.0.plist` 则保留 `74.0` 后缀。
- **补全 `0555 + uchg` 防回写锁真实日志**：`SA_ApplyDirMode` 保存真实的 `chflags` `errno`（`e1`），不再被随后的 `SA_Lstat` 覆盖；移动/联通/电信与广电安装完成时均在 `engine_log.txt` 打印每个目录的 `mode`、`uchg` 状态与警告原因（仅在 `ok`/`writeOK` 时执行加锁）。
- **完善问题指南**：新增第 7 条「双卡 DSDS 通话无服务 / 30 秒无服务 / 提示无法上网 / 允许切换蜂窝数据与 VoNR 回退排查」。
- **门禁升级**：`scripts/verify_repo.py` 新增 `ShowVoNRSwitch` / `SupportsVoNR` 与 `74.0` 覆盖断言。
- **体验补全（保持 `1.4.1 build 15`）**：
  - 新增简洁蓝白 `5GA` 桌面图标（`AppIcon60x60@2x.png` 120×120、`AppIcon60x60@3x.png` 180×180，无透明通道 RGB PNG，配置 `CFBundleIcons`）。
  - `Info.plist` 补齐 `CFBundleLocalizations = ["zh_CN"]`，统一系统弹窗/分享/文件选择器中文按钮。
  - 「日志」页右上角新增 `.txt` 分享按钮，方便用户无数据线直接导出当前日志或深度体检报告。
  - 清理 `StandaloneEngine.m` `SA_PermDiag` 中未使用的 `fgid` 变量（自家源码零编译警告）。

## [1.4.0] (build 14) - 2026-12-27

基于稳定基线 `v1.3.3` 重新梳理与修复；此前 `v1.3.4～v1.3.9` 因稳定性与目录解锁回退问题已全部弃用。

### 新增
- **全新「安全备份与恢复」模块**：统一管理 `Documents/SafeBackups`（`safe_manual_v1`）与 `Documents/CBN5GA_Standalone_v6`（`original_baseline`、`install_*`、`pre_restore_*`）；支持创建备注快照、SHA-256 完整性校验、恢复前自动创建 `pre_restore_*` 安全点、单文件 `.cbnbackup.json` 导出与导入（32 MB 限额、单段文件名与 `dirs`/`links`/`overlays`/`extra_files` 越界拦截），兼容旧版 `dirs: {}` 手动备份并保护 `original_baseline` 不可删除。
- **双收款码赞赏切换**：新增 `Resources/donate_wechat.jpg`，主页赞赏卡与 `DonateViewController` 支持「支付宝 / 微信」切换并保存当前收款码。
- **Linux 云端自动构建与静态门禁**：新增 `.github/workflows/build-ipa.yml`、`scripts/build_ipa_linux.sh`、`stub_include/xpc/xpc.h`、`scripts/verify_repo.py` 及项目记忆文档（`AGENTS.md`、`docs/`、`CHANGELOG.md`）。

### 修复
- **四家运营商统一显式开启「独立 5G（SA）」开关**：覆盖移动 / 联通 / 电信 / 广电的 `73.0` 与 `74.0.2` Overlay（`Show5GStandaloneSwitch = YES`、`Enable5GStandaloneByDefault = YES`），保留 `NRCA`（5GA）标识；状态检测拆分 `sa_switch_on` / `sa_default_on` / `nrca_on` 并在卡片副行明确提示。
- **广电底稿缺失参数**：由官方 `CBN_cn.ipcc` 深度合并重建 `Resources/cbn_official_base.plist`，补齐缺失的 42 个 `IMSConfig` 子键；`cbn_73_fallback.plist` 补齐 `NRCA`。
- **中国移动非 `46000` 号段通话问题**：移除 `cmcc_official_742_clean.plist` 与自动模式中硬编码的 `IMSConfig.SIM.CarrierDomain`（`mnc000`），完全对齐官方 `CMCC_cn.ipcc`；PLMN 菜单补齐 `46004`。
- **双卡同运营商漏写共享 Overlay 与 `/var/mobile` 路径前缀误判**：`installOtherCarrierForSlot:` 不再通过 `otherRefs` 跳过同运营商共享的 `73.0`/`74.0.2`；全局引入 `SA_NormalizePrivateVar` 统一归一化 `/private/var/`。
- **UI 与安全细节**：统一 `安全备份与恢复` 与 `问题指南` 卡片节奏与内边距；去掉赞赏保存按钮硬编码 `250pt` 宽度；扩大 `更改` 热区；精简弹窗/菜单/日志页文案；备份页忙碌期间禁用侧滑返回；修复后台块直接解引用 `ws->_eng` 隐患。
- **CI 编译修复**：`build-ipa.yml` 改用 `ld64.lld-17 --version`；`stub_include/xpc/xpc.h` 补齐单一 `typedef const void *xpc_type_t;`；`build_ipa_linux.sh` 断言清单补入 `donate_wechat.jpg`。

## [1.3.4 ～ 1.3.9]（已弃用）
- 因引入过多异常（含手动关闭目录锁导致系统将广电软链改写至 `74.0.2.plist` 隐藏独立 5G 开关等）已全部弃用并停止提供。

## [1.3.3] (build 13) - 2026-12-27
- 移除联通自动模式硬编码 `mnc001`（修复 `46009` 等号码无法通话）。
- 新增手动「PLMN 归属域」选择器，联动对齐 `CarrierDomain`、`SupportedSIMs` 与 Overlay 软链。
- 修复「问题指南」整卡可点击区域。

## [1.3.2] (build 12) - 2026-12-27
- 修复部分设备因原生 Overlay 文件属主为 `root` 导致的 `EACCES (errno 13)`：新增同目录临时文件 + `rename` 原子替换兜底与权限诊断输出。

## [1.3.1] (build 11)
- 初始开源版本（GPL-3.0-or-later）：支持四家运营商官方纯净底稿与 PRI 对齐。
