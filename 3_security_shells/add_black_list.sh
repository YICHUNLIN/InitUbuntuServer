#!/bin/bash

# ==========================================
# UFW Ultimate Blocklist
# Description: Blocks known bad hosting providers & aggressive scanners
# Author: SysAdmin Assistant
# ==========================================

echo "🔒 正在啟動終極封鎖程序..."

# ------------------------------------------
# 1. 俄羅斯與東歐流氓主機 (PINE, Rohos, Stark Industries)
# 這些網段幾乎都是攻擊流量，鮮少有正常用戶
# ------------------------------------------
echo "[1/5] 封鎖俄羅斯流氓主機網段..."
sudo ufw insert 1 deny from 45.141.86.0/24 to any comment 'Block PINE/Russia'
sudo ufw insert 1 deny from 45.134.144.0/24 to any comment 'Block PINE Subnet 2'
sudo ufw insert 1 deny from 85.209.135.0/24 to any comment 'Block Russia Hosting'
sudo ufw insert 1 deny from 194.55.186.0/24 to any comment 'Block Russia Hosting 2'
sudo ufw insert 1 deny from 45.155.205.0/24 to any comment 'Block Russia Stark Industries'

# ------------------------------------------
# 2. Datacamp / CDN77 (捷克/全球)
# 這是您 Log 裡 45.148.* 與 157.173.* 的大本營
# 他們擁有極多 IP，這裡封鎖最活躍的攻擊網段
# ------------------------------------------
echo "[2/5] 封鎖 Datacamp/CDN77 網段..."
sudo ufw insert 1 deny from 45.148.10.0/24 to any comment 'Block Datacamp NL'
sudo ufw insert 1 deny from 157.173.101.0/24 to any comment 'Block Datacamp JP'
sudo ufw insert 1 deny from 89.187.160.0/19 to any comment 'Block Datacamp Large Range'
sudo ufw insert 1 deny from 185.246.128.0/22 to any comment 'Block Datacamp Range 2'

# ------------------------------------------
# 3. 掃描與漏洞探測專用 (Akari, M247, LeaseWeb)
# 這些常被用作 VPN 跳板或暴力破解
# ------------------------------------------
echo "[3/5] 封鎖惡意 VPS 網段 (Akari/M247)..."
sudo ufw insert 1 deny from 2.57.121.0/24 to any comment 'Block Akari Networks'
sudo ufw insert 1 deny from 5.188.62.0/24 to any comment 'Block Akari Range 2'
sudo ufw insert 1 deny from 213.209.159.0/24 to any comment 'Block LeaseWeb Spam'
sudo ufw insert 1 deny from 89.213.174.0/24 to any comment 'Block GHOSTnet'
sudo ufw insert 1 deny from 194.163.142.0/24 to any comment 'Block XTOM'
sudo ufw insert 1 deny from 216.180.127.0/24 to any comment 'Block HK Malicious'

# ------------------------------------------
# 4. 網際網路普查機器人 (Internet Census)
# 封鎖這些可以讓您的伺服器在 Shodan/Censys 等搜尋引擎上「隱形」
# ------------------------------------------
echo "[4/5] 封鎖 Shodan 與 Censys 掃描器..."
# Censys Scanner
sudo ufw insert 1 deny from 162.142.125.0/24 to any comment 'Block Censys Scanner'
sudo ufw insert 1 deny from 167.94.138.0/24 to any comment 'Block Censys Scanner 2'
sudo ufw insert 1 deny from 167.94.145.0/24 to any comment 'Block Censys Scanner 3'
# Shodan Scanner (讓駭客搜不到你的機器)
sudo ufw insert 1 deny from 185.180.223.0/24 to any comment 'Block Shodan Scanner'
sudo ufw insert 1 deny from 93.120.27.0/24 to any comment 'Block Shodan Scanner 2'
# Shadowserver
sudo ufw insert 1 deny from 216.218.206.0/24 to any comment 'Block Shadowserver'

# ------------------------------------------
# 5. 中國與其他高風險網段 (ChinaNet/Unicom 針對性封鎖)
# 僅封鎖已被標記為頻繁攻擊的網段，不封鎖全中國
# ------------------------------------------
echo "[5/5] 封鎖已知的高頻攻擊網段..."
sudo ufw insert 1 deny from 41.216.182.0/24 to any comment 'Block Generic Brute Force'
sudo ufw insert 1 deny from 193.118.53.0/24 to any comment 'Block Generic Brute Force 2'

echo "========================================"
echo "規則寫入完成，正在重啟防火牆..."
sudo ufw reload

echo "✅ 終極黑名單已生效！"
echo "您的伺服器現在對這些流氓網段已完全隱形。"