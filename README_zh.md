# gnome-tailscale-novnc

[English](./README.md) | 简体中文

通过 **Tailscale Serve + noVNC** 在任意浏览器中远程访问 Linux GNOME（支持 Wayland / X11）桌面——自动 HTTPS/WSS 加密、不暴露任何公网端口、自带精简工具栏，并配置 `systemd --user` 开机自启。

## 架构说明

```text
浏览器（同一 Tailnet 下的电脑 / 手机）
   │  HTTPS / WSS（Tailscale 自动证书，仅限 Tailnet 内访问）
   ▼
Tailscale Serve  https://<节点名>.<tailnet>.ts.net:10443
   │  反向代理 -> http://127.0.0.1:6080
   ▼
websockify + noVNC  （systemd --user: remote-desktop-novnc.service）
   │  WebSocket -> 本机 VNC (127.0.0.1:5900)
   ▼
GNOME Remote Desktop  （systemd --user: gnome-remote-desktop.service）
```

## 特性

- **原生支持 Wayland**：直接使用 GNOME 自带的 `gnome-remote-desktop` VNC 后端，无需切换 X11 或折腾 `x11vnc`。
- **默认内网隔离 + HTTPS**：`websockify` 仅监听 `127.0.0.1:6080`，由 `tailscale serve` 自动签发证书并仅向你的 Tailnet 设备开放。
- **清爽网页外壳（`web/index.html`）**：在 noVNC 之上提供「自适应缩放 / 1:1 原尺寸 / 重新连接 / 全屏 / 修改密码」工具栏，密码仅保存在当前标签页的 `sessionStorage` 中。
- **一键安装与卸载**：`install.sh` 和 `uninstall.sh` 自动完成 noVNC 下载、`venv` + `websockify` 安装、`grdctl` 配置、`systemd --user` 服务注册及 `tailscale serve` 映射。

## 环境要求

- 运行 **GNOME** 桌面且自带 `gnome-remote-desktop`（`grdctl`）的 Linux 系统（已在 Ubuntu Wayland 桌面实测）
- `python3` 与 `venv`（Debian/Ubuntu 如缺失可先安装 `sudo apt install python3-venv`）
- `curl`、`tar`、`systemd --user`
- 已安装并登录 [Tailscale](https://tailscale.com/)，且在 Tailscale 控制台开启了 **MagicDNS** 与 **HTTPS Certificates**（`tailscale serve` 依赖项）

## 快速开始

```bash
git clone https://github.com/fulei1232/gnome-tailscale-novnc.git
cd gnome-tailscale-novnc
./install.sh
```

如果本机尚未设置 GNOME VNC 密码，安装脚本会交互式提示设置（注意标准 VNC 认证密码最多生效 **8 位**）。

安装完成后，在已登录同一 Tailscale 账号的手机或电脑浏览器中打开 `tailscale serve status` 输出的地址即可：

```text
https://<节点名>.<tailnet>.ts.net:10443/
```

本机自测可直接打开 `http://127.0.0.1:6080/`。

### 可选参数

```text
./install.sh [OPTIONS]
  --install-dir DIR      安装目录（默认：$HOME/remote-desktop）
  --novnc-version VER    noVNC 版本（默认：1.5.0）
  --novnc-port PORT      本地 websockify 端口（默认：6080）
  --vnc-port PORT        本地 GNOME VNC 端口（默认：5900）
  --https-port PORT      Tailscale Serve HTTPS 端口（默认：10443）
  --skip-grd             跳过 grdctl VNC 配置
  --skip-tailscale       跳过 tailscale serve 配置
```

## 常用运维命令

查看服务状态与当前 VNC 密码：

```bash
grdctl status --show-credentials
systemctl --user status gnome-remote-desktop remote-desktop-novnc
tailscale serve status
```

修改 VNC 密码（标准 VNC 最多 8 位）：

```bash
grdctl vnc set-password <新密码>
```

重启远程桌面服务：

```bash
systemctl --user restart gnome-remote-desktop remote-desktop-novnc
```

## 常见问题排查

### 1. 提示 `New connection has been rejected with reason: password check failed`
- 这里需要的是 **GNOME 远程桌面的 VNC 密码**，不一定是 Ubuntu 登录密码。
- 标准 VNC 协议密码最多只认 **8 位**。可用 `grdctl status --show-credentials` 查看，或用 `grdctl vnc set-password <新密码>` 重设。
- 网页会把上次输入的密码缓存在 `sessionStorage` 里，改完密码后请点顶栏的 **Change Password** 重新输入，不要直接点 **Reconnect**。

### 2. 本机能连，但另一台电脑提示 `Failed to connect to server`
- `gnome-remote-desktop` 同一时间只允许 **1 个活跃 VNC 连接**（日志会出现 `Refusing new VNC connection: already an active session`）。
- 先关掉前一台设备（包括本机 `http://127.0.0.1:6080/` 测试页）的浏览器标签，再在另一台设备点击 **Reconnect**。
- 如仍有残留会话，重启服务释放连接即可：
  ```bash
  systemctl --user restart gnome-remote-desktop
  ```

### 3. 锁屏或未登录桌面时黑屏 / 连不上
- GNOME Remote Desktop 的用户级 VNC 依赖已解锁的桌面会话，锁屏状态下可能会断开或无法接入。

### 4. `tailscale serve` 提示权限不足
- 一次性授予当前用户 operator 权限，或改用 `sudo` 执行：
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
