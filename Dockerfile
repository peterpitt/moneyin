# ════════════════════════════════════════════
# 台股自動當沖系統 Dockerfile
# Base: Python 3.11 slim（輕量，約 200MB）
# ════════════════════════════════════════════

FROM python:3.11-slim

# 設定時區（台灣 UTC+8）
ENV TZ=Asia/Taipei
RUN apt-get update && apt-get install -y \
    tzdata \
    curl \
    && ln -snf /usr/share/zoneinfo/$TZ /etc/localtime \
    && echo $TZ > /etc/timezone \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# 工作目錄
WORKDIR /app

# 先複製 requirements，利用 Docker layer cache
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# 複製程式碼（不含機密檔案）
COPY config.py .
COPY run_daily.py .
COPY final_stockpoint.py .
COPY smart_screener.py .
COPY intraday_scanner.py .
COPY live_trader.py .
COPY today_backtest.py .
COPY check_orders.py .
COPY db.py .
COPY database.py .
COPY init_db.py .

# 建立資料目錄（掛載點）
RUN mkdir -p /app/data /app/certs /app/logs

# 環境變數預設值（機密由 .env 或 docker run -e 傳入）
ENV UPSTOCK_DB_PATH=/app/data/upStock.db
ENV MASTERLINK_DB_PATH=/app/data/masterlink.db
ENV LOG_DIR=/app/logs

# 健康檢查
HEALTHCHECK --interval=60s --timeout=10s --start-period=30s --retries=3 \
    CMD python -c "import config; issues=[w for w in config.validate() if w.startswith('❌')]; exit(1 if issues else 0)"

# 啟動入口
ENTRYPOINT ["python"]
CMD ["run_daily.py", "--schedule", "--sim"]
