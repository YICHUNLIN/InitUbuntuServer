#!/bin/bash

# ==========================================
# Disk Space Monitor v3 (Color Fixed)
# ==========================================

# --- 設定區 ---
THRESHOLD=80
EXCLUDE_LIST="tmpfs|overlay|cdrom|map|loop|udev"

# --- 顏色設定 (修正版) ---
# 使用 printf 強制生成轉譯字元，解決顯示原始碼的問題
RED=$(printf '\033[0;31m')
GREEN=$(printf '\033[0;32m')
BLUE=$(printf '\033[0;34m')
NC=$(printf '\033[0m') # No Color

echo -e "${BLUE}==============================================${NC}"
echo -e "${BLUE}       磁碟容量健康檢查 (df -Ph) v3     ${NC}"
echo -e "${BLUE}==============================================${NC}"

# 設定欄位格式
# 注意：最後一個 %s 我們不設定寬度，而在變數前加顏色，避免顏色碼影響對齊
FORMAT="%-25s %-8s %-8s %-8s %b\n"

printf "$FORMAT" "Mount Point" "Size" "Used" "Avail" "Status"
echo "---------------------------------------------------------------------------"

# 1. 執行 df -Ph
# 2. sed 1d: 刪除標題
# 3. grep: 過濾
df -Ph | sed 1d | grep -vE "$EXCLUDE_LIST" | while read -r filesystem size used avail capacity mounted; do
    
    # 去掉 % 符號取得數字
    usage_num=${capacity%\%}

    # 防呆：確認是否為數字
    if ! [[ "$usage_num" =~ ^[0-9]+$ ]]; then
        continue
    fi

    # 4. 判斷邏輯
    if [ "$usage_num" -ge "$THRESHOLD" ]; then
        # 超過閥值 -> 紅色
        # 我們把顏色和文字分開處理，這樣不會破壞表格對齊
        COLOR_CODE="$RED"
        MSG="⚠️  CRITICAL ($capacity)"
    else
        # 正常 -> 綠色
        COLOR_CODE="$GREEN"
        MSG="✅ OK ($capacity)"
    fi

    # 5. 輸出
    # %b 允許 printf 解讀變數中的特殊字元 (雖在此處已由變數處理，但 %b 較保險)
    # 我們將顏色代碼放在文字變數的外面或組合起來
    FINAL_STATUS="${COLOR_CODE}${MSG}${NC}"

    # 針對過長的掛載點做截斷 (前24字)
    printf "$FORMAT" "${mounted:0:24}" "$size" "$used" "$avail" "$FINAL_STATUS"

done

echo -e "${BLUE}==============================================${NC}"