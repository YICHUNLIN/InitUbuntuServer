#!/bin/bash

# ==========================================
# Server Log Investigator (Universal)
# Author: SysAdmin Assistant
# Supports: Ubuntu/Debian, CentOS/RHEL
# ==========================================

# --- 顏色設定 (相容模式) ---
RED=$(printf '\033[0;31m')
GREEN=$(printf '\033[0;32m')
YELLOW=$(printf '\033[1;33m')
BLUE=$(printf '\033[0;34m')
CYAN=$(printf '\033[0;36m')
NC=$(printf '\033[0m')

# 1. 檢查 Root 權限 (讀取 /var/log 通常需要 Root)
if [ "$EUID" -ne 0 ]; then 
  echo -e "${RED}[Error] 請使用 sudo 執行此腳本，否則無法讀取日誌檔案。${NC}"
  exit 1
fi

echo -e "${BLUE}==============================================${NC}"
echo -e "${BLUE}       伺服器日誌安全摘要報告       ${NC}"
echo -e "${BLUE}==============================================${NC}"
echo "報告產生時間: $(date)"
echo "主機名稱: $(hostname)"
echo "----------------------------------------------"

# --- 自動偵測日誌路徑 ---
# Ubuntu/Debian 通常是 auth.log, syslog
# CentOS/RHEL 通常是 secure, messages
if [ -f /var/log/auth.log ]; then
    AUTH_LOG="/var/log/auth.log"
    SYS_LOG="/var/log/syslog"
elif [ -f /var/log/secure ]; then
    AUTH_LOG="/var/log/secure"
    SYS_LOG="/var/log/messages"
else
    echo -e "${RED}⚠️  無法自動偵測到標準日誌路徑，腳本可能無法完整執行。${NC}"
fi

# ======================================================
# 1. SSH 登入分析 (Auth Log)
# ======================================================
echo -e "\n${CYAN}🔑 [1] SSH 安全性分析 (來源: $AUTH_LOG)${NC}"

if [ -f "$AUTH_LOG" ]; then
    # (A) 登入失敗的 IP (暴力破解嫌疑)
    echo -e "${YELLOW}>> 登入失敗次數最多的前 5 個 IP (Failed Logins):${NC}"
    # 邏輯：搜尋 Failed password -> 抓取 IP -> 排序 -> 統計 -> 倒序 -> 取前5
    grep "Failed password" "$AUTH_LOG" | grep -oE "[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+" | sort | uniq -c | sort -nr | head -n 5
    
    # 如果上面沒輸出，顯示正常
    if [ ${PIPESTATUS[0]} -ne 0 ]; then echo "   (無明顯失敗紀錄)"; fi

    # (B) 成功登入的使用者
    echo -e "${YELLOW}>> 最近 5 次成功登入紀錄 (Accepted Passwords/Keys):${NC}"
    grep "Accepted" "$AUTH_LOG" | tail -n 5 | awk '{print $1, $2, $3, "User:", $9, "IP:", $11}'
else
    echo "❌ 找不到 Auth Log 檔案。"
fi

# ======================================================
# 2. Sudo 權限使用紀錄
# ======================================================
echo -e "\n${CYAN}⚡ [2] Sudo 指令執行紀錄 (最近 5 筆)${NC}"
if [ -f "$AUTH_LOG" ]; then
    # 搜尋 COMMAND 關鍵字
    grep "COMMAND=" "$AUTH_LOG" | tail -n 5 | awk -F "COMMAND=" '{print $2}' | sed 's/^/   Running: /'
else
    echo "❌ 找不到 Auth Log 檔案。"
fi

# ======================================================
# 3. Fail2Ban 運作狀態
# ======================================================
echo -e "\n${CYAN}🚫 [3] Fail2Ban 封鎖紀錄 (來源: /var/log/fail2ban.log)${NC}"

if [ -f /var/log/fail2ban.log ]; then
    echo -e "${YELLOW}>> 最近被 Ban 的 IP:${NC}"
    grep "Ban " /var/log/fail2ban.log | tail -n 5 | awk '{print $1, $2, "Jail:", $5, "Banned IP:", $NF}'
    
    # 統計總共 Ban 了多少次
    BAN_COUNT=$(grep -c "Ban " /var/log/fail2ban.log)
    echo -e "${GREEN}>> 本日誌週期內總共 Ban 了 $BAN_COUNT 次連線。${NC}"
else
    echo "ℹ️  未偵測到 Fail2Ban 日誌 (可能未安裝)。"
fi

# ======================================================
# 4. UFW 防火牆阻擋分析
# ======================================================
echo -e "\n${CYAN}🛡️  [4] UFW 防火牆阻擋摘要 (來源: /var/log/ufw.log 或 kern.log)${NC}"

UFW_LOG=""
if [ -f /var/log/ufw.log ]; then UFW_LOG="/var/log/ufw.log"; 
elif [ -f /var/log/kern.log ]; then UFW_LOG="/var/log/kern.log"; fi

if [ -n "$UFW_LOG" ]; then
    # 統計最常被攻擊的 Port (DPT=Destination Port)
    echo -e "${YELLOW}>> 被阻擋次數最多的前 5 個 Port (Top Blocked Ports):${NC}"
    grep "UFW BLOCK" "$UFW_LOG" | grep -o "DPT=[0-9]*" | cut -d= -f2 | sort | uniq -c | sort -nr | head -n 5
else
    echo "ℹ️  未偵測到 UFW 相關日誌 (請確認是否啟用 Log)。"
fi

# ======================================================
# 5. 系統重大錯誤 (OOM / Segfault)
# ======================================================
echo -e "\n${CYAN}💥 [5] 系統重大錯誤偵測 (System Criticals)${NC}"
if [ -f "$SYS_LOG" ]; then
    # 檢查 Out Of Memory (記憶體不足殺進程)
    OOM_COUNT=$(grep -ci "Out of memory" "$SYS_LOG")
    if [ "$OOM_COUNT" -gt 0 ]; then
        echo -e "${RED}⚠️  警告！發現 $OOM_COUNT 次記憶體不足 (OOM Killer) 事件！${NC}"
        grep -i "Out of memory" "$SYS_LOG" | tail -n 2
    else
        echo -e "${GREEN}✅ 無記憶體不足 (OOM) 事件。${NC}"
    fi

    # 檢查 Segfault (程式崩潰)
    SEG_COUNT=$(grep -ci "segfault" "$SYS_LOG")
    if [ "$SEG_COUNT" -gt 0 ]; then
        echo -e "${RED}⚠️  警告！發現 $SEG_COUNT 次程式崩潰 (Segfault)！${NC}"
    else
        echo -e "${GREEN}✅ 無程式崩潰紀錄。${NC}"
    fi
else
    echo "❌ 找不到 System Log 檔案。"
fi

echo -e "\n${BLUE}==============================================${NC}"
echo -e "${BLUE}             分析完成               ${NC}"
echo -e "${BLUE}==============================================${NC}"