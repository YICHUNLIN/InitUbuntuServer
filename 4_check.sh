#!/usr/bin/env bash
# ============================================================================
#  VPS Log Analyzer — Ubuntu 伺服器日誌查詢與判讀工具
#  用法: sudo bash vps-log-analyzer.sh
# ============================================================================

set -euo pipefail

# ── 顏色定義 ────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

# ── 工具函式 ────────────────────────────────────────────────────────────────
banner()  { echo -e "\n${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"; echo -e "${BOLD}  $1${NC}"; echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"; }
info()    { echo -e "${GREEN}[INFO]${NC} $1"; }
warn()    { echo -e "${YELLOW}[WARN]${NC} $1"; }
danger()  { echo -e "${RED}[DANGER]${NC} $1"; }
divider() { echo -e "${CYAN}──────────────────────────────────────────────────${NC}"; }

LINES_DEFAULT=50

ask_lines() {
  read -rp "顯示最近幾筆? [預設 ${LINES_DEFAULT}]: " n
  n=${n:-$LINES_DEFAULT}
  echo "$n"
}

pause() { echo ""; read -rp "按 Enter 繼續..."; }

# ── 檢查 root ───────────────────────────────────────────────────────────────
if [[ $EUID -ne 0 ]]; then
  echo -e "${RED}請以 root 或 sudo 執行此腳本${NC}"
  exit 1
fi

# ============================================================================
#  1. 系統日誌
# ============================================================================
check_syslog() {
  banner "系統日誌分析 (journalctl / syslog)"
  local n; n=$(ask_lines)

  divider
  info "最近 ${n} 筆系統日誌:"
  journalctl -n "$n" --no-pager 2>/dev/null || tail -n "$n" /var/log/syslog 2>/dev/null || warn "找不到系統日誌"

  divider
  info "── 判讀：近 24 小時錯誤/警告統計 ──"
  local err_count warn_count
  err_count=$(journalctl --since "24 hours ago" -p err --no-pager 2>/dev/null | grep -c '' || true)
  warn_count=$(journalctl --since "24 hours ago" -p warning --no-pager 2>/dev/null | grep -c '' || true)

  echo -e "  錯誤 (error+):  ${RED}${err_count}${NC} 筆"
  echo -e "  警告 (warning): ${YELLOW}${warn_count}${NC} 筆"

  if (( err_count > 100 )); then
    danger "過去 24h 錯誤超過 100 筆，建議立即排查！"
  elif (( err_count > 20 )); then
    warn "過去 24h 有 ${err_count} 筆錯誤，需注意。"
  else
    info "錯誤數量正常。"
  fi

  divider
  info "── OOM Killer 記錄 ──"
  local oom
  oom=$(journalctl --since "7 days ago" --no-pager 2>/dev/null | grep -ci "out of memory" || true)
  if (( oom > 0 )); then
    danger "過去 7 天偵測到 ${oom} 次 OOM Kill 事件！記憶體不足。"
    journalctl --since "7 days ago" --no-pager 2>/dev/null | grep -i "out of memory" | tail -5
  else
    info "無 OOM Kill 記錄。"
  fi

  divider
  info "── 磁碟 I/O 錯誤 ──"
  local disk_err
  disk_err=$(journalctl --since "7 days ago" --no-pager 2>/dev/null | grep -ciE "i/o error|blk_update_request|medium error" || true)
  if (( disk_err > 0 )); then
    danger "偵測到 ${disk_err} 筆磁碟 I/O 錯誤，硬碟可能有問題！"
  else
    info "無磁碟 I/O 錯誤。"
  fi

  pause
}

# ============================================================================
#  2. SSH 登入紀錄
# ============================================================================
check_ssh() {
  banner "SSH 登入紀錄分析"
  local n; n=$(ask_lines)

  divider
  info "最近 ${n} 筆 SSH 認證日誌:"
  journalctl -u ssh -u sshd -n "$n" --no-pager 2>/dev/null || tail -n "$n" /var/log/auth.log 2>/dev/null || warn "找不到 SSH 日誌"

  divider
  info "── 判讀：登入成功 / 失敗統計 (近 24h) ──"
  local log_src
  if journalctl -u sshd --since "24 hours ago" --no-pager &>/dev/null; then
    log_src=$(journalctl -u ssh -u sshd --since "24 hours ago" --no-pager 2>/dev/null)
  else
    log_src=$(grep "$(date --date='yesterday' '+%b %e')\|$(date '+%b %e')" /var/log/auth.log 2>/dev/null || true)
  fi

  local success_count fail_count
  success_count=$(echo "$log_src" | grep -ci "accepted" || true)
  fail_count=$(echo "$log_src" | grep -ci "failed password\|authentication failure\|invalid user" || true)

  echo -e "  成功登入: ${GREEN}${success_count}${NC} 次"
  echo -e "  失敗嘗試: ${RED}${fail_count}${NC} 次"

  if (( fail_count > 500 )); then
    danger "失敗次數極高 (${fail_count})，疑似暴力破解！請確認 fail2ban 是否啟用。"
  elif (( fail_count > 50 )); then
    warn "失敗次數偏高 (${fail_count})，建議檢查來源 IP。"
  else
    info "SSH 失敗次數正常。"
  fi

  divider
  info "── 失敗登入 Top 10 IP ──"
  if journalctl -u ssh -u sshd --since "7 days ago" --no-pager &>/dev/null; then
    journalctl -u ssh -u sshd --since "7 days ago" --no-pager 2>/dev/null \
      | grep -iE "failed password|invalid user" \
      | grep -oP 'from \K[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' \
      | sort | uniq -c | sort -rn | head -10 || info "無記錄"
  else
    grep -iE "failed password|invalid user" /var/log/auth.log 2>/dev/null \
      | grep -oP 'from \K[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' \
      | sort | uniq -c | sort -rn | head -10 || info "無記錄"
  fi

  divider
  info "── 成功登入 Top 10 IP ──"
  if journalctl -u ssh -u sshd --since "7 days ago" --no-pager &>/dev/null; then
    journalctl -u ssh -u sshd --since "7 days ago" --no-pager 2>/dev/null \
      | grep -i "accepted" \
      | grep -oP 'from \K[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' \
      | sort | uniq -c | sort -rn | head -10 || info "無記錄"
  else
    grep -i "accepted" /var/log/auth.log 2>/dev/null \
      | grep -oP 'from \K[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' \
      | sort | uniq -c | sort -rn | head -10 || info "無記錄"
  fi

  divider
  info "── root 登入檢查 ──"
  local root_login
  root_login=$(echo "$log_src" | grep -ci "accepted.*root" || true)
  if (( root_login > 0 )); then
    warn "偵測到 ${root_login} 次 root 直接登入，建議停用 root SSH 登入 (PermitRootLogin no)。"
  else
    info "無 root 直接登入。"
  fi

  pause
}

# ============================================================================
#  3. Fail2ban
# ============================================================================
check_fail2ban() {
  banner "Fail2ban 日誌分析"

  if ! command -v fail2ban-client &>/dev/null; then
    warn "Fail2ban 未安裝。建議安裝: apt install fail2ban"
    pause; return
  fi

  divider
  info "Fail2ban 狀態:"
  fail2ban-client status 2>/dev/null || warn "無法取得狀態"

  divider
  info "── 各 Jail 封鎖統計 ──"
  local jails
  jails=$(fail2ban-client status 2>/dev/null | grep "Jail list" | sed 's/.*://;s/,/ /g' | xargs)
  if [[ -n "$jails" ]]; then
    for jail in $jails; do
      echo ""
      echo -e "  ${BOLD}Jail: ${jail}${NC}"
      local banned total_banned
      banned=$(fail2ban-client status "$jail" 2>/dev/null | grep "Currently banned" | awk '{print $NF}')
      total_banned=$(fail2ban-client status "$jail" 2>/dev/null | grep "Total banned" | awk '{print $NF}')
      echo -e "    目前封鎖中: ${RED}${banned:-0}${NC}"
      echo -e "    累計封鎖:   ${YELLOW}${total_banned:-0}${NC}"

      if [[ "${banned:-0}" -gt 50 ]]; then
        danger "  ${jail} 目前封鎖超過 50 個 IP，攻擊強度高！"
      fi
    done
  else
    warn "無啟用的 Jail。"
  fi

  divider
  info "── 最近封鎖日誌 (20 筆) ──"
  if [[ -f /var/log/fail2ban.log ]]; then
    grep -i "ban " /var/log/fail2ban.log | tail -20
  else
    journalctl -u fail2ban -n 30 --no-pager 2>/dev/null | grep -i "ban " | tail -20 || info "無記錄"
  fi

  divider
  info "── 被封鎖最多次的 Top 10 IP ──"
  if [[ -f /var/log/fail2ban.log ]]; then
    grep -i "ban " /var/log/fail2ban.log \
      | grep -oP '\d+\.\d+\.\d+\.\d+' \
      | sort | uniq -c | sort -rn | head -10 || info "無記錄"
  fi

  pause
}

# ============================================================================
#  4. Nginx
# ============================================================================
check_nginx() {
  banner "Nginx 日誌分析"

  local access_log="/var/log/nginx/access.log"
  local error_log="/var/log/nginx/error.log"

  if [[ ! -f "$access_log" && ! -f "$error_log" ]]; then
    warn "找不到 Nginx 日誌 (/var/log/nginx/)。Nginx 可能未安裝或路徑不同。"
    read -rp "請輸入 access log 路徑 (留空跳過): " custom_access
    [[ -n "$custom_access" ]] && access_log="$custom_access"
    read -rp "請輸入 error log 路徑 (留空跳過): " custom_error
    [[ -n "$custom_error" ]] && error_log="$custom_error"
  fi

  # ── Access Log ──
  if [[ -f "$access_log" ]]; then
    local n; n=$(ask_lines)
    divider
    info "最近 ${n} 筆 Access Log:"
    tail -n "$n" "$access_log"

    divider
    info "── HTTP 狀態碼分布 (整份日誌) ──"
    awk '{print $9}' "$access_log" 2>/dev/null \
      | grep -E '^[0-9]{3}$' \
      | sort | uniq -c | sort -rn | head -15

    local code_4xx code_5xx
    code_4xx=$(awk '$9 ~ /^4[0-9]{2}$/' "$access_log" 2>/dev/null | wc -l || true)
    code_5xx=$(awk '$9 ~ /^5[0-9]{2}$/' "$access_log" 2>/dev/null | wc -l || true)

    if (( code_5xx > 100 )); then
      danger "5xx 錯誤共 ${code_5xx} 筆，後端服務可能異常！"
    elif (( code_5xx > 10 )); then
      warn "5xx 錯誤 ${code_5xx} 筆，需注意。"
    fi
    if (( code_4xx > 1000 )); then
      warn "4xx 錯誤共 ${code_4xx} 筆，可能有掃描或爬蟲。"
    fi

    divider
    info "── 請求量 Top 10 IP ──"
    awk '{print $1}' "$access_log" | sort | uniq -c | sort -rn | head -10

    divider
    info "── 請求量 Top 10 URL ──"
    awk '{print $7}' "$access_log" | sort | uniq -c | sort -rn | head -10

    divider
    info "── 可疑路徑掃描 (wp-admin, .env, phpMyAdmin 等) ──"
    local suspicious
    suspicious=$(grep -ciE 'wp-admin|wp-login|\.env|phpmy|phpmyadmin|/admin|/setup|/config|shell|eval|base64' "$access_log" || true)
    if (( suspicious > 0 )); then
      warn "偵測到 ${suspicious} 筆可疑路徑請求："
      grep -iE 'wp-admin|wp-login|\.env|phpmy|phpmyadmin|/admin|/setup|/config|shell|eval|base64' "$access_log" | tail -10
    else
      info "未發現常見掃描路徑。"
    fi

    divider
    info "── 每小時請求量 (今天) ──"
    local today
    today=$(date '+%d/%b/%Y')
    grep "$today" "$access_log" 2>/dev/null \
      | awk -F'[/ :]' '{print $5":"$6":00"}' \
      | sort | uniq -c || info "今天無記錄"

  else
    warn "Access log 不存在: ${access_log}"
  fi

  # ── Error Log ──
  if [[ -f "$error_log" ]]; then
    divider
    info "── 最近 20 筆 Error Log ──"
    tail -20 "$error_log"

    local upstream_err
    upstream_err=$(grep -ci "upstream" "$error_log" 2>/dev/null || true)
    if (( upstream_err > 20 )); then
      danger "upstream 相關錯誤 ${upstream_err} 筆，後端(proxy)可能不穩定。"
    fi
  fi

  pause
}

# ============================================================================
#  5. Docker Compose Logs
# ============================================================================
check_docker() {
  banner "Docker Compose 日誌分析"

  if ! command -v docker &>/dev/null; then
    warn "Docker 未安裝。"
    pause; return
  fi

  divider
  info "── 執行中的容器 ──"
  docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" 2>/dev/null || warn "無法列出容器"

  # 檢查異常容器
  divider
  info "── 容器健康狀態判讀 ──"
  local restart_containers
  restart_containers=$(docker ps -a --format '{{.Names}} {{.Status}}' 2>/dev/null | grep -i "restarting" || true)
  if [[ -n "$restart_containers" ]]; then
    danger "以下容器正在重啟循環中："
    echo "$restart_containers"
  fi

  local exited_containers
  exited_containers=$(docker ps -a --filter "status=exited" --format '{{.Names}} {{.Status}}' 2>/dev/null || true)
  if [[ -n "$exited_containers" ]]; then
    warn "已停止的容器："
    echo "$exited_containers"
  fi

  # 選擇專案目錄
  divider
  read -rp "Docker Compose 專案目錄 (留空跳過): " compose_dir

  if [[ -n "$compose_dir" && -d "$compose_dir" ]]; then
    local n; n=$(ask_lines)

    divider
    info "所有服務最近 ${n} 筆日誌:"
    cd "$compose_dir"
    docker compose logs --tail "$n" --no-color 2>/dev/null \
      || docker-compose logs --tail "$n" --no-color 2>/dev/null \
      || warn "無法取得 compose 日誌"

    divider
    info "── 各服務錯誤統計 ──"
    local services
    services=$(docker compose ps --format '{{.Service}}' 2>/dev/null \
      || docker-compose ps --services 2>/dev/null || true)

    if [[ -n "$services" ]]; then
      for svc in $services; do
        local err_n warn_n
        err_n=$(docker compose logs "$svc" --no-color 2>/dev/null | grep -ciE 'error|exception|fatal|panic|critical' || true)
        warn_n=$(docker compose logs "$svc" --no-color 2>/dev/null | grep -ciE 'warn|warning' || true)

        echo -ne "  ${BOLD}${svc}${NC}: "
        if (( err_n > 50 )); then
          echo -e "錯誤 ${RED}${err_n}${NC}  警告 ${YELLOW}${warn_n}${NC}  ← ${RED}需要排查${NC}"
        elif (( err_n > 0 )); then
          echo -e "錯誤 ${RED}${err_n}${NC}  警告 ${YELLOW}${warn_n}${NC}"
        else
          echo -e "錯誤 ${GREEN}0${NC}  警告 ${YELLOW}${warn_n}${NC}"
        fi
      done
    fi

    divider
    read -rp "要查看特定服務的詳細日誌嗎? 輸入服務名稱 (留空跳過): " svc_name
    if [[ -n "$svc_name" ]]; then
      info "服務 [${svc_name}] 最近 ${n} 筆日誌:"
      docker compose logs "$svc_name" --tail "$n" --no-color 2>/dev/null \
        || docker-compose logs "$svc_name" --tail "$n" --no-color 2>/dev/null \
        || warn "找不到服務: ${svc_name}"

      divider
      info "── ${svc_name} 錯誤日誌摘要 ──"
      docker compose logs "$svc_name" --no-color 2>/dev/null \
        | grep -iE 'error|exception|fatal|panic|critical' \
        | tail -20 || info "無錯誤記錄"
    fi
  elif [[ -n "$compose_dir" ]]; then
    warn "目錄不存在: ${compose_dir}"
  fi

  # 容器資源使用
  divider
  info "── 容器資源使用 (docker stats snapshot) ──"
  docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}\t{{.BlockIO}}" 2>/dev/null || true

  pause
}

