#!/bin/bash

# ==========================================
# Linux Malware & Anomaly Quick Scan
# Author: SysAdmin Assistant
# ==========================================

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}    伺服器安全異常掃描 (Security Scan)    ${NC}"
echo -e "${BLUE}========================================${NC}"

# 1. 檢查高 CPU 使用率的程序 (前 5 名)
echo -e "\n${YELLOW}[1] 檢查 CPU 使用率前 5 名的程序 (Top CPU Processes):${NC}"
ps aux --sort=-%cpu | head -n 6

# 2. 檢查網路監聽埠口 (Listening Ports)
echo -e "\n${YELLOW}[2] 檢查正在監聽的埠口 (Listening Ports):${NC}"
if command -v netstat &> /dev/null; then
    sudo netstat -tunlp | grep LISTEN
else
    sudo ss -tunlp | grep LISTEN
fi

# 3. 檢查可疑的暫存目錄 (Suspicious Files in /tmp)
echo -e "\n${YELLOW}[3] 檢查 /tmp 目錄下的可執行檔 (Executable files in /tmp):${NC}"
# 尋找 /tmp 下具有執行權限的檔案
FOUND_TMP=$(find /tmp -maxdepth 1 -type f -executable)
if [ -n "$FOUND_TMP" ]; then
    echo -e "${RED}⚠️  警告！在 /tmp 發現可執行檔：${NC}"
    echo "$FOUND_TMP"
else
    echo -e "${GREEN}✅ /tmp 目錄看起來乾淨。${NC}"
fi

# 4. 檢查最近修改過的系統二進位檔 (System Binaries modified recently)
# 駭客有時會替換 ls, ps, netstat 等指令來隱藏自己
echo -e "\n${YELLOW}[4] 檢查最近 2 天內被修改過的 /bin 或 /usr/bin:${NC}"
MODIFIED_BINS=$(find /bin /usr/bin /sbin /usr/sbin -type f -mtime -2 2>/dev/null)
if [ -n "$MODIFIED_BINS" ]; then
    echo -e "${RED}⚠️  警告！發現最近被修改的系統指令：${NC}"
    echo "$MODIFIED_BINS"
else
    echo -e "${GREEN}✅ 系統指令目錄無近期變動。${NC}"
fi

# 5. 檢查 SSH authorized_keys
echo -e "\n${YELLOW}[5] 檢查目前使用者的 SSH Authorized Keys:${NC}"
if [ -f ~/.ssh/authorized_keys ]; then
    cat ~/.ssh/authorized_keys
    echo -e "${YELLOW}👉 請人工確認上述 Key 是否都是您自己的。${NC}"
else
    echo "未發現 ~/.ssh/authorized_keys 檔案。"
fi

# 6. 檢查 Crontab
echo -e "\n${YELLOW}[6] 檢查目前使用者的排程 (Crontab):${NC}"
crontab -l 2>/dev/null
if [ $? -ne 0 ]; then
    echo "無使用者排程。"
fi

echo -e "\n${BLUE}掃描完成。如果您發現不明 Process 或 Port，請立即斷網檢查。${BLUE}"