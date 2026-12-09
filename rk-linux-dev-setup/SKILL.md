---
name: rk-linux-dev-setup
description: Set up a complete Rockchip (RK3588/RK3576/RK3568/RK3566) 64-bit ARM Linux development environment on Windows 11, including BOTH (1) WSL2 + VS Code aarch64 CMake/Ninja cross-compilation for applications and (2) Docker Ubuntu 22.04 container for Rockchip Linux BSP/Kernel/U-Boot/Buildroot SDK builds. Use when setting up a new Windows PC for Rockchip Linux/AIoT development or migrating this dual-mode RK dev environment.
---

# Rockchip (RK3588 / RK3566) 双模式 Linux 开发环境搭建指南

本 Skill 用于在新 Windows 11 电脑上一键复现瑞芯微（RK3588 / RK3576 / RK3568 / RK3566）64 位 ARM Linux 开发环境，包含经过实测验证的**两种互补编译方式**：

1. **方式一：WSL2 + VS Code 应用层交叉编译环境**（GCC 15/最新，`Ctrl+Shift+B` 一键编 CMake/C++ 应用、轻量内核测试）
2. **方式二：Docker Ubuntu 22.04 底层系统编译环境**（GCC 11.4 + glibc 2.35，编译完整 Rockchip 原厂 SDK、U-Boot、Kernel 5.10/6.1、Buildroot，与开发板系统库兼容性最佳）

---

## 一、前置检查（防爆 C 盘）

在执行安装前，务必先检查本机磁盘空间、WSL2、Docker Desktop 与 VS Code 状态：

```powershell
Get-PSDrive -PSProvider FileSystem | Select-Object Name, @{N='FreeGB';E={[math]::Round($_.Free/1GB,1)}}
wsl -l -v
docker --version
code --version
```

**关键原则**：
- 若 C 盘剩余空间紧张（例如 < 40 GB），**严禁**把 RK SDK 源码、Docker 镜像数据或编译产物放在 C 盘；
- 统一将工作区建在非系统盘（如 `D:\rk3588_dev`），并在 **Docker Desktop → Settings → Resources → Advanced → Disk image location** 将镜像存储路径改到 `D:\DockerData`。

---

## 二、创建目录结构

在数据盘（默认 `D:\rk3588_dev`）创建标准化工作区：

```powershell
New-Item -ItemType Directory -Force -Path `
  "D:\rk3588_dev\projects\hello_rk_arm64\src", `
  "D:\rk3588_dev\projects\hello_rk_arm64\.vscode", `
  "D:\rk3588_dev\linux_sdk\src", `
  "D:\rk3588_dev\models", `
  "D:\rk3588_dev\tools" | Out-Null
