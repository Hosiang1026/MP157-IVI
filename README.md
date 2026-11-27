# MP157-IVI

STM32MP157 车机 UI 原型（Qt 6.8，1024×600）。桌面 Shell + 可安装 QML 应用 + 壁纸天气 Shader + Open-Meteo + **CarPlay（无线 / 有线 USB）** / **Android Auto（有线 AOAP）** / **网络电台·播客·听书** / **流媒体音乐** / **文件管理** / **行车记录仪** / **地图瓦片**（Windows 演示）。目标部署为板端 Linux 全屏运行 `ivi-shell`。

分层：表现（`apps/` + `shell/qml`）→ 领域（`src/core/` + `src/composition/`）→ HAL（`src/hal/` + `src/bluetooth/` + `src/carplay/` + `src/androidauto/`）；板配 `board/mp157/board.env` 注入。

当前版本：**v3.0.0.20261125**

![v1.0.0](./screen/v1.0.0.gif)
![v2.0.0](./screen/v2.0.0.gif)

## 当前开发板

2026-11-25 本机实测。串口 `COM13` 已是 `root@100ask`。设备树型号 **100ASK YA157C v2**（`www.100ask.com`），compatible：`st,stm32mp157c-100ask-512d-v1`。

### 本机连线

| 本机 | 板子 |
| --- | --- |
| `USB-Enhanced-SERIAL CH9102 (COM13)`，`VID_1A86&PID_55D4`，序列号 `5626002453` | 调试串口，115200 8N1 |
| `以太网 9`：ASIX AX88772C（`VID_0B95&PID_772B`，MAC `00:00:12:05:1b:36`，本机 `169.254.126.224/16`） | 网线对端是片内 `eth0`，不是这块 USB 网卡本身 |

`eth0` 现为 `169.254.171.210/16`，链路 100Mbps/Full。22 端口无响应。电脑上另两块 Realtek USB 千兆网卡无链路，不属于这块板。

### 系统

| 项 | 值 |
| --- | --- |
| 内核 | Linux 5.4.31 SMP PREEMPT，2022-10-27，armv7l |
| 系统 | Buildroot 2020.02（`2020.02-g8ad4a8c-dirty`） |
| 主机名 | `100ask` |
| SoC 序列号 | `002A00403032510337313835` |
| A7 时钟 | `ck_mpu` = 650 MHz |
| 内存 | 设备树 512MB DDR；`MemTotal` 435908 kB |

### 片内

| 硬件 | 实测 |
| --- | --- |
| CPU | 双核 Cortex-A7（`CPU part 0xc07`，rev 5）。STM32MP157 片内还有 Cortex-M4，当前 Linux 只调度这两颗 A7 |
| GPU | Vivante，`galcore` 6.4.1.244507，`/dev/galcore`、`/dev/dri/card0` |
| 以太网 | `5800a000.ethernet`，DWMAC4（Synopsys ID 0x42），RGMII，PHY 地址 6，接口 `eth0`，MAC `00:01:1f:2d:3e:4d` |
| CAN | `can0`，`m_can`，时钟 62.5 MHz，状态 SLEEPING |
| USB | `usb1` DWC OTG（480 Mbps，无设备）；`usb2` EHCI Host（480 Mbps）；`usb3` OHCI（12 Mbps） |
| SDMMC | `mmc0` SDIO 无线网卡；`mmc1` 无卡；`mmc2` eMMC |
| 串口 | `/dev/ttySTM0`、`/dev/ttySTM1` |
| I2C | `i2c-0` `0x40012000`；`i2c-1` `0x40013000`（无设备）；`i2c-2` `0x5c002000` |
| 电源 | TF-A SCMI（`ST:`，协议 v2.0）。轨：`vin` 5.0 V，`reg11` 1.1 V，`reg18` 1.8 V，`vmmc` / `usb33` / `vdd_usb` / `wifi_fixed` 3.3 V |
| GPIO | `gpiochip0` 起，含 A–I、Z |
| LED | `heartbeat`、`red` |
| 按键 | `usr_button0` → KEY_A（30），`usr_button1` → KEY_ENTER（28） |

### 存储

eMMC 名 `S40004`，3.64 GiB。`boot0` / `boot1` / `rpmb` 各 4 MiB。

| 分区 | 大小 | 挂载 |
| --- | --- | --- |
| `mmcblk2p1` | 2 MiB | 未挂载 |
| `mmcblk2p2` | 32 MiB FAT | `/boot` |
| `mmcblk2p3` | 分区 2 GiB，ext4 文件系统约 919 MiB（已用约 711 MiB） | `/` |

### 板载外设

| 器件 | 总线 | 接口 | 现状 |
| --- | --- | --- | --- |
| AMPAK AP6236 | SDIO `02D0:A9A6`，固件 `fw_bcm43436b0.bin`，NVRAM `AP6236_NVRAM_V1.0_20170117` | `wlan0`，MAC `c0:84:7d:8c:c0:8c` | UP，`169.254.99.122/16` |
| 同模块蓝牙 | UART HCI，`BCM43430B0` | `hci0`，地址 `C0:84:7D:8C:C0:8D` | DOWN |
| Realtek RTL8152 | USB `0bda:8152`，挂在 Hub `0424:2514`（USB2514）下 `2-1.2` | `eth1` | NO-CARRIER。EEPROM MAC 全 0，内核给了随机地址 `c2:a0:98:9b:c0:a9` |
| WM8960 | I2C `0-001a` | 声卡 `WM8960-100ASK`，播放 SAI `4400a004`，录音 SAI `4400a024` | 已绑定 |
| RGB 屏 | DRM `card0-DPI-1`，`stmdrmfb` | `fb0` 1024×600，16 bpp | connected |
| 背光 | `panel-backlight` | 最大亮度 1 | 当前 1 |
| Goodix GT911 | I2C `2-005d`，芯片 ID 911，固件版本 1060 | 输入 `event0` | 已注册。缺 `goodix_911_cfg.bin` |
| SII902x | I2C `2-0039` | HDMI 发送器 | 驱动已探测。`/sys/class/drm` 里当前只有 DPI 连接器 |
| FUSB302 | I2C `0-0022` | Type-C CC，角色 DRP | 已探测 |

