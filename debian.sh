#!/bin/bash

# 确保以 root 权限运行
if [ "$EUID" -ne 0 ]; then
  echo "❌ 请以 root 权限运行此脚本 (sudo su)"
  exit 1
fi

set -e # 遇到错误停止执行

echo "--- 1. 检查并安装基础依赖 ---"
for pkg in curl gnupg2 git wget; do
    if ! command -v $pkg &> /dev/null; then
        echo "正在安装 $pkg..."
        apt update && apt install -y $pkg
    else
        echo "✅ $pkg 已安装，跳过。"
    fi
done

echo "--- 2. 安装 ZeroTier One ---"
if ! command -v zerotier-cli &> /dev/null; then
    echo "正在安装 ZeroTier..."
    curl -s https://install.zerotier.com | bash
else
    echo "✅ ZeroTier 已安装，跳过。"
fi

echo "--- 3. 安装 ztncui (控制面板) ---"
if ! systemctl is-active --quiet ztncui; then
    echo "正在下载并安装 ztncui..."
    # 自动获取最新版本链接或使用稳定版
    ZTNCUI_DEB="ztncui_0.8.14_amd64.deb"
    if [ ! -f "$ZTNCUI_DEB" ]; then
        wget https://s3-us-west-1.amazonaws.com/key-networks/deb/ztncui/1/x86_64/$ZTNCUI_DEB
    fi
    apt install -y ./"$ZTNCUI_DEB"
    systemctl enable ztncui
    systemctl start ztncui
    rm -f "$ZTNCUI_DEB"
else
    echo "✅ ztncui 服务已在运行，跳过安装。"
fi

echo "--- 4. 配置 Moon 服务器 ---"
MOON_DIR="/var/lib/zerotier-one/moons.d"
if [ ! -d "$MOON_DIR" ] || [ -z "$(ls -A $MOON_DIR)" ]; then
    echo "正在生成 Moon 配置文件..."
    cd /var/lib/zerotier-one

    # 初始化 moons.json
    zerotier-idtool initmoon identity.public > moons.json

    # 获取公网 IP (优先使用 API，失败则提示)
    PUBLIC_IP=$(curl -s https://api.ipify.org || echo "YOUR_SERVER_IP")

    if [ "$PUBLIC_IP" == "YOUR_SERVER_IP" ]; then
        echo "⚠️ 无法自动获取公网 IP，请手动编辑 moons.json 中的 stableEndpoints。"
    fi

    # 修改端口配置 (默认 9993)
    sed -i 's/"stableEndpoints": \[\]/"stableEndpoints": ["'"$PUBLIC_IP"'\/9993"]/g' moons.json

    # 生成签名文件并移动到 moons.d
    zerotier-idtool genmoon moons.json
    mkdir -p moons.d
    mv 000000*.moon moons.d/

    echo "重启 ZeroTier 以应用 Moon 配置..."
    systemctl restart zerotier-one
else
    echo "✅ Moon 节点配置已存在，跳过生成。"
fi

# 获取信息用于最后展示
MOON_ID=$(zerotier-cli info | cut -d " " -f 3)
LOCAL_IP=$(hostname -I | awk '{print $1}')

echo "------------------------------------------------"
echo "🎉 检查与安装流程结束！"
echo "------------------------------------------------"
echo "📍 ztncui 面板: http://$LOCAL_IP:3443"
echo "🔑 默认账号: admin / password"
echo "🌙 Moon ID: $MOON_ID"
echo "💡 客户端加入 Moon 命令: zerotier-cli orbit $MOON_ID $MOON_ID"
echo "------------------------------------------------"
