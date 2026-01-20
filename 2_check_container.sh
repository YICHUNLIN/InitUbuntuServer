#!/bin/bash

# --- 設定顏色 ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

# --- 設定掃描行數 ---
LOG_LINES=500  # 每個容器只檢查最後 500 行，避免跑太久

echo -e "${CYAN}=============================================${NC}"
echo -e "${CYAN}   Docker Compose 專案日誌與健康分析       ${NC}"
echo -e "${CYAN}=============================================${NC}"

# 1. 檢查是否在 Docker Compose 目錄下
if [ ! -f "docker-compose.yml" ] && [ ! -f "docker-compose.yaml" ]; then
    echo -e "${RED}[錯誤] 找不到 docker-compose.yml 檔案！${NC}"
    echo "請將此腳本放在 Docker Compose 專案目錄下執行。"
    exit 1
fi

echo -e "正在分析專案目錄：$(pwd)\n"

# 2. 獲取所有服務名稱
# 嘗試使用 docker compose (v2) 或 docker-compose (v1)
if command -v docker &> /dev/null && docker compose version &> /dev/null; then
    CMD="docker compose"
elif command -v docker-compose &> /dev/null; then
    CMD="docker-compose"
else
    echo -e "${RED}[錯誤] 找不到 docker compose 或 docker-compose 指令。${NC}"
    exit 1
fi

SERVICES=$($CMD ps --services)

if [ -z "$SERVICES" ]; then
    echo -e "${YELLOW}目前沒有正在執行的服務。${NC}"
    exit 0
fi

# ---------------------------------------------------
# [1] 容器狀態檢查 (抓重啟迴圈)
# ---------------------------------------------------
echo -e "${YELLOW}[1] 容器狀態檢查 (Status Check)...${NC}"
printf "%-20s %-20s %-20s\n" "服務名稱" "狀態" "判定"
echo "------------------------------------------------------------"

for svc in $SERVICES; do
    # 取得容器 ID
    CID=$($CMD ps -q $svc)
    
    if [ -z "$CID" ]; then
         printf "%-20s %-20s %-20s\n" "$svc" "Stopped" "${YELLOW}已停止${NC}"
         continue
    fi

    # 檢查狀態
    STATUS=$(docker inspect --format '{{.State.Status}}' $CID)
    RESTART_COUNT=$(docker inspect --format '{{.RestartCount}}' $CID)

    if [ "$STATUS" == "restarting" ]; then
        MSG="${RED}危險 (不斷重啟)${NC}"
    elif [ "$STATUS" == "running" ]; then
        MSG="${GREEN}正常運作${NC}"
    else
        MSG="${YELLOW}$STATUS${NC}"
    fi

    # 如果重啟次數過多，即使現在是 running 也要警告
    if [ "$RESTART_COUNT" -gt 10 ]; then
        MSG="${RED}不穩 (重啟 ${RESTART_COUNT} 次)${NC}"
    fi

    printf "%-20s %-20s %b\n" "$svc" "$STATUS" "$MSG"
done

# ---------------------------------------------------
# [2] 日誌錯誤掃描 (Log Error Scan)
# ---------------------------------------------------
echo -e "\n${YELLOW}[2] 日誌錯誤掃描 (最近 $LOG_LINES 行)...${NC}"
echo "關鍵字: Error, Exception, Fatal, Failed"

for svc in $SERVICES; do
    echo -n "正在掃描 $svc ... "
    
    # 抓取日誌並搜尋關鍵字 (不分大小寫 -i)
    ERR_COUNT=$($CMD logs --tail $LOG_LINES $svc 2>&1 | grep -iE "error|exception|fatal|failed" | wc -l)

    if [ "$ERR_COUNT" -gt 0 ]; then
        echo -e "${RED}發現 $ERR_COUNT 個錯誤關鍵字！${NC}"
        # 顯示最後 2 個錯誤供參考
        echo -e "${YELLOW}  -> 最新錯誤範例：${NC}"
        $CMD logs --tail $LOG_LINES $svc 2>&1 | grep -iE "error|exception|fatal|failed" | tail -n 2 | sed 's/^/     /'
    else
        echo -e "${GREEN}無明顯異常${NC}"
    fi
done

# ---------------------------------------------------
# [3] Log 檔案大小檢查 (Disk Usage)
# ---------------------------------------------------
echo -e "\n${YELLOW}[3] Log 檔案肥大檢查 (Disk Usage)...${NC}"
# Docker 預設使用 JSON File logging，如果不設定 rotate，檔案會無限變大

for svc in $SERVICES; do
    CID=$($CMD ps -q $svc)
    if [ -n "$CID" ]; then
        LOG_PATH=$(docker inspect --format='{{.LogPath}}' $CID 2>/dev/null)
        
        if [ -f "$LOG_PATH" ]; then
            LOG_SIZE=$(du -h "$LOG_PATH" | cut -f1)
            echo -e "服務: $svc \t Log大小: $LOG_SIZE"
        fi
    fi
done

# ---------------------------------------------------
# [4] 資源使用快照
# ---------------------------------------------------
echo -e "\n${YELLOW}[4] 資源使用快照 (CPU/MEM)...${NC}"
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}" | head -n 6
echo "(僅顯示前 5 筆活躍容器)"

echo -e "\n${CYAN}=============================================${NC}"
echo "分析結束。"