未出现：`/dev/video*`、`/dev/spidev*`、`i2c-1` 上的器件、插在 `mmc1` 上的卡、插在 OTG 上的 USB 设备。

### 事故记录：eMMC 起不来（2026-11-27）

**目的**：有线 CarPlay 要 USB-A 给 iPhone 供电；USB-A 无 5V，需在 TF-A 设备树打开 STPMIC1 `bst_out` / `vbus_sw`（`regulator-always-on`）。

**弄坏系统的操作**：把**错误编译**的 TF-A 写进 eMMC 的 `mmcblk2boot0` / `boot1`（FSBL）。该镜像约 **237880 B**，用 `arm-none-eabi`、且几乎只开了 `STM32MP_EMMC=1`，**不是**百问网 `Makefile.sdk` 的 `trusted`/`serialboot` 产物（正常约 **241984～246080 B**）。BootROM 能起 DFU，但从 eMMC 启动会挂死。

**不是根因**：改应用 / rootfs / `ivi-shell`；单纯改 DT 源码未烧录前也不会砖。

**恢复**：拨码 **USB**，`J18 OTG` + **STM32CubeProgrammer**，用官方 `Buildroot_2020` 的 `Flashlayout/Buildroot_Emmc_FsblOnly.tsv`（只写 `boot1`/`boot2` 的 `tf-a-*.stm32`）。勿用本机瞎试的 `dfu-util` 当正式救砖手段。ssbl 偏移必须与板子 GPT 一致，否则会报 `0x80000 <> 0x4400`；救砖可只刷 FSBL。恢复后拨回 **EMMC**。

**以后改 VBUS**：2026-11-27 实测——即便 SDK `Makefile.sdk` 编出的 trusted（246080B，DT 已加 `bst_out`/`vbus_sw` always-on）写入 boot1/boot2 后，**EMMC 仍无法启动**；已用官方 `tf-a-*.stm32`（241984B）FsblOnly 回退成功。**勿再整包替换 FSBL**。有线 CarPlay 供电改走用户态：`deploy/ivi-usb-host.sh`（解绑 fusb302 → OTG `role=host` → GPIO92 拉高 VBUS），`scripts/enable-usb-host.sh` 推板启用。

## 更新日志

### v3.0.0.20261125

**相对 v2.0.0：架构解耦 + 板端联调能力**
- 定层 **3+1**：表现 / 领域 / HAL + 板配置注入（非第 4 调用层）
- 新增 `src/hal/{display,gps,audio,camera,can,input}`：背光、NMEA 串口、本地音频/ALSA 音量、采集、SocketCAN、evdev 按键
- 蓝牙从 `src/carplay/` 拆到 `src/bluetooth/`（`BluetoothMediaHub` / ANCS / MAP / Devices / Rfcomm / **`BluetoothPairAgent`**）
- 新增 `src/composition/IviOrchestrator`：互斥投屏、GPS 扇出、CarPlay/AA 传感与 remote、倒车、文件→音乐、蓝牙音源接线；`main.cpp` 变薄
- 板配：`board/mp157/board.env.example` → `board.env`；`run-ivi-shell.sh` / systemd `EnvironmentFile` 加载；设备路径经 env（`IVI_BACKLIGHT_PATH`、`IVI_GPS_DEVICE`、`IVI_ALSA_DEVICE`、`IVI_CAMERA_DEVICE`、`IVI_INPUT_DEVICE`、`IVI_CAN_*`、`IVI_ROOT`、`IVI_NAS_HOST`、`IVI_CARPLAY_AP` 等）
- `VehicleState`：可选 `SocketCanBus`（`canLive`）；无 CAN 时仍本地模拟
- CarPlay/AA：`applySensors` 窄口，不持 Gps/Vehicle 领域对象；VideoItem 经 `QObject*` 取帧
- CarPlay：`linkMode` 无线(0)/有线(1)；有线走 `UsbIapTransport`（Linux USB iAP）；`softApMode` / `IVI_CARPLAY_AP`；`nightMode` 跟主题
- 媒体互斥仅走 `AudioFocus`；Radio/Podcast/Stream 不再直接 `MediaSession::pause`
- Shell：`DesktopPager` / `HomeDock` / `WallpaperPage`（末页选壁纸）；`WallpaperStore` 自定义最多 5 + `darkBackdrop` 自适应墨色；BlueZ 配对确认弹窗
- `WeatherFx`：晴天太阳 / 晴夜月相轨迹（`moon-crescent.png`）；`BootSplash` Skoda 品牌开机动画
- 板端：`deploy/ivi-early-splash*` 早期 fb 开机图；`deploy/ivi-tf-automount*` TF/exFAT → `/mnt/tf`；`FileBrowser` 识别 U 盘/exfat/ntfs
- 有线 USB Host：`deploy/ivi-usb-host*`（OTG host + GPIO92 VBUS）；`scripts/enable-usb-host.sh`；**禁止**为 VBUS 整包刷错 TF-A（见「事故记录」）
- 地图栈：`nas-map/` + `scripts/start-nav-stack.*`（TileServer `:8080` / OSRM `:5000` / Photon stub `:2322`）；默认瓦片 `.../data/hangzhou/{z}/{x}/{y}.png`
- 部署：`scripts/deploy-mp157.sh`、`build-qt-arm-ya157c.sh`、`apply-update-restart.sh`；install 含 `board.env.example`、`mp157-board-check.sh`
- 详解：[docs/架构链路与解耦改进.md](docs/架构链路与解耦改进.md)

