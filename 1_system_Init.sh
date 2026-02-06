#!/bin/bash

# ====================================================
#  Ubuntu VPS 全自動初始設定 (參數版 + Docker)
#  用法: sudo ./script.sh -u <user> -p <pass> [-P <port>]
# ====================================================

# --- 顏色設定 ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

# --- 檢查 Root 權限 ---
if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}錯誤：請使用 root 權限執行此腳本！${NC}"
  exit 1
fi

# --- 預設參數 ---
SSH_PORT=22

# --- 解析命令列參數 (getopts) ---
usage() {
    echo -e "${YELLOW}使用說明:${NC}"
    echo -e "  sudo $0 -u <使用者名稱> -p <密碼> [-P <SSH Port>]"
    echo -e "${YELLOW}範例:${NC}"
    echo -e "  sudo $0 -u jarvis -p 'MySecretPass123' -P 2222"
    exit 1
}

while getopts "u:p:P:" opt; do
  case $opt in
    u) NEW_USER="$OPTARG" ;;
    p) NEW_PASS="$OPTARG" ;;
    P) SSH_PORT="$OPTARG" ;;
    *) usage ;;
  esac
done

# --- 驗證必要參數 ---
if [ -z "$NEW_USER" ] || [ -z "$NEW_PASS" ]; then
    echo -e "${RED}錯誤：缺少必要參數！${NC}"
    usage
fi

echo -e "${CYAN}=============================================${NC}"
echo -e "${CYAN}   VPS 全自動部署 (參數模式) Starting...    ${NC}"
echo -e "${CYAN}=============================================${NC}"
echo -e "目標使用者: ${GREEN}$NEW_USER${NC}"
echo -e "SSH Port:   ${GREEN}$SSH_PORT${NC}"
echo -e "正在背景執行，請稍候..."

# --- 1. 系統更新 ---
echo -e "\n${YELLOW}[1/6] 更新系統與安裝基礎套件...${NC}"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq && apt-get upgrade -y -qq
apt-get install -y -qq ufw fail2ban unattended-upgrades sudo vim curl wget ca-certificates gnupg

# --- 2. 建立新使用者 ---
echo -e "\n${YELLOW}[2/6] 建立新使用者: $NEW_USER ...${NC}"
# 建立使用者 (如果不存在)
if id "$NEW_USER" &>/dev/null; then
    echo "使用者 $NEW_USER 已存在，跳過建立。"
else
    adduser --disabled-password --gecos "" "$NEW_USER"
fi

# 設定密碼
echo "$NEW_USER:$NEW_PASS" | chpasswd
# 加入 sudo 群組
usermod -aG sudo "$NEW_USER"

# 複製 SSH Key (如果有)
if [ -f /root/.ssh/authorized_keys ]; then
    echo "複製 SSH Key..."
    mkdir -p "/home/$NEW_USER/.ssh"
    cp /root/.ssh/authorized_keys "/home/$NEW_USER/.ssh/"
    chown -R "$NEW_USER:$NEW_USER" "/home/$NEW_USER/.ssh"
    chmod 700 "/home/$NEW_USER/.ssh"
    chmod 600 "/home/$NEW_USER/.ssh/authorized_keys"
fi

# --- 3. SSH 加固設定 ---
echo -e "\n${YELLOW}[3/6] 設定 SSH...${NC}"
SSH_CONFIG="/etc/ssh/sshd_config"
cp "$SSH_CONFIG" "$SSH_CONFIG.bak"

# 如果指定了非 22 Port
if [ "$SSH_PORT" != "22" ]; then
    sed -i '/^#Port/d' "$SSH_CONFIG"
    sed -i '/^Port/d' "$SSH_CONFIG"
    echo "Port $SSH_PORT" >> "$SSH_CONFIG"
fi

sed -i 's/^PermitRootLogin.*/PermitRootLogin no/' "$SSH_CONFIG"
sed -i 's/^PermitEmptyPasswords.*/PermitEmptyPasswords no/' "$SSH_CONFIG"
# 保持密碼驗證開啟 (避免自動化部署後進不去)
sed -i 's/^PasswordAuthentication.*/PasswordAuthentication yes/' "$SSH_CONFIG"

# --- 4. 設定防火牆 (UFW) ---
echo -e "\n${YELLOW}[4/6] 設定防火牆 UFW...${NC}"
ufw --force reset > /dev/null
ufw default deny incoming
ufw default allow outgoing
ufw allow "$SSH_PORT"/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

# --- 5. 設定 Fail2Ban ---
echo -e "\n${YELLOW}[5/6] 設定 Fail2Ban...${NC}"
cat <<EOF > /etc/fail2ban/jail.local
[DEFAULT]
bantime  = 1h
findtime = 10m
maxretry = 5

[sshd]
enabled = true
port    = $SSH_PORT
logpath = %(sshd_log)s
backend = %(sshd_backend)s
EOF
systemctl restart fail2ban
systemctl restart sshd

# --- 6. 安裝 Docker & Docker Compose ---
echo -e "\n${YELLOW}[6/6] 安裝 Docker...${NC}"

# 匯入 Key
install -m 0755 -d /etc/apt/keyrings
if [ -f /etc/apt/keyrings/docker.gpg ]; then rm /etc/apt/keyrings/docker.gpg; fi
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
chmod a+r /etc/apt/keyrings/docker.gpg

# 加入 Repo
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
  $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
  tee /etc/apt/sources.list.d/docker.list > /dev/null

# 安裝
apt-get update -qq
apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 加入 Docker 群組
usermod -aG docker "$NEW_USER"


# --- 7. 安裝lnav工具---
apt-get install lnav -y


# --- 結束 ---
echo -e "${CYAN}=============================================${NC}"
echo -e "${GREEN}  DEPLOYMENT SUCCESSFUL!  ${NC}"
echo -e "${CYAN}=============================================${NC}"
echo -e "User: ${GREEN}$NEW_USER${NC}"
echo -e "Port: ${GREEN}$SSH_PORT${NC}"
echo -e "Docker: $(docker --version)"
echo -e "Compose: $(docker compose version)"
echo -e "${CYAN}=============================================${NC}"

