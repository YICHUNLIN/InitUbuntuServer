#!/bin/bash

# ==========================================
# Web Log Deep Analyzer (Nginx/Apache)
# Author: SysAdmin Assistant
# ==========================================

# 預設日誌路徑 (可依需求修改，或執行時帶入參數)
LOG_FILE="${1:-/var/log/nginx/access.log}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

if [ ! -f "$LOG_FILE" ]; then
    echo -e "${RED}錯誤: 找不到檔案 $LOG_FILE${NC}"
    echo "用法: sudo ./web_log_analyzer.sh /path/to/your/access.log"
    exit 1
fi

echo -e "${BLUE}==============================================${NC}"
echo -e "${BLUE}    Web 日誌深度分析報告    ${NC}"
echo -e "${BLUE}    目標檔案: $LOG_FILE ${NC}"
echo -e "${BLUE}==============================================${NC}"

# 1. HTTP 狀態碼分佈 (Health Check)
echo -e "\n${YELLOW}[1] HTTP 狀態碼分佈 (Status Code Distribution):${NC}"
# awk $9 是狀態碼欄位 (Standard Combined Format)
awk '{print $9}' "$LOG_FILE" | sort | uniq -c | sort -rn | head -n 10 | \
while read count code; do
    if [[ "$code" =~ ^5 ]]; then color=$RED;      # 5xx 錯誤
    elif [[ "$code" =~ ^4 ]]; then color=$YELLOW; # 4xx 錯誤
    elif [[ "$code" =~ ^2 ]]; then color=$GREEN;  # 2xx 成功
    else color=$NC; fi
    printf "   ${color}%-5s${NC} : %s 次\n" "$code" "$count"
done

# 2. 流量最高的 Top 10 IP (找出誰在爬你的網站)
echo -e "\n${YELLOW}[2] 來源 IP 排行榜 (Top 10 Source IPs):${NC}"
awk '{print $1}' "$LOG_FILE" | sort | uniq -c | sort -rn | head -n 10 | \
awk '{printf "   %-15s : %s requests\n", $2, $1}'

# 3. 最常被存取的 URL (Top 10 Paths)
echo -e "\n${YELLOW}[3] 最熱門的頁面/接口 (Top 10 Requested URLs):${NC}"
awk '{print $7}' "$LOG_FILE" | sort | uniq -c | sort -rn | head -n 10 | \
awk '{printf "   %-10s : %s\n", $1, $2}'

# 4. 404 錯誤最多的 URL (找出死連結或掃描行為)
echo -e "\n${YELLOW}[4] 發生 404 Not Found 最多的路徑 (Top 404s):${NC}"
awk '($9 ~ /404/)' "$LOG_FILE" | awk '{print $7}' | sort | uniq -c | sort -rn | head -n 5

# 5. 每小時流量統計 (Time Distribution)
# 假設時間格式為 [06/Feb/2026:15:03:56
echo -e "\n${YELLOW}[5] 每小時流量趨勢 (Traffic by Hour):${NC}"
awk '{print $4}' "$LOG_FILE" | cut -d: -f2 | sort | uniq -c | \
awk '{printf "   %s:00 時段 : %s 請求\n", $2, $1}'

# 6. 疑似爬蟲或攻擊者 (User Agent 分析)
echo -e "\n${YELLOW}[6] 特殊 User-Agent 檢測 (Top 5 Bots/Tools):${NC}"
# 簡易過濾出含有 bot, spider, crawl, curl, python 的 UA
grep -iE "bot|spider|crawl|curl|python|wget" "$LOG_FILE" | \
awk -F'"' '{print $6}' | sort | uniq -c | sort -rn | head -n 5

echo -e "\n${BLUE}分析完成。${NC}"