### v2.0.0.20261010

**相对 v1.0.0 的主要变化**
- 新增内置应用：`androidauto`（有线 USB AOAP）、`radio`（网络电台/播客/听书）、`files`（文件浏览/拷贝/局域网分享）
- 移除内置应用入口：`airplay`、`dlna`、`store`（后端 `AirPlayMirror` / `DlnaRenderer` / `feed` 安装通路仍保留）
- 新增服务：`AndroidAutoSession`、`RadioSession`、`PodcastSession`、`StreamSession`、`NotificationSession`、`FileBrowser`、`GpsSource`、`BluetoothMediaHub`
- 蓝牙手机通知：`BluetoothAncsClient`（ANCS）+ `BluetoothMapClient`（MAP）→ `NotificationSession` → StatusBar
- Shell：开机 `BootSplash`、空闲 `LockScreen`、拼音 `VirtualKeyboard`、仪表导航条 `ClusterNav`、倒车雷达条
- CarPlay 与 Android Auto 互斥；天气/CarPlay 可接 `GpsSource`；音乐支持蓝牙音源 + Subsonic/Jellyfin
- Linux：`ivi-shell.log` 轮转 + systemd READY/WATCHDOG

**工程与入口（v2 基线；v3 见上节）**
- Qt 6.8 / C++17；单例仍由 `main.cpp` 创建并注册到 `Ivi.Services`
- ImageProvider：`image://carplay`、`image://dlna`

**Shell / 应用 / 服务（仍适用）**
- Shell：`Main` / `HomeScreen`（`DesktopPager`+`HomeDock`+`WallpaperPage`）/ `AppStage` / `StatusBar` / `WeatherFx` / `BootSplash` / `LockScreen` / `VirtualKeyboard` / `ClusterNav` / Ios*；蓝牙配对弹窗
- 内置应用：`carplay`、`androidauto`、`radio`、`files`、`dashcam`、`weather`、`map`、`music`、`video`、`phone`、`vehicle`、`settings`
- 领域服务：`AppCatalog`、`SystemState`、`UpdateService`、`WeatherService`、`GpsSource`、`MapTiles`、`NavSession`、`MediaSession`、`NotificationSession`、`RadioSession`/`PodcastSession`/`StreamSession`、`FileBrowser`、`CallSession`、`VehicleState`、`CameraService`、`AudioFocus`、`WallpaperStore` 等
- CarPlay / AA / AirPlay / DLNA 协议栈在 v2 基础上加有线 USB；编排改由 `IviOrchestrator`

**构建部署 / 持久化 / 限制**
- 预设 `windows` / `mp157`；脚本 `build-mp157.sh`、`pack-mp157.sh`、`deploy-mp157.sh`、`setup-wsl-mp157.sh`
- 持久化键同 v2；板端路径与 QPA 改由 `board.env`
- 导航/电话/车身/AA/倒车仍有演示成分；CarPlay/AirPlay 非 Apple 认证；AA 非 Google 认证

### v1.0.0.20261009

初版：Shell + 多应用 + 天气 Shader + 地图瓦片 + 无线 CarPlay / AirPlay / DLNA / 行车记录仪 / 应用包 OTA。

## 调用链

```
main.cpp
  创建单例 → IviOrchestrator::wire*（GPS / BT 音源 / CarPlay·AA 传感与投影互斥 / 倒车 / 文件）
  后台：BluetoothAncsClient / BluetoothMapClient → NotificationSession
  注册 Ivi.Services 单例与 VideoItem；image://carplay、image://dlna
  Linux：systemd 看门狗 + LinuxEvdevKeys（IVI_INPUT_DEVICE）
  → QQmlApplicationEngine 加载 IviShell/Main.qml

board.env（板配注入）
  QPA / IVI_ROOT / 背光·GPS·ALSA·相机·CAN·触控 / NAS / CarPlay SoftAP → HAL；领域不写死板路径

Main.qml
  BootSplash → 壁纸 → WeatherFx → StatusBar / HomeScreen / AppStage / LockScreen / VirtualKeyboard / ClusterNav
  → HomeScreen：DesktopPager 分页；HomeDock；末页 WallpaperPage（选/导自定义壁纸）
  → BluetoothMediaHub.pairPending 时配对确认弹窗（acceptPair/rejectPair）
  → 倒车：CameraService.reverseActive 时全屏 CameraVideoItem + 雷达条
  （倒车策略：Orchestrator 订 VehicleState.gear → CameraService.acquire）

WeatherService / MapTiles / NavSession
  GpsSource（HAL GpsSerialPort 或 demo）→ 天气 / 车标 / 导航；NAS Tile/Photon/OSRM
  WeatherFx：clear+day 太阳轨迹；clear+!day 月相

CarPlaySession / AndroidAutoSession
  协议 HAL；linkMode 无线(BT+Wi‑Fi) / 有线 UsbIapTransport；传感经 applySensors
  remote 由 Orchestrator 接到 Media/Nav/Call/Notification；投影互斥 + AudioFocus；日志 carplay.log

Radio / Podcast / Stream / Media
  FfmpegUrlPlayer / LocalAudioBackend → AudioFocus（唯一互斥）

VehicleState
  本地模拟 或 SocketCanBus（IVI_CAN_*）；canLive；R 档 → 倒车

CameraService
  CameraCapture（Win MF / Linux V4L2）→ 预览/录 AVI；无设备 demoMode

板端启动
  ivi-early-splash.service → fb 写 Skoda RGB565
  ivi-usb-host.service → OTG host + VBUS（有线 CarPlay）
  ivi-tf-automount → /mnt/tf（exFAT 等）→ FileBrowser
  ivi-shell.service
```

