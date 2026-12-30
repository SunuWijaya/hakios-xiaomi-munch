# POCO F4 / Redmi K40S（`munch`）上的 iOS 16

[English](README.md) · 中文 · [Українська](README.uk.md)

> **欢迎反馈问题与提交修复。** 如果遇到故障、有疑问或知道如何修复，请提交
> [issue](https://github.com/Akhdaa/hakios-munch/issues)。反馈启动或硬件问题时，请附上你的机型、内存容量、地区版本、Android/固件版本以及 `reserved-memory` 列表——请务必删除序列号、IMEI、Wi-Fi 名称/密码、`identity.json` 以及蓝牙/MAC 地址。

在 **Xiaomi POCO F4 / Redmi K40S**（`munch`，高通骁龙 870 / **SM8250-AC**、Adreno 650、UFS）上运行原版 iOS 16.5（`20F66`）用户空间，底层基于 Apple 开源的 Darwin 内核（XNU `xnu-8796.121.2`）以及本项目自研的引导加载器与驱动程序。

**默认不刷写任何分区（内存启动 / RAM 启动）。** 引导加载器通过电脑端 `fastboot boot` 加载到内存，iOS 在内存中运行一次会话，重启后手机回到 Android，原有数据完全不受影响；工具包中的 `start.bat` 默认即采用此方式。系统镜像与可选的持久化 iOS 数据（`HFS+`）也可以存放在 Android DSU 镜像中（由 Android 保存在 `/data/gsi/dsu` 内的文件，无需重新分区）。

**可选：无电脑双启动（实验性，尚未在 POCO F4 实机验证）：** 已移植自 `hakios-alioth` 的 `boot_a` 免电脑双启动方案（`LOADER_BOOTPART=1`，见 [docs/munch/dualboot.md](docs/munch/dualboot.md)）。**尚未在 POCO F4 真机上测试**；默认启动方式仍严格保持仅内存运行。

iOS 将设备识别为 iPhone X（`iPhone10,3`）。**最新发布版本：[munch kit 1.6](https://github.com/Akhdaa/hakios-munch/releases/tag/kit-v1.6)**。

## 当前可用功能

“可用”表示已在真机的内存启动或 DSU 启动中实际运行验证，而不仅仅是通过编译。各模块详情与实测数据见
[docs/munch/status.md](docs/munch/status.md) 与 [devices/munch/README.md](devices/munch/README.md)。设备文档见
[docs/munch/](docs/munch/README.md)。全部启动参数说明见 [docs/boot-args.md](docs/boot-args.md)。

| 模块 | 状态 | 说明 |
|---|---|---|
| 启动 | 可用 | `fastboot boot` 引导后将系统镜像上传至内存（约 100 秒），或通过 Android DSU 秒速加载（`start.bat` 菜单 2） |
| 显示 | 可用 | 工具包默认 120 Hz（`PANEL_HZ=60` 可切至 60 Hz）；支持亮度调节、自动亮度与夜览。与 `hakios-alioth` 一样，亮度滑块不会随自动亮度联动 |
| 辅助功能 | 可用 | 辅助触控、控制中心、粗体文本、夜览、自动亮度与轻点唤醒（默认开启；设置 > 辅助功能 > 触控） |
| 输入 | 可用 | 10 指触控（默认启用 `touch_skip_zero=1` 以过滤 FocalTech 更换屏的零坐标上报，`touch_skip_zero=0` 可关闭）、电源键与音量键 |
| CPU | 可用 | 默认 `cpus=7`（`settings.txt` 中提供 `#cpus=8` 可选预设）；主频随负载动态调节（可选 `cpufreq_hwtop=1`） |
| GPU | 可用 | Adreno 650 经 Mesa（freedreno）驱动：OpenGL ES 1/2/3、GLKit、SceneKit、SpriteKit、Core Image。System Check 的 GPU 测试 83/83 全部通过。默认开启 `gpu_umem=1`，将大型客户端缓冲区放入任务内存并提供 3.5 GB GPU 虚拟地址空间（`SPACE_TABLES=1800`），另支持 `fb_applayer=0` GPU 图层混合与可选 `gpu_ledger` / 内存回收 |
| Metal | 可用 | 已安装应用中可用（`metal=1`），默认启用 `metal_fd_sync_prog=1`、`metal_split_zs=1`（独立深度/模板附件）、AIR 1.8 bitcode、`HakiosMetalCA` IOSurface 同步、`vm_map` 写时复制保护与 `vtfix`。在 `settings.txt` 中加入 `metal_plugin=1` 可通过 System Check 的 Metal 测试。桌面合成默认仍使用 OpenGL ES（可选 `fb_compose=1`） |
| Wi-Fi | 可用 | QCA6390；支持开机自动连接预设网络（`wifi_file=1`）或在“设置 > 无线局域网”手动连接；可在 `settings.txt` 配置 `wifi_rssi_bounds=1`、`munch_wifi_autojoin=1`、`wifi_mimo=1` 与 `wifi_ht_ampdu=3` |
| 蓝牙 | 可用 | 支持蓝牙耳机与音箱配对播放（工具包从你的 IPSW 提取 iOS 音频插件）。`bt_hid=1` 可通过 `libhakios.bthid.dylib` 使用蓝牙键盘与鼠标（开启辅助触控即可显示指针）。BD_ADDR 校验失败时会基于序列号哈希回退，不读取 `/mnt/vendor/persist`。其他设备将其识别为 “iPhone” |
| 扬声器与麦克风 | 可用 | 双扬声器发声（`settings.txt` 可选 `amp_lead_ms=40` 用于唤醒 TFA9874）；语音备忘录可正常录音 |
| 相机 | 可用 | 系统相机支持后置主摄与前置镜头；超广角尚未启用。放大器可打开（默认开启 `cam_noprimary=1`、`cam_bigout=1`，实时取景仍在完善） |
| 手电筒 | 可用 | 可在控制中心开关并调节亮度档位 |
| 红外遥控 | 可用 | `/dev/hakios-ir`（默认 `ir=2`，`ir=0` 关闭）、`irtool` 以及 System Check 1.11 红外测试页 |
| 线性马达 | 可用 | Awinic AW86927（使用软件增益上限 `haptic_cap`；POCO F4 不使用 `alioth` 的 AW8697 `haptic_bst_vo`） |
| 传感器 | 可用 | SLPI 环境光、加速度计/陀螺仪（200 Hz）、指南针与旋转矢量（50 Hz）；距离传感器（`prox=1`）可启动服务但在 SEE 中尚未发现传感器 |
| 电池 | 可用 | 电量读取与充电（`munch_charge=1`）；可选低电量关机保护（`lowbatt=1`）；接电脑 USB 口充电较慢 |
| 蜂窝网络 | 部分可用 | X55 单卡，配合 iOS 原生 CommCenter，在内存启动和 DSU 保留数据模式（`dsu_data=1`）下均支持 LTE 图标、信号格、“设置 > 蜂窝网络”以及移动数据（`munch_cc_kernel_data=1`）。通话与短信暂不可用；双卡（`munch_dsds=1`）默认关闭且未在此数据通路下测试。建议冷启动 |
| 定位与天气 | 可用 | X55 GPS 接入定位服务（地图、指南针），兼容内存启动和 DSU 保留数据模式（首次 HFS+ 初始化等待时间提升至 90 秒）；天气应用通过 Open-Meteo 适配器提供数据 |
| NFC | 部分可用 | NXP SN100 正常应答且读卡器可就绪（`nfc=2`），支持 Core NFC 读卡会话（`corenfc`）；实体卡片读取尚未在真机验证 |
| 锁屏密码 | 可用 | 支持设置、修改与解锁密码（`MUNCH_PASSCODE=1` 镜像），在保留数据模式下支持持久化 `keybag_load`、`no-effaceable-storage` 对齐与锁屏保护 |
| 自动锁定 | 可用 | 遵循设置中的自动锁定时间；锁屏前无变暗过渡 |
| 温控 | 部分可用 | 发热时超大核与 GPU 会降频；105 °C 保护停机尚未触发验证 |
| 应用、Sileo 与文件 | 可用 | 内置离线 IPA（`System Check 1.11`、`Map 2.0`、`LocalSend 1.19.0`）、Wi-Fi 推送（`apps-push.ps1`）、默认开启 `sysapps_rescan=1`（`sysapps_rescan=0` 关闭）、Sileo（`JB=1`，含 `/var/jb/prep.sh` 启动准备 `rc.jb`）、内存盘支持“文件 -> 我的 iPhone”以及时钟闹钟（`mobiletimerd`） |
| DSU | 可用 | 可选 Android DSU 系统镜像（`start.bat` 菜单 2 在检测到数据区时自动启用 `userdata_gsi` HFS+ 保留数据，默认开启 `CONFIG_HAKIOS_UFS=y`）；兼容 `/data/gsi/dsu/dsu` 与扁平 `/data/gsi/dsu` 目录及 `libfiemap` 分片镜像，支持缓存 `dsu-binding.json` 从 Fastboot 冷启动、隔离 `ANDROID_SERIAL`、复用 `xnuloader` 以及 DSU 日志抓取（`logsave`）。需要 Magisk/KernelSU root 且 Android `/data` 位于 `device-mapper`。由 [@SunuWijaya](https://github.com/SunuWijaya) 在 POCO F4 实机测试验证 |
| 免电脑双启动 | 未测试 | 移植自 `hakios-alioth` 的实验性 `boot_a` 双启动（[docs/munch/dualboot.md](docs/munch/dualboot.md)，`LOADER_BOOTPART=1`）；**尚未在 POCO F4 真机测试** |
| 重启保留数据 | 可选 | 默认内存启动（菜单 1）所有数据均留在内存中；DSU 保留数据模式（菜单 2，`userdata_gsi` HFS+）可在不重新分区的情况下跨重启保存 `/private/var` |

工具包内置或配套的应用：[System Check](https://github.com/xiongnemo/ios-system-check)、
[Map](https://github.com/xiongnemo/ios-map) 与 [LocalSend](https://github.com/localsend/localsend)（由
[ios-alioth-devtools](https://github.com/xiongnemo/ios-alioth-devtools) 构建）。

## Metal

保留 iOS 原生 Metal 框架，底层由本移植项目实现：

- **设备层：** 已安装应用通过 `/redwood/lib/libhakios.metal.dylib` 获取 `MTLDevice`，支持命令缓冲区、渲染与计算编码器、缓冲区、纹理、IOSurface 和 Drawable。开启 `metal_plugin=1` 后 Apple 原生发现机制也会找到同一驱动。
- **着色器：** Metal AIR bitcode 经 `tools/mesa/metal/air` 翻译为 Mesa NIR，再由 Mesa `ir3` 编译器编译为 Adreno 650 机器码并缓存到磁盘。
- **GPU 执行：** 编码器回放到 Mesa 25.0.7 的 Gallium `freedreno` 驱动（`/redwood/lib/libhakios.air.dylib`），在 GMEM 中分块渲染并经由内核 GPU 驱动提交。

移植自 `hakios-alioth` 与 `hakios-thyme` 的核心 Metal/GPU 改进：

- **`metal_fd_sync_prog=1`（默认开启）：** 在着色器程序切换的绘制前等待 GPU 空闲，修复 A650 顶点/片元重叠导致的卡死（`metal_fd_sync_prog=0` 关闭）。
- **`gpu_hang_forgive=1`（默认开启）：** GPU 卡死约 2 秒后自动重置，允许应用继续绘制。
- **`gpu_umem=1`（默认开启）：** 将大型 GPU 缓冲区（`>= 1 MB`，或通过 `gpu_umem=K` 指定 KB 阈值）分配在应用自身任务内存中而非内核数据区，并将单客户端 GPU 虚拟地址空间提升至 3.5 GB（`SPACE_TABLES=1800`）。
- **`metal_split_zs=1`（默认开启）：** 支持独立的深度与模板渲染附件（`metal_split_zs=0` 关闭），并支持 AIR 1.8 bitcode 记录与可选采样 `min_lod`。
- **IOSurface 同步、图层混合与内存保护：** 包含 `HakiosMetalCA` IOSurface 同步、`fb_applayer=0` GPU 图层混合、可选 `gpu_ledger` 显存记账/回收、`vm_map` 写时复制保护与 `vtfix`。

全部 `metal_*` 参数见 [docs/boot-args.md](docs/boot-args.md)。

## 尚未支持

- **Metal 桌面合成器：** 主屏幕默认继续使用 OpenGL ES（可在 `settings.txt` 中开启 `fb_compose=1` 测试）。
- **深度休眠：** 空闲核心仅处于等待状态，尚无系统挂起。`sleep_census=1` 可记录阻止休眠的来源。
- **作为 iPhone 通过 USB 连接电脑：** 配对 USB 镜像（`USB_IPHONE=mux`）会在数分钟内导致死机或重启，工具包默认不包含该选项。
- **计算 DSP（cDSP）：** `cdsp=1` 默认关闭；`assemble.sh` 已支持可选 `CDSP=1`，并可通过 `devices/munch/kit/extract-cdsp.sh` 以只读方式从 Android 提取 `cdsp.*` 与 `fastrpc_shell_unsigned_3`，但尚未在真机上验证运行。
- **蜂窝通话、短信与双卡：** 单卡移动数据在内存和 DSU 保留数据模式下可用；通话、短信和 `munch_dsds=1` 暂不可用或未验证。
- **`boot_a` 免电脑双启动：** 已移植并通过构建检查，但**尚未在 POCO F4 真机上测试**（[docs/munch/dualboot.md](docs/munch/dualboot.md)）。
- **不支持隔空投送（AirDrop）：** QCA6390 固件不支持监听模式，无法在其上实现 Apple AWDL 协议。请改用局域网 [LocalSend](https://github.com/localsend/localsend)。
- **面容 ID、安全隔区与 Apple 服务：** 无安全隔区与面容 ID 硬件支持。实验性可选 `APPLEID=1` 用户空间挂钩（见 [tools/appleid/README.md](tools/appleid/README.md)）依赖本机私有的 `identity.json`（`munch_anisetted`、`munch_nacd`），仅供使用备用账号测试，不保证兼容全部 Apple 服务；本仓库不包含任何 Apple 密钥、证书或凭据。
- **已知视觉瑕疵：** 锁屏音乐面板会闪烁（MediaRemoteUI 重启）；快速滑动时偶尔出现撕裂线；锁屏后后台任务可能导致小核发热。

早期重启说明：提交 `23eb6c1` 之前的构建在部分启动中会在内核启动后 6–12 秒重启回 Android（相机驱动释放了 SMMU 匹配寄存器）。该修复已连续通过 21 次 5 分钟启动测试。

## 开发所用机型

本移植在单台设备上进行开发与测试，部分配置目前仍适配于该设备而非动态读取自你的手机：

| | |
|---|---|
| 机型 | POCO F4，`22021211RG`（国际版），`hwc=GLOBAL` |
| 内存与存储 | 8 GB RAM，256 GB UFS |
| Android 系统 | HyperOS 4，Ki 项目移植版（ID），作者 `@lukzy_kyy`（非小米官方 munch 构建） |
| Android 内核参考 | [`dumpcode404/xiaomi_sm8250_kernel_e404_fork`](https://github.com/dumpcode404/xiaomi_sm8250_kernel_e404_fork) |
| 基带固件 | `2.5.1.c1-14.1-0324_0657_6488b87c`（Android 基带版本） |
| `reserved-memory` | 如 [`prebuilt/device-tree.dtb`](devices/munch/prebuilt/device-tree.dtb) 所示：`removed_region@80b00000`（长度 `0x5300000`），其后依次包含 `pil_gpu_region@8681a000`、`pil_slpi_region@88c00000`、`pil_adsp_region@8bb00000`、`cont_splash_region@9c000000` 等区域 |

当前写死适配于该设备的项目：

- 传给内核的设备树来自该机型（`devices/munch/prebuilt/device-tree.dtb`，已清零序列号与芯片 ID），配套 `prebuilt/SILICIUM_UEFI.fd` 和 `prebuilt/BootShim.bin`。
- 三个驱动按该机型的 `reserved-memory` 地址加载固件：`pil_gpu_region`（`0x8681a000`）、`pil_slpi_region`（`0x88c00000`）与 `pil_adsp_region`（`0x8bb00000`）。如果你的固件地址不同，可用 `adb shell ls /proc/device-tree/reserved-memory/` 对比（无需 root）。
- 显示帧缓冲位于 `0x9c000000`（`cont_splash_region`；1080 × 2400，每行 4320 字节）。

## 获取可启动的安装包

[Releases](https://github.com/Akhdaa/hakios-munch/releases) 提供 **munch kit**：预编译内核、用户空间组件与 Mu-Silicium UEFI（前半部分）。另一半会在你的电脑上由 Apple iOS 16.5 IPSW（6.2 GB）以及你手机自身的固件（root 只读提取）现场组装。

### 准备工作

Linux 或带 WSL 的 Windows、约 20 GB 可用空间、网络连接，以及一台已解锁 Bootloader、开启 USB 调试并具备 root 权限的 POCO F4。完整要求见 [devices/munch/kit/README.md](devices/munch/kit/README.md#what-you-need)。

1. 解压工具包，在 Android 状态下连接电脑（开启 USB 调试），运行 `assemble.bat`（Windows + WSL）或 `bash assemble.sh`（Linux）。后续重新组装时会自动复用共享持久化缓存（`~/ipsw`、`~/fw-munch-dontshare`、`~/hakios-cache`）。如果已有 iOS 16.5 IPSW，可直接将其拖放到 `assemble.bat` 上或在提示时拖入窗口。
2. 在生成的 `ios-munch` 目录中运行 `start.bat`：
   - **菜单 1：** 纯内存启动（不向存储写入任何内容）。
   - **菜单 2：** 从 Android DSU 启动（若安装时包含数据区则自动启用保留数据模式；缓存 `dsu-binding.json` 后支持从 Fastboot 直接冷启动）。
   - **菜单 3–6：** 查看 DSU 状态、安装、更新（构建新版工具包后需先在 Android 下执行一次更新）及移除。
   - **菜单 7–9：** 拉取控制台日志（默认 `logsave_rotate=4`）、编辑 `settings.txt` 或重置本地 `identity.json`。
3. 如需回到 Android，按住电源键两秒滑动关机后重新开机即可。

| 目录 | 说明 |
|---|---|
| `ios-munch/` | 启动包：`start.bat` 启动 iOS，`get-log.bat` 拉取日志，`settings.txt` 添加启动参数（去掉可选行前的 `#` 即可启用）。内含 Apple 文件、手机固件、Wi-Fi 密码以及私有本地 `identity.json` / `dsu-binding.json`。 |
| `munch-backups/` | 可选的只读分区备份（`.img` 文件，仅在你确认时创建）。可能包含 IMEI、设备地址与校准数据。 |

请妥善保管这两个目录，切勿分享给他人。

### 不通过 Release，直接从仓库获取

1. **下载开发构建：** 登录 GitHub，打开最近一次成功的
   [dev 工作流运行](https://github.com/Akhdaa/hakios-munch/actions/workflows/dev.yml)，下载 `munch-dev` 产物（`munch-kit-dev-<commit>.zip`，保留 14 天），解压后按上述步骤运行 `assemble`。
2. **在本机构建工具包：** 安装构建依赖、`ldid`、支持 APFS 的 7-Zip 以及带 `iPhoneOS16.5.sdk` 的 Theos（见 [.github/workflows/dev.yml](.github/workflows/dev.yml)），然后执行 `METAL=1 bash devices/munch/kit/build-kit.sh ../kit-out`。
3. **手动分步构建：** 参照 [devices/munch/README.md](devices/munch/README.md#what-you-need)。

## 仓库结构

| 路径 | 内容 |
|---|---|
| `devices/munch/` | 设备驱动（显示、触控、相机、闪光灯、基带、Wi-Fi、音频、蓝牙）、配置、UEFI 平台源码、主机测试、固件与工具包脚本以及实验性双启动 |
| `hakios-metal/` | 基于内核 GPU 驱动的 Adreno Metal 驱动及主机测试 |
| `userland/src/HakiosMetalCA.m` | 用于 Metal 桌面渲染的 CoreAnimation 插件 |
| `drivers/`、`xnuloader/`、`xnu/`、`userland/`、`tools/` | HakiOS 公共源码树及本移植所需改动 |

## 本仓库不包含的内容

- 不含任何 iOS 系统文件（用户空间由你自己的 iOS 16.5 IPSW 在本机组装）。
- 不含任何高通或小米厂商固件（由 `pull-firmware.sh` / `extract-cdsp.sh` 从你自己的手机只读提取）。
- 不含任何序列号、MAC 地址、IMEI 或传感器/基带校准数据（`device-tree.dtb` 已将序列号与芯片 ID 清零）。
- 不含任何密钥、激活数据、凭据、私有 `identity.json` 或 DRM 绕过机制。
- 默认内存启动不会向手机存储写入任何内容。

除默认内存/DSU 启动外，以下均为实验性且未实测功能：[tools/storage-boot](tools/storage-boot/README.md)（`/data` 上的镜像文件）、[tools/ufs-boot](tools/ufs-boot/README.md)（`darwin` 分区）以及 `boot_a` 免电脑双启动（[docs/munch/dualboot.md](docs/munch/dualboot.md)）。

## 编译与运行

```sh
make munch_defconfig DEVICE=munch
make kernel JOBS=12
(cd userland && GL=1 REST=1 ./build.sh)
./xl ramdisk userland/system.apfs      # 每次引导器会话只需上传一次
XL_SECS=1800 ./xl run
```

完整启动参数参考：[docs/boot-args.md](docs/boot-args.md)。HakiOS 通用指南：[docs/](docs/index.md)。
在不使用 WSL 的 Windows 上，可通过 `tools/mk-winboot.sh` 生成带 `boot-ios.bat` 的目录。

## 文档与交流

移植文档与动态：[Telegram](https://t.me/dumpprojectpocof4)。

## 致谢

[HakiOS](https://github.com/oosexgang/hakios-xnu-kernel) 及其团队（内核移植、引导加载器、公共驱动、用户空间与 `hakios-metal`）、[xiongnemo/hakios-alioth](https://github.com/xiongnemo/hakios-alioth)（Redmi K40 / POCO F3 移植）、[SunuWijaya/hakios-xiaomi-munch](https://github.com/SunuWijaya/hakios-xiaomi-munch)（DSU 保留数据移动数据/定位/cDSP 以及 Apple ID 异步签名修复）、[printlndarling/hakios-thyme](https://github.com/printlndarling/hakios-thyme)（Metal IOSurface 同步、`vm_map`、`vtfix` 与面板刷新率匹配）、[dekefake/hackios-op8pro](https://github.com/dekefake/hackios-op8pro)（OnePlus 8 Pro 移植：X55、MHI 与 Sahara）、[dumpcode404/xiaomi_sm8250_kernel_e404_fork](https://github.com/dumpcode404/xiaomi_sm8250_kernel_e404_fork)（POCO F4 Android 内核参考）、[Mu-Silicium](https://github.com/Project-Silicium/Mu-Silicium)（UEFI）、Mesa（`freedreno`、`ir3`）、Apple 开源发布（`xnu` 及相关组件），以及高通与小米公开的 Linux 内核源码。

## 许可协议

XNU 补丁及其派生文件采用 Apple Public Source License 2.0（[LICENSE.APSL](LICENSE.APSL)），其余部分采用 MIT 协议（[LICENSE](LICENSE)），以各文件头部声明为准。第三方组件见 [NOTICE](NOTICE)、[THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) 与 [COMPLIANCE.md](COMPLIANCE.md)。分发范围说明见 [LEGAL.md](LEGAL.md)。以上内容不构成法律意见。

本项目为独立研究项目，**与 Apple Inc. 或小米无任何关联，亦未获得其认可**；提及 “Darwin”、“iPhone”、“XNU”、“Apple” 与 “POCO” 仅用于说明代码所面向的对象。如果你认为本仓库中某文件侵犯了任何权利，请提交 issue，我们将予以移除。