```

---

## 三、方式一：搭建 WSL2 + VS Code 应用层交叉编译环境

### 1. 安装 VS Code 远程开发扩展
```powershell
code --install-extension ms-vscode-remote.remote-wsl --install-extension ms-vscode-remote.remote-ssh
```
（并确保已安装 `ms-vscode.cpptools`、`ms-vscode.cmake-tools`、`ms-python.python`。）

### 2. 在 WSL2 Ubuntu 中安装交叉编译与内核基础工具
若尚未安装 WSL Ubuntu，先执行 `wsl --install -d Ubuntu`。然后安装工具链并清理 `apt` 缓存以节省 C 盘空间：

```powershell
wsl -d Ubuntu -u root -- bash -c "export DEBIAN_FRONTEND=noninteractive && apt-get update && apt-get install -y --no-install-recommends build-essential cmake ninja-build pkg-config gcc-aarch64-linux-gnu g++-aarch64-linux-gnu gdb-multiarch device-tree-compiler file python3-venv python3-pip bison flex libssl-dev libelf-dev libncurses-dev bc cpio unzip rsync kmod lz4 zstd u-boot-tools python-is-python3 git-lfs gawk texinfo chrpath diffstat && apt-get clean && rm -rf /var/lib/apt/lists/*"
```

### 3. 部署 CMake 交叉编译示例工程与 VS Code 配置
- 将本 Skill 目录 `resources/toolchain-aarch64.cmake` 复制到 `D:\rk3588_dev\projects\hello_rk_arm64\toolchain-aarch64.cmake`。
- 创建 `CMakeLists.txt`、`src/main.cpp`、`.vscode/c_cpp_properties.json`（`compilerPath: "/usr/bin/aarch64-linux-gnu-g++"`，`intelliSenseMode: "linux-gcc-arm64"`）和 `.vscode/tasks.json`（默认任务调用 `cmake -B build -G Ninja -DCMAKE_EXPORT_COMPILE_COMMANDS=ON -DCMAKE_TOOLCHAIN_FILE=toolchain-aarch64.cmake` 与 `cmake --build build`）。
- 用 VS Code 以 WSL 模式打开并验证：
  ```powershell
  code --remote wsl+Ubuntu /mnt/d/rk3588_dev/projects/hello_rk_arm64
  ```
- 编译校验命令：
  ```bash
  cd /mnt/d/rk3588_dev/projects/hello_rk_arm64
  cmake -B build -G Ninja -DCMAKE_TOOLCHAIN_FILE=toolchain-aarch64.cmake
  cmake --build build && file build/hello_rk_arm64
  ```
  输出应包含 `ELF 64-bit LSB pie executable, ARM aarch64`。

### 4. glibc 兼容性提醒
如果 WSL2 的 Ubuntu 版本较新（如 24.04/26.04，glibc 较高），动态编译的二进制在较老的 Debian/Buildroot 开发板上可能报 `GLIBC_2.xx not found`：
- 临时/独立小程序可在 CMake 中加 `-static` 静态链接；
- 正式发布或动态链接大项目，请使用**方式二（Docker Ubuntu 22.04）**编译。

---

## 四、方式二：搭建 Docker Ubuntu 22.04 底层系统（BSP/SDK）编译环境

### 1. 开启 NTFS 目录区分大小写（编译 Linux 内核必做）
Windows 盘符默认不区分大小写，解压 Linux 内核源码会报文件名冲突。**必须以管理员身份运行 PowerShell** 执行：

```powershell
fsutil.exe file setCaseSensitiveInfo "D:\rk3588_dev\linux_sdk\src" enable
fsutil.exe file queryCaseSensitiveInfo "D:\rk3588_dev\linux_sdk\src"
```

### 2. 部署 Docker 编译模板与启动脚本
将本 Skill 目录 `resources/` 下的两个文件复制到 `D:\rk3588_dev\linux_sdk\`：
- `resources/Dockerfile.rk_ubuntu2204` → `D:\rk3588_dev\linux_sdk\Dockerfile.rk_ubuntu2204`
- `resources/enter_rk_sdk_docker.ps1` → `D:\rk3588_dev\linux_sdk\enter_rk_sdk_docker.ps1`

> [!IMPORTANT]
> Ubuntu 22.04 中 `gcc-multilib`/`g++-multilib` 与 `gcc-aarch64-linux-gnu` 存在包冲突，本模板已移除 `multilib`，可无冲突构建 `rk-bsp-ubuntu2204:latest`。

### 3. 构建镜像并验证进入容器
确保 Docker Desktop 已启动，执行：

```powershell
powershell -ExecutionPolicy Bypass -File D:\rk3588_dev\linux_sdk\enter_rk_sdk_docker.ps1
```

首次运行会自动构建 `rk-bsp-ubuntu2204:latest`（Ubuntu 22.04.5 + GCC 11.4 + DTC + mkimage），之后每次 1 秒进入 `/work`（映射 `D:\rk3588_dev\linux_sdk\src`）。

### 4. 容器内验证命令
进入 `/work` 后执行单行交叉编译测试：

```bash
cd /work && echo '#include <stdio.h>' > test_rk.c && echo 'int main() { puts("Hello RK3588 from Docker!"); return 0; }' >> test_rk.c && aarch64-linux-gnu-gcc test_rk.c -o test_rk && file test_rk
```

### 5. 编译完整瑞芯微 SDK / 内核
将厂商 SDK 解压至 `D:\rk3588_dev\linux_sdk\src\rk_sdk` 后，在容器内执行：

```bash
cd /work/rk_sdk
./build.sh lunch
./build.sh all
```

---

## 五、两种方式的选用原则

| 场景 | 推荐方式 | 原因 |
| --- | --- | --- |
| 日常 C++/CMake 业务开发、代码补全 | **方式一（WSL2 + VS Code）** | 响应快、`Ctrl+Shift+B` 一键编译、IDE 体验最佳 |
| 瑞芯微原厂完整 SDK（U-Boot/Kernel/Buildroot） | **方式二（Docker Ubuntu 22.04）** | GCC 11.4 与旧内核兼容性最好 |
| 正式给开发板编动态链接程序 | **方式二（Docker Ubuntu 22.04）** | glibc 2.35 与主流板卡 Debian/Ubuntu 匹配，不报 `GLIBC` 版本错误 |

---

## 六、安装烧录环境与烧录工具（Windows 端）

1. **安装 ADB / Fastboot（`Google.PlatformTools`）**
   ```powershell
   winget install --id Google.PlatformTools --exact --accept-package-agreements --accept-source-agreements --location "D:\rk3588_dev\tools\platform-tools"
   ```
   用于开发板开机后的 `adb push` 传应用、`adb shell` 调试。

2. **下载瑞芯微官方驱动与烧录工具（至 `D:\rk3588_dev\tools\`）**
   ```powershell
   $toolsDir = "D:\rk3588_dev\tools"
   Invoke-WebRequest -Uri "https://dl.radxa.com/tools/windows/DriverAssitant.zip" -OutFile "$toolsDir\DriverAssitant.zip" -UseBasicParsing
   Invoke-WebRequest -Uri "https://dl.radxa.com/tools/windows/RKDevTool_Release.zip" -OutFile "$toolsDir\RKDevTool_Release.zip" -UseBasicParsing
   Expand-Archive -Path "$toolsDir\DriverAssitant.zip" -DestinationPath "$toolsDir\DriverAssitant" -Force
   Expand-Archive -Path "$toolsDir\RKDevTool_Release.zip" -DestinationPath "$toolsDir\RKDevTool" -Force
   ```
   - **驱动安装（必做）**：右键以**管理员身份**运行 `DriverInstall.exe`，点击 **“驱动安装”**（若曾装过旧版，先点“驱动卸载”再点“驱动安装”）。
   - **烧录工具**：运行 `RKDevTool.exe`。

---

## 七、编译产物与烧录/运行全流程

### 1. 应用层产物（`hello_rk_arm64` / `test_rk` 等 `ARM aarch64` ELF）
无需刷机，板子开机后直接推送运行：
- **网线/Wi-Fi (`scp`)**：
  ```bash
  scp build/hello_rk_arm64 root@<开发板IP>:/root/
  ssh root@<开发板IP> "chmod +x /root/hello_rk_arm64 && /root/hello_rk_arm64"
  ```
- **Type-C 线 (`adb`)**：
  ```bash
  adb push build/hello_rk_arm64 /userdata/
  adb shell /userdata/hello_rk_arm64
  ```

### 2. 底层系统产物（SDK `rockdev/` 目录）
- `update.img`：完整系统升级包（含全部分区，整机刷机用）
- `boot.img`：Linux 内核（`Image`）+ 设备树（`.dtb`）打包镜像（改驱动/设备树时局部刷写）
- `uboot.img` / `rootfs.img` / `MiniLoaderAll.bin`：U-Boot、根文件系统与底层 Loader

### 3. RKDevTool 烧录步骤与串口调试
1. **进入烧录模式**（Type-C 线连开发板 **OTG 口**）：
   - **Loader 模式**：按住 `Recovery` 键不放 → 上电/按复位键 → 2 秒后松手，工具底部显示 `发现一个 LOADER 设备`。
   - **Maskrom 模式（救砖/空片）**：按住 `Maskrom` 键或短接触点上电，显示 `发现一个 MASKROM 设备`。
2. **执行烧录**：
   - **整包刷机**：切到 **“升级固件”** 页 → 点 **“固件”** 选 `update.img` → 点 **“升级”**。
   - **局部刷内核/设备树**：切到 **“下载镜像”** 页 → 仅勾选 `boot` 行指向新 `boot.img` → 点 **“执行”**。
3. **Debug 串口调试**：RK3588 / RK3566 默认串口波特率通常为 **1500000（1.5Mbps）**，建议使用 **CP2102N / FT232 / CH343** 模块配合 MobaXterm/Tabby 查看启动日志。