## 目录

| 路径 | 作用 |
| --- | --- |
| `src/core/` | 领域：Session、`WeatherService`、`MapTiles`、`CameraService`、`UpdateService`、`AppCatalog`、`AudioFocus` 等 |
| `src/composition/` | `IviOrchestrator` 领域编排接线 |
| `src/hal/` | `display` 背光、`gps` 串口、`audio` 本地播放/ALSA 音量、`camera` 采集、`can` SocketCAN、`input` evdev |
| `src/bluetooth/` | `BluetoothMediaHub`、`BluetoothPairAgent`、ANCS、MAP、Devices、Rfcomm |
| `src/carplay/` | CarPlay / AirPlay 协议、iAP2、MFi、H.264、Wi‑Fi、`UsbIapTransport` |
| `src/androidauto/` | `AndroidAutoSession`、`AoapTransport` |
| `src/shell/main.cpp` | 薄入口：注册、日志、看门狗、evdev |
| `src/shell/qml/` | Shell QML（含 `DesktopPager` / `HomeDock` / `WallpaperPage`） |
| `src/shell/*VideoItem.*` | 视频表面 |
| `src/shell/shaders/weather.frag` | 天气片元着色器 |
| `board/mp157/` | `board.env` / `board.env.example`、交叉依赖头、egl 头 |
| `apps/*/` | 内置应用 |
| `feed/*/` | 可安装商店包（可空） |
| `version.json` | 版本与 channel |
| `deploy/` | `ivi-shell.service`、`ivi-early-splash*`、`ivi-tf-automount*`、`ivi-usb-host*`、`extlinux-lcd.conf`、`update-manifest.example.json` |
| `assets/` | 壁纸 / 媒资 / 地图瓦片 / offline-mfi |
| `nas-map/` | 地图三服务数据与 `docker-compose.yml`（TileServer / OSRM / Photon stub） |
| `scripts/` | `start-nav-stack.*`、`prepare-nav-data.sh`、`start-tileserver.ps1`、`deploy-mp157.sh`、`build-qt-arm-ya157c.sh` 等 |
| `docs/架构链路与解耦改进.md` | 分层与验收 |
| `docs/STM32MP157-烧写与部署.md` | 板端烧写部署 |
| `CMakePresets.json` | Windows / `mp157` |
| `build/Debug/ivi-shell.exe` | 本地 Debug 产物 |

---

## 内置应用

| ID | 名称 | 说明 |
| --- | --- | --- |
| `carplay` | CarPlay | `linkMode`：无线（蓝牙+Wi‑Fi+AirPlay）或有线 USB iAP；画面/触控 |
| `androidauto` | Android Auto | 有线 USB AOAP + 演示投影（原型） |
| `radio` | 电台 | 网络电台 / 播客 / 听书（`RadioSession` / `PodcastSession`） |
| `files` | 文件 | `FileBrowser` 浏览/拷贝/分享；U 盘 / `/mnt/tf` |
| `dashcam` | 行车记录仪 | 摄像头预览/录制；倒车全屏由 Shell 接管 |
| `weather` | 天气 | 实况 / 小时 / 城市搜索（`WeatherService`） |
| `music` | 音乐 | 本地 WAV + 蓝牙 + Subsonic/Jellyfin（`MediaSession` / `StreamSession`） |
| `video` | 视频 | `VideoScreen` 演示 AVI |
| `map` | 地图 | NAS 瓦片 + Photon/OSRM 导航 + GPS 跟随；本地 `maps/tiles` 回退 |
| `phone` | 电话 | `CallSession` + 蓝牙手机绑定 |
| `vehicle` | 车辆 | `VehicleState`（模拟或 SocketCAN；R 档倒车/雷达 + 导航仪表指引） |
| `settings` | 设置 | 主题 / 亮度 / 壁纸 / GPS / 蓝牙配对 / 通知 / 天气调试 / **应用更新** |

`manifest.json`：`name`、`entry`、`color`、`dock`、`dockOrder`、`builtin`、`order`。

---

## CarPlay（原型）

| 项 | 说明 |
| --- | --- |
| `linkMode` | `0` 无线；`1` 有线 USB（`UsbIapTransport`） |
| 无线前提 | exe/板旁 `offline-mfi/`；同 Wi‑Fi + 密码；蓝牙已配对选中；可选 SoftAP（`IVI_CARPLAY_AP=1`） |
| 无线流程 | 选手机 → Wi‑Fi →「开始 CarPlay」→ iAP2 → AirPlay `:7000` → `CarPlayVideoItem` + 触控 |
| 有线流程 | 板端先启 `ivi-usb-host`（OTG host + VBUS）→ 插 iPhone → `usbPhoneConnected` →「开始 CarPlay」→ USB iAP2 |
| 其它 | `nightMode` 跟 `SystemState.dark`；日志 `carplay.log`；与 AA 互斥 |

**平台**  
Windows：NCrypt/WLAN/蓝牙主机 API。Linux：OpenSSL MFi + USB iAP + BlueZ 配对弹窗已接；板端 SoftAP/完整无线会话仍待联调。有线供电走 `ivi-usb-host`，勿改坏 TF-A。非 Apple 认证量产。传感由 `IviOrchestrator` 注入；蓝牙在 `src/bluetooth/`。

---

## Android Auto（原型）

| 项 | 说明 |
| --- | --- |
| 单例 | `AndroidAutoSession` |
| 传输 | 有线 USB AOAP（`AoapTransport`，Win setupapi/winusb） |
| 行为 | 启动/停止、状态与流量计数；无 TLS/真实视频帧 |
| 演示 | `startDemo()` 或环境变量 `IVI_AA_DEMO` → 假全屏投影 |
| 互斥 | 与 `CarPlaySession` 互斥（`IviOrchestrator::wireProjection`） |

