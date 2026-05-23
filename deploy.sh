#!/bin/bash
# ════════════════════════════════════════════
# deploy.sh
# 新環境一鍵部署腳本
#
# 使用方式：
#   chmod +x deploy.sh
#   ./deploy.sh          # Docker 模式（推薦）
#   ./deploy.sh --local  # 直接 Python 執行
# ════════════════════════════════════════════

set -e
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'

echo -e "${GREEN}"
echo "╔══════════════════════════════════════════╗"
echo "║  台股自動當沖系統 — 一鍵部署              ║"
echo "╚══════════════════════════════════════════╝"
echo -e "${NC}"

LOCAL_MODE=false
[[ "$1" == "--local" ]] && LOCAL_MODE=true

# ── 檢查 .env ──
if [ ! -f ".env" ]; then
    if [ -f ".env.example" ]; then
        echo -e "${YELLOW}⚠️  找不到 .env，從 .env.example 複製...${NC}"
        cp .env.example .env
        echo -e "${RED}❌ 請先填入 .env 的 API 金鑰再重新執行${NC}"
        echo "   vi .env  或  notepad .env"
        exit 1
    else
        echo -e "${RED}❌ 找不到 .env 和 .env.example${NC}"
        exit 1
    fi
fi
echo -e "${GREEN}✅ .env 存在${NC}"

if $LOCAL_MODE; then
    # ══ 直接 Python 模式 ══
    echo -e "\n${YELLOW}【本地 Python 模式】${NC}"

    # 檢查 Python
    python3 --version || { echo -e "${RED}❌ 找不到 python3${NC}"; exit 1; }

    # 安裝套件
    echo "📦 安裝套件..."
    pip install -r requirements.txt -q

    # 初始化 DB
    echo "🗄️  初始化資料庫..."
    python3 init_db.py

    # 驗證設定
    echo "🔍 驗證設定..."
    python3 config.py

    echo -e "\n${GREEN}✅ 部署完成！${NC}"
    echo "啟動指令："
    echo "  模擬：python run_daily.py --schedule --sim"
    echo "  真實：python run_daily.py --schedule --live"

else
    # ══ Docker 模式 ══
    echo -e "\n${YELLOW}【Docker 模式】${NC}"

    # 檢查 Docker
    docker --version || { echo -e "${RED}❌ 找不到 Docker${NC}"; exit 1; }
    docker compose version 2>/dev/null || docker-compose --version || \
        { echo -e "${RED}❌ 找不到 docker compose${NC}"; exit 1; }

    # 建立目錄
    mkdir -p data logs certs
    echo -e "${GREEN}✅ data/ logs/ certs/ 目錄已建立${NC}"

    # 說明 CA 憑證
    if [ ! -f "certs/Sinopac.pfx" ]; then
        echo -e "${YELLOW}⚠️  certs/Sinopac.pfx 不存在${NC}"
        echo "   真實下單需要把 Sinopac.pfx 放到 certs/ 目錄"
        echo "   模擬模式可以忽略"
    fi

    # 更新 .env 的路徑設定
    grep -q "UPSTOCK_DB_PATH"    .env || echo "UPSTOCK_DB_PATH=/app/data/upStock.db"    >> .env
    grep -q "MASTERLINK_DB_PATH" .env || echo "MASTERLINK_DB_PATH=/app/data/masterlink.db" >> .env
    grep -q "SHIOAJI_CA_PATH"    .env || echo "SHIOAJI_CA_PATH=/app/certs/Sinopac.pfx"  >> .env

    # Pull 最新 image
    IMAGE="ghcr.io/你的帳號/stock-trader:latest"
    echo "📥 拉取 Docker image..."
    docker pull $IMAGE 2>/dev/null || {
        echo -e "${YELLOW}⚠️  無法拉取 image，改用本地 build...${NC}"
        docker build -t stock-trader:latest .
        # 更新 docker-compose.yml 使用本地 image
        sed -i 's|image:.*|image: stock-trader:latest|' docker-compose.yml
    }

    # 初始化 DB（在 container 內執行）
    echo "🗄️  初始化資料庫..."
    docker run --rm \
        --env-file .env \
        -v "$(pwd)/data:/app/data" \
        $IMAGE python init_db.py || \
    docker run --rm \
        --env-file .env \
        -v "$(pwd)/data:/app/data" \
        stock-trader:latest python init_db.py

    # 啟動
    echo "🚀 啟動服務..."
    docker compose up -d 2>/dev/null || docker-compose up -d

    echo -e "\n${GREEN}✅ Docker 部署完成！${NC}"
    echo ""
    echo "常用指令："
    echo "  看 log：    docker compose logs -f"
    echo "  停止：      docker compose down"
    echo "  重啟：      docker compose restart"
    echo "  查委託：    docker compose exec stock_trader python check_orders.py --sim"
    echo "  今日回測：  docker compose exec stock_trader python today_backtest.py --auto"
fi
