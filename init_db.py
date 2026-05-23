"""
init_db.py
===========
首次部署時初始化資料庫結構
Docker entrypoint 或新環境部署時執行

用法：
  python init_db.py              → 初始化兩個 DB
  python init_db.py --check      → 只檢查 DB 狀態，不修改
"""

import sys, os, sqlite3, logging
from dotenv import load_dotenv

load_dotenv()
logging.basicConfig(level=logging.INFO,
                    format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger(__name__)

UPSTOCK_DB    = os.getenv("UPSTOCK_DB_PATH",    "upStock.db")
MASTERLINK_DB = os.getenv("MASTERLINK_DB_PATH", "masterlink.db")


def init_upstock_db():
    """
    建立 upStock.db 的資料表結構
    （ticks / daily_prices / stocks）
    """
    conn = sqlite3.connect(UPSTOCK_DB)
    cur  = conn.cursor()

    cur.execute("""
        CREATE TABLE IF NOT EXISTS ticks (
            ts        TIMESTAMP NOT NULL,
            code      TEXT      NOT NULL,
            close     REAL,
            volume    INTEGER,
            bid_price REAL,
            ask_price REAL,
            PRIMARY KEY (ts, code)
        )
    """)

    cur.execute("""
        CREATE TABLE IF NOT EXISTS daily_prices (
            證券代號  TEXT,
            日期      TIMESTAMP,
            收盤價    REAL,
            最高價    REAL,
            最低價    REAL,
            開盤價    REAL,
            成交股數  INTEGER,
            成交金額  INTEGER,
            股價振幅  REAL,
            漲跌價差  REAL,
            昨日收盤價 REAL,
            PRIMARY KEY (證券代號, 日期)
        )
    """)

    cur.execute("""
        CREATE TABLE IF NOT EXISTS stocks (
            code      TEXT PRIMARY KEY,
            name      TEXT,
            category  TEXT,
            day_trade TEXT
        )
    """)

    cur.execute("CREATE INDEX IF NOT EXISTS idx_ticks_code_ts ON ticks (code, ts)")
    cur.execute("CREATE INDEX IF NOT EXISTS idx_dp_date ON daily_prices (日期)")

    conn.commit()
    conn.close()
    log.info(f"✅ upStock.db 初始化完成：{UPSTOCK_DB}")


def init_masterlink_db():
    """建立 masterlink.db（分點資料）"""
    try:
        import db as db_module
        db_module.DB_PATH = MASTERLINK_DB
        db_module.init_db(MASTERLINK_DB)
        log.info(f"✅ masterlink.db 初始化完成：{MASTERLINK_DB}")
    except ImportError:
        # 直接建
        conn = sqlite3.connect(MASTERLINK_DB)
        cur  = conn.cursor()
        cur.execute("""
            CREATE TABLE IF NOT EXISTS branches (
                a           TEXT NOT NULL,
                b           TEXT NOT NULL,
                broker_name TEXT,
                branch_name TEXT,
                PRIMARY KEY (a, b)
            )
        """)
        cur.execute("""
            CREATE TABLE IF NOT EXISTS daily_flows (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                trade_date  TEXT    NOT NULL,
                broker_name TEXT,
                branch_name TEXT,
                a           TEXT,
                b           TEXT,
                side        TEXT,
                stock_id    TEXT,
                stock_name  TEXT,
                buy_amt     INTEGER DEFAULT 0,
                sell_amt    INTEGER DEFAULT 0,
                net_amt     INTEGER DEFAULT 0
            )
        """)
        cur.execute("""
            CREATE INDEX IF NOT EXISTS idx_flows_date_stock
            ON daily_flows (trade_date, stock_id)
        """)
        conn.commit()
        conn.close()
        log.info(f"✅ masterlink.db 初始化完成：{MASTERLINK_DB}")


def check_db_status():
    """檢查兩個 DB 的狀態"""
    print("\n【資料庫狀態】")
    print("="*50)

    for db_path, name in [(UPSTOCK_DB, "upStock.db"), (MASTERLINK_DB, "masterlink.db")]:
        if not os.path.exists(db_path):
            print(f"  ❌ {name}：不存在（{db_path}）")
            continue

        size_mb = os.path.getsize(db_path) / 1024 / 1024
        conn    = sqlite3.connect(db_path)
        cur     = conn.cursor()
        tables  = cur.execute(
            "SELECT name FROM sqlite_master WHERE type='table'"
        ).fetchall()
        tables  = [t[0] for t in tables]

        counts = {}
        for t in tables:
            try:
                n = cur.execute(f"SELECT COUNT(*) FROM {t}").fetchone()[0]
                counts[t] = n
            except Exception:
                counts[t] = "?"
        conn.close()

        status = "✅" if tables else "⚠️  空"
        print(f"  {status} {name}  {size_mb:.1f}MB")
        for t, n in counts.items():
            print(f"       {t:<20} {n:>8,} 筆")

    print()


def main():
    args     = sys.argv[1:]
    check_only = "--check" in args

    print("╔══════════════════════════════════════════╗")
    print("║  資料庫初始化工具                         ║")
    print("╚══════════════════════════════════════════╝")
    print(f"  upStock.db    → {UPSTOCK_DB}")
    print(f"  masterlink.db → {MASTERLINK_DB}")
    print()

    if check_only:
        check_db_status()
        return

    # 確保目錄存在
    for db_path in [UPSTOCK_DB, MASTERLINK_DB]:
        os.makedirs(os.path.dirname(db_path) if os.path.dirname(db_path) else ".", exist_ok=True)

    init_upstock_db()
    init_masterlink_db()
    check_db_status()

    print("✅ 初始化完成！接下來：")
    print("  1. 確認 .env 設定（python config.py）")
    print("  2. 首次爬取分點資料（python run_daily.py --eod）")
    print("  3. 啟動排程（python run_daily.py --schedule --sim）")

if __name__ == "__main__":
    main()