非 Google 认证交付物。

---

## 电台 / 播客 / 流媒体 / 文件

| 应用 | 单例 | 行为 |
| --- | --- | --- |
| `radio` 电台页 | `RadioSession` | 预设 URL → FFmpeg；收藏/`filterMode`；重连；`AudioFocus` 互斥 |
| `radio` 播客/听书 | `PodcastSession` | RSS → 单集 → FFmpeg；`library=podcast\|book` |
| `music` 流媒体 | `StreamSession` | Subsonic·Navidrome / Jellyfin |
| `files` | `FileBrowser` | 浏览/拷贝/删除；打开音视频经 Orchestrator；HTTP 分享 |

---

## 通知 / 蓝牙配对

| 项 | 说明 |
| --- | --- |
| 通知单例 | `NotificationSession` |
| 通知来源 | `src/bluetooth`：ANCS、MAP；CarPlay remote |
| 通知 UI | StatusBar；设置「状态栏显示通知」；依赖 `BluetoothMediaHub.phoneConnected` |
| 配对 | `BluetoothPairAgent`（BlueZ DisplayYesNo）→ `pairPending` / `pairDeviceName` / `pairPasskey` → Shell 弹窗 → `acceptPair` / `rejectPair` |

---

## 行车记录仪 / 倒车 / 仪表导航 / CAN

`CameraService` + HAL `CameraCapture`：预览、录 AVI、演示模式。倒车：`IviOrchestrator::wireReverseCamera` 订 `VehicleState.gear==R` → `acquire`；Shell 全屏 + 雷达条。`NavSession.active` 时 `ClusterNav` / 车辆页指引。

`VehicleState`：无 CAN 时本地模拟；Linux 可开 `SocketCanBus`（`IVI_CAN_IFACE` 等），`canLive` 反映总线。

---

## 天气

**实况（Open-Meteo）**  
`weather_code`、温度、能见度、风/阵风、降水、地温等；warnings → `travelAlert`。定位：IP 或 `GpsSource`。

**出行态**（高于纯 WMO）

| kind | 条件概要 |
| --- | --- |
| `typhoon` | 台风关键词，或阵风 ≥75 且降水类 |
| `blizzard` | 降雪 + 阵风 ≥40，或低温低能见度雪 |
| `ponding` | 暴雨/雷雨或强降水低能见度 |
| `frost` | 气温 ≤2℃ 且地温 ≤1℃ |
| `wetRoad` | 近 2h 有雨、当前几乎无降水 |
| `wind` | 阵风 ≥50 或风速 ≥42 |
| `sandLift` | WMO 36；`dust` 为 30–35 |

**壁纸 wx**  
1–2 晴，3 多云，4 阴，5 雾，6–9 雨/雷，10–12 雪，13 冰雹，14 霾，15 沙尘，16 雨夹雪，17 冻雨，18 大风，19 暴雪，20 霜，21 扬沙，22 积水，23 湿滑，24 台风。

设置 → 天气调试：点种类后回桌面看壁纸；含「晴夜」；「实况」恢复拉取。

`WeatherFx`：`clear` 且白天画太阳轨迹；夜晚画月相（`moon-crescent.png`）；随 `pagePos` 淡出。

```bat
D:\Qt\6.8.3\msvc2022_64\bin\qsb.exe --glsl 100es,120,330,430,440 --hlsl 50 --msl 12 ^
  -o src\shell\weather.frag.qsb src\shell\shaders\weather.frag
cmake --build build --config Debug --target ivi-shell
```

---

## 地图导航服务

架构：**瓦片 / 搜点 / 路线跑在 PC 或 NAS（Docker）**，车机 `MapTiles` + `NavSession` 只拉 XYZ / API / GPS。无 MapLibre Native。

| 服务 | 容器 | 端口 | 镜像 / 实现 | 作用 |
| --- | --- | --- | --- | --- |
| 瓦片 | `ivi-tileserver` | `8080` | `maptiler/tileserver-gl` | XYZ 底图 |
| 路线 | `ivi-osrm` | `5000` | `ghcr.io/project-osrm/osrm-backend` | `/route/v1/driving/...`，偏航重算 |
| 搜点 | `ivi-photon` | `2322` | 本仓 `nas-map/photon_stub.py`（或真 Photon） | `/api?q=...` |

| 车机能力 | 来源 |
| --- | --- |
| 底图 | TileServer；失败回退 `assets/maps/tiles`（板端 `maps/tiles`） |
| 中文搜地点 | Photon stub / Photon；失败回退 Open-Meteo |
| 路线 / 偏航 | OSRM；引导距离本地算；车速 <1km/h 且位移 <5m **不请求** |
| GPS 跟随 | `GpsSource` |
| 语音 | 可选 `IVI_TTS_CMD`（`%text%`）；未配只显示文案 |

开源路网**无**全国喷涂级车道线。未配 OSRM / 无目的地时「开始导航」走本地演示步骤。板端**不**跑 Docker。

### 本仓一键栈（推荐）

数据根：`nas-map/`（`docker-compose.yml`）

```
nas-map/
 ├─ map/hangzhou.mbtiles     # 可由 assets/maps/tiles 经 make_mbtiles.py 生成
 ├─ osrm/zhejiang-latest.*   # Geofabrik 浙江 PBF → extract/partition/customize
 ├─ photon_stub.py           # 演示 POI（photon_pois.json）
 └─ docker-compose.yml
```

