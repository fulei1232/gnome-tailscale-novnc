# gnome-tailscale-novnc

[English](./README.md) | 简体中文

通过 **Tailscale Serve + noVNC** 在任意浏览器中远程访问 Linux GNOME（Wayland / X11）桌面——自动 HTTPS/WSS 加密、不暴露任何公网端口，支持 **双屏前端单屏裁剪瞬切** 以及同一网址一键切换 **独立后台虚拟桌面（隐私屏模式）**。

## 架构说明

```text
浏览器（同一 Tailnet 下的电脑 / 手机）
   │  HTTPS / WSS（Tailscale 自动证书，仅限 Tailnet 内访问）
   ▼
Tailscale Serve  https://<节点名>.<tailnet>.ts.net:10443
   │  反向代理 -> http://127.0.0.1:6080
   ▼
websockify + noVNC  （单端口 TokenFile 路由）
   ├── ?token=physical ──▶ 127.0.0.1:5900  GNOME 物理桌面（支持前端单屏裁剪切换）
   └── ?token=virtual  ──▶ 127.0.0.1:5901  TigerVNC 独立后台虚拟桌面（隐私模式）
```

## 特性

- **原生支持 Wayland 物理桌面**：直接使用 GNOME 自带的 `gnome-remote-desktop` VNC 后端，无需切换 X11。
- **前端单屏裁剪切换（0 毫秒免重连）**：前端直连 noVNC `RFB` 模块，通过 `export-monitors.py` 读取 GNOME `DisplayConfig` 的各屏幕坐标（缺省时对超宽双屏自动按左/右平分），顶栏一键在 **All / Screen 1 / Screen 2** 之间瞬切，鼠标点击与滚轮坐标保持像素级精准。
- **独立后台虚拟桌面（隐私屏模式，`--with-virtual`）**：运行隔离的 `Xtigervnc` + 独立 `dbus-run-session`（清除 `WAYLAND_DISPLAY` / `DBUS_SESSION_BUS_ADDRESS`，避免窗口串屏到物理显示器）。本机物理显示器完全看不到操作画面，且本机锁屏时照常可用，分辨率随浏览器窗口自动适配。
- **默认内网隔离 + HTTPS**：`websockify` 仅监听 `127.0.0.1:6080`，由 `tailscale serve` 自动签发 HTTPS 证书并仅对你的 Tailnet 内设备开放。

## 环境要求

- 运行 **GNOME** 桌面且自带 `gnome-remote-desktop`（`grdctl`）的 Linux 系统（已在 Ubuntu Wayland 双屏桌面实测）
- `python3` 与 `venv`（Debian/Ubuntu 如缺失可先安装 `sudo apt install python3-venv`）
- `curl`、`tar`、`systemd --user`
- 已安装并登录 [Tailscale](https://tailscale.com/)，且在 Tailscale 控制台开启 **MagicDNS** 与 **HTTPS Certificates**
- *（可选，开启隐私虚拟桌面所需）*：
  ```bash
  sudo apt update && sudo apt install -y tigervnc-standalone-server tigervnc-common xfce4 dbus-x11
  ```

## 快速开始

### 标准安装（物理桌面 + 前端双屏单屏裁剪）

```bash
git clone https://github.com/fulei1232/gnome-tailscale-novnc.git
cd gnome-tailscale-novnc
./install.sh
```

### 同时开启独立后台虚拟桌面（隐私屏模式）

```bash
sudo apt update && sudo apt install -y tigervnc-standalone-server tigervnc-common xfce4 dbus-x11
./install.sh --with-virtual
```

安装过程中：
- 如尚未设置 GNOME VNC 密码，脚本会提示设置（标准 VNC 认证最多生效 **8 位**）。
- 启用 `--with-virtual` 且 `~/.vnc/passwd` 不存在时，脚本会调用 `vncpasswd` 让你设置虚拟桌面密码。

安装完成后，在已登录同一 Tailscale 账号的设备上打开 `tailscale serve status` 显示的地址：

```text
https://<节点名>.<tailnet>.ts.net:10443/
```

网页顶栏可直接切换：
- **Physical（物理桌面）** / **Privacy Virtual（隐私虚拟桌面）**
- **All / Screen 1 / Screen 2**（物理多屏时自动显示）
- **Fit（自适应） / 1:1**、**Reconnect**、**Fullscreen**、**Password**

### 可选参数

```text
./install.sh [OPTIONS]
  --install-dir DIR        安装目录（默认：$HOME/remote-desktop）
  --novnc-version VER      noVNC 版本（默认：1.5.0）
  --novnc-port PORT        本地 websockify 端口（默认：6080）
  --vnc-port PORT          本地 GNOME VNC 端口（默认：5900）
  --https-port PORT        Tailscale Serve HTTPS 端口（默认：10443）
  --with-virtual           启用独立后台虚拟桌面（TigerVNC）
  --virtual-display NUM    虚拟桌面 X 显示编号（默认：1）
  --virtual-port PORT      虚拟桌面本地 VNC 端口（默认：5901）
  --virtual-geometry WxH   虚拟桌面初始分辨率（默认：1920x1080）
  --skip-grd               跳过 grdctl VNC 配置
  --skip-tailscale         跳过 tailscale serve 配置
```

## 常用运维命令

调整物理显示器排列或分辨率后，刷新 `monitors.json`：

```bash
python3 ~/remote-desktop/export-monitors.py ~/remote-desktop/monitors.json
```

查看服务状态与当前密码：

```bash
grdctl status --show-credentials
systemctl --user status gnome-remote-desktop remote-desktop-novnc remote-desktop-virtual
tailscale serve status
```

修改密码：

```bash
grdctl vnc set-password <新密码>   # 物理 GNOME 桌面（最多 8 位）
vncpasswd                         # 隐私虚拟桌面（~/.vnc/passwd）
```

## 常见问题排查

### 1. 提示 `password check failed`
- 物理桌面用的是 **GNOME 远程桌面 VNC 密码**（最多 8 位），不一定是 Ubuntu 登录密码；隐私虚拟桌面用的是 `vncpasswd` 设置的 `~/.vnc/passwd`。
- 点顶栏 **Password** 清除 `sessionStorage` 缓存后重新输入。

### 2. 本机能连，但另一台电脑连接物理桌面失败
- `gnome-remote-desktop` 同一时间只允许 **1 个活跃 VNC 连接**（日志报 `Refusing new VNC connection: already an active session`）。
- 关掉其他设备或本机测试标签页后再点 **Reconnect**，或重启释放旧会话：
  ```bash
  systemctl --user restart gnome-remote-desktop
  ```
- **隐私虚拟桌面**（`Xtigervnc -AlwaysShared`）不受单连接和物理锁屏限制。

### 3. `tailscale serve` 提示权限不足
```bash
sudo tailscale set --operator=$USER
tailscale serve --bg --https=10443 http://127.0.0.1:6080
```

## 卸载

```bash
./uninstall.sh          # 停止并移除 systemd 用户服务与 Tailscale Serve 映射
./uninstall.sh --purge  # 同时删除 $HOME/remote-desktop 目录
```

## 开源协议

MIT，详见 [LICENSE](./LICENSE)。安装时下载的第三方组件（[noVNC](https://github.com/novnc/noVNC)、[websockify](https://github.com/novnc/websockify)）各自遵循其原有协议。