# ============================================================================
#  6. 快速總覽
# ============================================================================
quick_overview() {
  banner "系統快速總覽"

  info "── 系統基本資訊 ──"
  echo "  主機名稱: $(hostname)"
  echo "  核心版本: $(uname -r)"
  echo "  開機時間: $(uptime -s) (已運行 $(uptime -p))"

  divider
  info "── 磁碟使用 ──"
  df -h --type=ext4 --type=xfs --type=btrfs 2>/dev/null || df -h | grep -E '^/dev'
  local disk_usage
  disk_usage=$(df / --output=pcent | tail -1 | tr -d ' %')
  if (( disk_usage > 90 )); then
    danger "根磁碟使用率 ${disk_usage}%，即將滿載！"
  elif (( disk_usage > 80 )); then
    warn "根磁碟使用率 ${disk_usage}%，注意清理。"
  fi

  divider
  info "── 記憶體使用 ──"
  free -h
  local mem_pct
  mem_pct=$(free | awk '/^Mem:/{printf "%.0f", $3/$2*100}')
  if (( mem_pct > 90 )); then
    danger "記憶體使用率 ${mem_pct}%！"
  elif (( mem_pct > 75 )); then
    warn "記憶體使用率 ${mem_pct}%。"
  fi

  divider
  info "── 系統負載 ──"
  echo "  $(cat /proc/loadavg)"
  local cores
  cores=$(nproc)
  local load1
  load1=$(awk '{printf "%.0f", $1}' /proc/loadavg)
  if (( load1 > cores * 2 )); then
    danger "負載 (${load1}) 超過核心數的 2 倍 (${cores} cores)！"
  fi

  divider
  info "── 最近登入的使用者 ──"
  last -5 2>/dev/null || true

  pause
}