```powershell
# Windows：WSL2 + Docker
.\scripts\prepare-nav-data.sh    # 或缺 PBF/OSRM 时先备数据（也可 WSL 内跑）
.\scripts\start-nav-stack.ps1
.\scripts\stop-nav-stack.ps1
```

```bash
# Linux / WSL
./scripts/prepare-nav-data.sh
./scripts/start-nav-stack.sh
# 或：cd nas-map && docker compose up -d
```

默认 URL（`start-nav-stack` 打印）：

| 项 | URL |
| --- | --- |
| 瓦片 | `http://127.0.0.1:8080/data/hangzhou/{z}/{x}/{y}.png` |
| OSRM | `http://127.0.0.1:5000` |
| Photon | `http://127.0.0.1:2322` |

缺 `zhejiang-latest.osm.pbf` 时从 [Geofabrik 浙江](https://download.geofabrik.de/asia/china/zhejiang-latest.osm.pbf) 放到 `nas-map/osrm/`。缺 mbtiles 时脚本会用 `assets/maps/tiles` 生成 `hangzhou.mbtiles`。

### 车机 / 板端环境变量

`board/mp157/board.env` 示例已写 PC 链路 IP。设主机即可（或分别覆盖）：

```bat
set IVI_NAS_HOST=169.254.126.224
```

| 变量 | 默认（有 `IVI_NAS_HOST` 时） |
| --- | --- |
| `IVI_TILE_URL` | `http://<host>:8080/data/hangzhou/{z}/{x}/{y}.png` |
| `IVI_OSRM_URL` | `http://<host>:5000` |
| `IVI_PHOTON_URL` | `http://<host>:2322` |
| `IVI_TTS_CMD` | 空 |

未设 `IVI_NAS_HOST` 时，本机默认瓦片 `http://127.0.0.1:8080/data/hangzhou/{z}/{x}/{y}.png`。路径/风格不同时**必须**显式设 `IVI_TILE_URL`。

### 仅瓦片演示 / 本地 PNG 回退

```powershell
.\scripts\start-tileserver.ps1   # 仓库根 hangzhou .mbtiles → :8080 styles/basic-preview
.\scripts\stop-tileserver.ps1
```

```bat
python scripts\mbtiles-to-xyz.py osm-2020-02-10-v3.11_china_hangzhou.mbtiles -o assets\maps\tiles --clean --min-zoom 12 --max-zoom 14
```

相关脚本：`gen-map-tiles-hangzhou.py`、`gen-gaode-osm-tiles.py`、`gen-amap-style-tiles.py`、`nas-map/make_mbtiles.py`。

### 真 NAS / 真 Photon（可选）

目录可挂到 NAS（例 `/volume1/nas-map/`）：`map/*.mbtiles`、`osrm/*.osrm*`、Photon 索引；compose 或手动 `docker run` 同端口。真 Photon 用 `komoot/photon` 挂数据目录，替换 stub。瓦片若走 `styles/<名>/...`，车机改 `IVI_TILE_URL`。

---

## 板配置（board.env）

复制 `board/mp157/board.env.example` → `/opt/ivi/board.env`（或与 `ivi-shell` 同目录）。`run-ivi-shell.sh` / systemd 加载。

| 变量 | 用途 |
| --- | --- |
| `IVI_ROOT` | 安装根（OTA / 资源） |
| `IVI_LOG_DIR` | 日志目录 |
| `QT_QPA_*` | eglfs / fb / 物理尺寸 / 触控 |
| `IVI_BACKLIGHT_PATH` | 背光 sysfs |
| `IVI_GPS_DEVICE` / `IVI_GPS_BAUD` | NMEA 串口 |
| `IVI_CAMERA_DEVICE` | 相机节点（可选） |
| `IVI_ALSA_DEVICE` / `IVI_ALSA_VOLUME_CONTROL` | 播放与音量 |
| `IVI_WIFI_IFACE` | Wi‑Fi 接口名 |
| `IVI_CARPLAY_AP` | `1` 时 CarPlay SoftAP（需 hostapd）；否则用现有 Wi‑Fi 客户端 |
| `IVI_INPUT_DEVICE` | 方向盘/按键 evdev |
| `IVI_CAN_IFACE` / `IVI_CAN_BITRATE` / `IVI_CAN_ID_*` | SocketCAN |
| `IVI_NAS_HOST` | 导航 NAS/本机导航栈主机；可再覆盖 `IVI_TILE_URL` / `IVI_OSRM_URL` / `IVI_PHOTON_URL` |

换板只改此文件，不改领域代码。

板端配套（`deploy/`）：

| 单元 | 作用 |
| --- | --- |
| `ivi-early-splash.service` | 启动前写 fb 开机图 |
| `ivi-usb-host.service` | OTG → host，GPIO92 VBUS；`enable-usb-host.sh` 推送 |
| `ivi-tf-automount.service` | TF/U 盘 → `/mnt/tf`（exFAT） |
| `ivi-shell.service` | `After=` early-splash；加载 `board.env` |

---

## 应用更新（OTA）

版本文件：`version.json`（`SystemState.appVersion` / `UpdateService.currentVersion`）。

**流程**  
设置 → 填 manifest URL（或环境变量 `IVI_UPDATE_MANIFEST`）→ 检查更新 → 下载 → SHA256 → `tar` 解压合并 → 退出并由 apply 脚本重启（Linux 可 `systemctl restart ivi-shell`）。

**打包侧**

```bash
IVI_UPDATE_BASE_URL=https://example.com/ivi ./scripts/pack-mp157.sh
```

描述字段见 `deploy/update-manifest.example.json`。应用包级升级；重启可用 `apply-update-restart.sh` / `systemctl restart ivi-shell`。

---

## 界面

| 区域 | 说明 |
| --- | --- |
| BootSplash | Skoda 品牌开机动画；板端 early-splash 先占 fb |
| LockScreen | 空闲锁屏 |
| StatusBar | 时钟、城市、天气、温度、预警、媒体 Hub、通知条、链路指示；墨色跟 `darkBackdrop` |
| ClusterNav | 导航激活时仪表条 |
| HomeScreen | `DesktopPager` 分页 + `HomeDock` 拖拽；末页 `WallpaperPage` |
| WallpaperPage | 内置/自定义壁纸选择；`importFrom` 最多 5 张自定义 |
| AppStage | 全屏应用；底条回桌面 |
| WeatherFx | 桌面天气特效 + 日月轨迹 |
| VirtualKeyboard | 拼音软键盘 |
| 配对弹窗 | BlueZ `pairPending` 确认 |
| GlassPanel | 玻璃面板组件 |
| 倒车层 | `CameraService.reverseActive` 时盖住桌面 + 雷达条 |

分辨率默认 **1024×600**；Linux 可全屏。

---

## 构建与运行

**依赖**  
Qt **6.8.3**（MSVC 2022 x64）：Quick、QuickControls2、Network、Gui、Concurrent。Windows：wlanapi / 蓝牙 / MF / setupapi+winusb（AA）；Linux：OpenSSL（carplay）、可选 ALSA。FFmpeg win64 可选。

```bat
cmake --preset windows
cmake --build --preset windows --target ivi-shell
cd build\Debug
ivi-shell.exe
```

同级需有 `apps/`、`feed/`、`wallpapers/`、`media/`、`offline-mfi/`、`version.json`、可选 `maps/`。

板端交叉 / 打包 / 推板：`setup-wsl-mp157.sh`、`build-qt-arm-ya157c.sh`、`build-mp157.sh`、`pack-mp157.sh`、`deploy-mp157.sh`。说明：[docs/STM32MP157-烧写与部署.md](docs/STM32MP157-烧写与部署.md)。

---

## 配置与持久化

| 项 | 存储 |
| --- | --- |
| 壁纸 | QSettings `wallpaper`；自定义图在用户目录，最多 5 |
| 主题 | `autoTheme` / `manualDark` |
| Dock 顺序 | `AppCatalog` |
| CarPlay 蓝牙/Wi‑Fi/USB/`linkMode` | `carplay/*` |
| GPS | `gps/*` |
| 电台收藏 | `radio/favorites` |
| 播客/听书 feed | `podcast/feeds`、`podcast/bookFeeds` |
| 流媒体账号 | `stream/*` |
| 状态栏通知 | `notification/statusBarEnabled` |
| 锁屏超时 | `lockTimeout` |
| 更新 manifest URL | `update/manifestUrl` 或 `IVI_UPDATE_MANIFEST` |
| 板设备路径 / QPA / NAS / SoftAP | `board.env`（非 QSettings） |
| 天气调试 preview | 不持久化 |

---

## 现状说明

可演示 IVI 原型：Shell、多应用、壁纸天气、地图、CarPlay（无线/有线）/AA、电台·播客·听书/流媒体/文件、通知、记录仪/倒车、OTA、early-splash/TF 挂载；**v3 已完成 3+1 分层与 HAL/蓝牙/编排拆分**。非量产；板端 eglfs / SoftAP / 真车 CAN 映射仍待联调；CarPlay/AirPlay **非** Apple 认证；AA **非** Google 认证。

---

## 未来计划（量产车机）

### 阶段 A — 工程内可实施（优先）

| 项 | 现状 | 计划 |
| --- | --- | --- |
| MP157 部署 | toolchain + `deploy-mp157.sh` / board.env / board-probe | 真机 eglfs 联调、Yocto recipe |
| 车身数据 | `SocketCanBus` + 演示 ID；无 CAN 时模拟 | 实车 DBC / 网关映射 |
| 定位与天气 | `GpsSource` + HAL 串口；`IVI_GPS_DEVICE` | 板端 GNSS；可选国内预警 API |
| 板端蓝牙 / CarPlay | Win 原型；Linux OpenSSL MFi + USB iAP + PairAgent；`src/bluetooth` 已独立 | SoftAP/完整会话；HFP 通话 |
| Android Auto | Win AOAP 探测 | 完整会话/视频；复用板端 USB Host |
| 有线 CarPlay VBUS | `ivi-usb-host`（GPIO92）；TF-A 改法已证会砖 | 稳定 Host/供电与会话 |
| 导航 | `nas-map` Tile/Photon stub/OSRM；无车道级 | 合规底图 / 真 Photon / TTS |
| 音频 | `AudioFocus` + `LocalAudioBackend` / `IVI_ALSA_*` | ducking、PipeWire/Pulse |
| 镜像与交付 | 无 Yocto 层 | OpenSTLinux/Yocto recipe |
| 稳定性 | systemd 看门狗 | 崩溃重启、压测 |
| OTA | 应用包 + `apply-update-restart.sh` | 安全启动、A/B |

**建议顺序**：MP157 eglfs 稳定 → 实车 CAN/DBC → BlueZ/CarPlay → AA → 导航 SDK → 量产 OTA。

### 真车控相关概念（CAN / SOME/IP / ISO 26262）

当前 `VehicleState` / `apps/vehicle`：无总线时**本地模拟**；Linux 已接 HAL `SocketCanBus`（演示帧 ID，见 `board.env`）。真车控需 DBC/网关映射。下列为整车电子与功能安全基础。

#### CAN 网关

- 车内各模块通过 **CAN** 交换信号；**网关** 做域间转发与过滤，IVI 一般不直控安全域。
- 量产路径：IVI ↔（以太网/串口/CAN）↔ **网关** ↔ ECU；信号见 **DBC** / ARXML。
- 本仓库：`SocketCanBus` + `IVI_CAN_*` 已可收演示帧；**无** OEM DBC / 网关协议；车辆页按钮仍可改本地状态机。

#### SOME/IP

- **SOME/IP**（Scalable service-Oriented MiddlewarE over IP）是较新的车载通信方式，多跑在**车载以太网**上，以「服务 / 方法 / 事件」暴露能力（例如读车速、设空调温度），而不是只按 CAN 报文 ID 拼字节。
- 相对传统纯 CAN，更偏接口化，便于 IVI、ADAS、域控制器之间扩展；在不少高端车型与 AUTOSAR 自适应平台中常见。
- 与 CAN 的关系：实车往往 **CAN + 以太网/SOME/IP 并存**；IVI 可能只连网关的以太网侧，由网关再桥到 CAN 域。具体以整车架构为准。
- 本仓库现状：未实现 SOME/IP 客户端；量产需按 OEM 服务清单做发现、订阅与调用（并处理权限与诊断）。

#### ISO 26262

- **ISO 26262** 是道路车辆**功能安全**标准，按危害与风险定 **ASIL** 等级（A～D，另有 QM），要求从需求、设计、实现到验证有可追溯证据。
- **刹车、转向、气囊**等安全相关功能 ASIL 高，禁止娱乐主机随意下发控制；IVI 侧错误不得导致不可接受的整车风险。
- 屏上控**空调、座椅、氛围灯、车窗**等通常 ASIL 要求较低（多为 QM 或低 ASIL），但仍需按 OEM 安全概念划分：哪些信号只读、哪些可写、失败时默认态、与网关鉴权如何配合。
- 阶段 C 中的「ISO 26262」指量产时要补齐安全相关显示与控制的证据链，而非本原型已具备认证。
- 本仓库现状：无功能安全流程与安全机制；演示页的车控**不得**当作实车安全控制使用。

#### 与本项目的对应关系

| 概念 | 本项目现状 | 量产方向 |
| --- | --- | --- |
| CAN / 网关 | `SocketCanBus` + 演示 ID；无 DBC | 实车 DBC / 网关；方向盘键 / 倒车灯 / 雷达 |
| SOME/IP | 无 | 按 OEM 服务接口订阅车况、下发舒适域指令 |
| ISO 26262 | 无 | 安全分析与 ASIL；IVI 仅控允许信号 |

量产协议优先级、原理、接车打通与 **2018 款柯迪亚克（MQB）硬件型号** 见：[docs/量产车机协议-柯迪亚克2018.md](docs/量产车机协议-柯迪亚克2018.md)。

### 阶段 B — 周期长

| 项 | 说明 |
| --- | --- |
| CarPlay 认证 | 正式 MFi / USB Host |
| Android Auto 认证 | Google 认证与完整协议 |
| 语音 | TTS/ASR SDK |
| 多屏 / 副驾 | DRM 多路输出 |

### 阶段 C — OEM / 实验室

| 项 | 说明 |
| --- | --- |
| ISO 26262 | 安全相关显示证据 |
| R155/R156、国标 | 安全启动、备案 |
| 无线电 / 蓝牙认证 | SRRC、CCC 等 |
| 地图与数据合规 | 审图号、隐私 |

### 当前模拟 / 占位（上板后需接真能力）

桌面可点的「演示 / 模拟」只验证 UI 与状态机，**不等于**量产功能。上板后按下列项替换为真实实现：

| 模块 | 现状（假 / 演示） | 上板后 |
| --- | --- | --- |
| 导航 | 有 NAS 时 OSRM 真路线；无 NAS 时演示步骤；`ClusterNav` 跟 `NavSession` | 板端 GNSS + TTS；POI 质量依赖 Photon 数据 |
| 电话 | `CallSession` + `apps/phone` UI 模拟拨打/接听 | HFP / ofono / 蓝牙通话实链 |
| 收音 | `RadioSession` 网络电台拉流，非 AM/FM | 硬件 Tuner 或保留网络电台并接天线方案 |
| 车身联动 | 模拟或 `SocketCanBus` 演示帧；R 档触发倒车（Orchestrator） | 实车 DBC；方向盘键、倒车灯/雷达 |
| 倒车雷达叠加 | `parkRl/Rcl/Rcr/Rr` 正弦演示条 | 超声波 / APA 实数据 |
| Android Auto | AOAP 探测；`startDemo` / `IVI_AA_DEMO` 假全屏 | USB Host + TLS/视频完整会话 |
| CarPlay / 板端 | Win 主机可用；Linux MFi + USB iAP + PairAgent + `ivi-usb-host` 已接；SoftAP/完整无线会话仍薄 | SoftAP + 会话打通 |
| GPS | demo 位或 `IVI_GPS_DEVICE` NMEA（HAL） | 板端 GNSS |
| 摄像头 | HAL `CameraCapture`；无设备 demoMode | V4L2 实摄像头 |
| 本地媒体 | `media/` 演示 WAV/AVI；非完整 USB/SD 库 | 扫描外置存储；编解码与音频路由 |
| 语音 | 无 | TTS/ASR（阶段 B） |
| CarLife | 无 | 按需再接 |

入口提示：`apps/androidauto`「演示投影」、车辆页切 **R**（倒车+雷达条）、地图搜点后「开始导航」（OSRM 或演示引导 + 仪表条）。

---

## 与 CarPlay / MP157 的关系

Shell/HMI + `src/composition` 编排；协议在 `src/carplay/`、`src/androidauto/`；通用蓝牙 `src/bluetooth/`；板 IO `src/hal/` + `board/mp157/`。量产认证、USB Host、BlueZ、rootfs 见阶段 A/B/C 与 [docs/STM32MP157-烧写与部署.md](docs/STM32MP157-烧写与部署.md)。
