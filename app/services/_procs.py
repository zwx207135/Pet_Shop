"""数据库程序对象调用网关（成员B 第13周整合）。

第三阶段把销售统计、订单完成、折扣等业务下沉到 SQL Server 的过程/函数。
本模块只做“调用 + 错误翻译”，业务规则全部在数据库中，页面层仅调用。
"""

from __future__ import annotations

import re
from datetime import datetime
from typing import Any

import pyodbc

from dao import DAOError, ErrorCode
from dao.errors import translate_pyodbc_error
from dao.utils import cursor_scope, rows_to_dicts

from app.extensions import get_db


def _translate(exc: pyodbc.Error) -> DAOError:
    """把过程/触发器抛出的自定义错误（50000—50013）转成带友好文案的 DAOError。"""
    raw = " ".join(str(arg) for arg in getattr(exc, "args", ()))
    if re.search(r"\(50[01]\d\d\)", raw):
        match = re.search(r"\[SQL Server\](.*?)\s*\(\d+\)", raw)
        message = match.group(1).strip() if match else "订单操作失败"
        return DAOError(ErrorCode.BUSINESS_RULE_VIOLATION, message, detail=raw)
    return translate_pyodbc_error(exc)


def complete_order(order_id: str) -> None:
    """调用 usp_CompleteOrder 完成订单。

    库存扣减、状态更新、销售流水都在存储过程内的事务里原子完成，
    因此这里用自动提交连接，让过程自管事务边界。
    """
    with get_db().read("clerk") as conn:
        with cursor_scope(conn) as cur:
            try:
                cur.execute("EXEC dbo.usp_CompleteOrder ?;", [order_id])
            except pyodbc.Error as exc:
                raise _translate(exc) from exc


def sales_summary(
    start: datetime | None = None,
    end: datetime | None = None,
    limit: int | None = None,
) -> list[dict[str, Any]]:
    """调用 fn_SalesSummary 汇总各商品销量/销售额/订单数。"""
    start = start or datetime(1900, 1, 1)
    end = end or datetime(2100, 12, 31)  # 避开 DATEADD(day,1,@end) 对 DATE 上限的溢出
    with get_db().read("manager") as conn:
        with cursor_scope(conn) as cur:
            cur.execute(
                "SELECT product_id, product_name, sold_qty, sales_amount, order_count "
                "FROM dbo.fn_SalesSummary(?, ?) "
                "ORDER BY sales_amount DESC, product_id;",
                [start, end],
            )
            rows = rows_to_dicts(cur)
    if limit is not None:
        rows = rows[:limit]
    return rows