# ============================================================================
#  主選單
# ============================================================================
main_menu() {
  while true; do
    clear
    echo -e "${CYAN}"
    echo "  ╔══════════════════════════════════════════════╗"
    echo "  ║       VPS Log Analyzer — Ubuntu 管理工具     ║"
    echo "  ╚══════════════════════════════════════════════╝"
    echo -e "${NC}"
    echo "  1) 系統日誌分析      (journalctl / syslog)"
    echo "  2) SSH 登入紀錄      (auth / 暴力破解偵測)"
    echo "  3) Fail2ban 狀態     (封鎖統計)"
    echo "  4) Nginx 日誌分析    (流量 / 狀態碼 / 掃描偵測)"
    echo "  5) Docker Compose    (容器日誌 / 錯誤判讀)"
    echo "  6) 系統快速總覽      (磁碟 / 記憶體 / 負載)"
    echo "  0) 離開"
    echo ""
    read -rp "  請選擇 [0-6]: " choice

    case "$choice" in
      1) check_syslog ;;
      2) check_ssh ;;
      3) check_fail2ban ;;
      4) check_nginx ;;
      5) check_docker ;;
      6) quick_overview ;;
      0) echo -e "\n${GREEN}Bye!${NC}"; exit 0 ;;
      *) warn "無效選項" ;;
    esac
  done
}

main_menu