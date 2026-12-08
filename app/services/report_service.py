"""统计报表业务（成员B）。店长专用：经营数据查看。

第13周整合：商品销售报表改为调用数据库表值函数 ``fn_SalesSummary``，
统计逻辑下沉到 SQL Server，页面层只做调用。
"""

from __future__ import annotations

from datetime import datetime

from dao import ReportDAO

from app.extensions import get_db
from app.services._procs import sales_summary


def product_sales(*, start: datetime | None = None, end: datetime | None = None, limit: int | None = None):
    return sales_summary(start=start, end=end, limit=limit)


def inventory_status(*, low_stock_only: bool = False):
    with get_db().read("manager") as conn:
        return ReportDAO().inventory_status(conn, low_stock_only=low_stock_only)


def member_consumption(*, member_id: str | None = None, limit: int | None = None):
    with get_db().read("manager") as conn:
        return ReportDAO().member_consumption(conn, member_id=member_id, limit=limit)
