"""订单业务（成员B）。

第三阶段整合：开单与完成分离。

- 开单只创建「未完成」订单（含折扣，折扣率/金额由库内标量函数
  ``fn_DiscountRate`` / ``fn_DiscountAmount`` 计算），不再扣库存；
- 完成订单调用存储过程 ``usp_CompleteOrder``，库存扣减、状态更新、
  销售流水在数据库内的事务里原子完成。
"""

from __future__ import annotations

from decimal import ROUND_HALF_UP, Decimal

from flask import session

from dao import DAOError, ErrorCode, OrderDAO
from dao.utils import cursor_scope

from app.extensions import get_db
from app.security import db_role
from app.services._procs import complete_order

PAY_METHODS = ("现金", "微信", "支付宝")


def _merge_items(items: list[tuple[str, int]]) -> dict[str, int]:
    """把重复商品合并为 {product_id: quantity}。"""
    merged: dict[str, int] = {}
    for pid, qty in items:
        merged[pid] = merged.get(pid, 0) + qty
    return merged


def list_orders(*, keyword=None, order_status=None, page=1, page_size=20):
    with get_db().read(db_role()) as conn:
        return OrderDAO().list(
            conn,
            keyword=keyword,
            order_status=order_status,
            page=page,
            page_size=page_size,
        )


def get_order(order_id: str, *, include_details: bool = True):
    with get_db().read(db_role()) as conn:
        order = OrderDAO().get(conn, order_id, include_details=include_details)
        if order is not None:
            # 补充第10周新增的折扣字段（开单时由库内函数写入）
            with cursor_scope(conn) as cur:
                cur.execute(
                    "SELECT discount_rate, discount_amount, actual_amount "
                    "FROM dbo.Orders WHERE order_id = ?;",
                    [order_id],
                )
                row = cur.fetchone()
                if row is not None:
                    order["discount_rate"] = row[0]
                    order["discount_amount"] = row[1]
                    order["actual_amount"] = row[2]
        return order


def create_order(*, member_id: str | None, pay_method: str, items: list[tuple[str, int]]) -> dict:
    """创建「未完成」订单（含明细与折扣），不扣库存。"""
    if pay_method not in PAY_METHODS:
        raise DAOError(ErrorCode.VALIDATION_ERROR, "支付方式不合法")

    merged = _merge_items(items)
    product_ids = sorted(merged)
    employee_id = session["employee_id"]

    with get_db().transaction(db_role()) as conn:
        with cursor_scope(conn) as cur:
            placeholders = ", ".join("?" for _ in product_ids)
            cur.execute(
                f"SELECT product_id, price, status "
                f"FROM dbo.Product WITH (UPDLOCK, ROWLOCK) "
                f"WHERE product_id IN ({placeholders}) ORDER BY product_id;",
                product_ids,
            )
            found = {row[0].rstrip(): row for row in cur.fetchall()}

            lines: list[dict] = []
            total = Decimal("0.00")
            for pid in product_ids:
                row = found.get(pid)
                if row is None:
                    raise DAOError(ErrorCode.NOT_FOUND, "商品不存在", context={"product_id": pid})
                price = Decimal(row[1])
                if row[2] != "在售":
                    raise DAOError(ErrorCode.BUSINESS_RULE_VIOLATION, "商品已停售", context={"product_id": pid})
                qty = merged[pid]
                lines.append({"product_id": pid, "quantity": qty, "unit_price": price})
                total += price * qty
            total = total.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)

            # 折扣由库内标量函数计算（会员身份 + 订单金额）
            cur.execute("SELECT dbo.fn_DiscountRate(?, ?);", [member_id, total])
            rate = Decimal(cur.fetchone()[0])
            cur.execute("SELECT dbo.fn_DiscountAmount(?, ?);", [total, rate])
            discount = Decimal(cur.fetchone()[0])

            cur.execute("SELECT NEXT VALUE FOR dbo.SEQ_Order;")
            order_id = "O" + f"{int(cur.fetchone()[0]):011d}"

            cur.execute(
                "INSERT INTO dbo.Orders (order_id, member_id, employee_id, order_type, "
                "total_amount, pay_method, order_status, discount_rate, discount_amount) "
                "VALUES (?, ?, ?, N'商品', ?, ?, N'未完成', ?, ?);",
                [order_id, member_id, employee_id, total, pay_method, rate, discount],
            )

            for line in lines:
                cur.execute("SELECT NEXT VALUE FOR dbo.SEQ_OrderDetail;")
                detail_id = "D" + f"{int(cur.fetchone()[0]):09d}"
                cur.execute(
                    "INSERT INTO dbo.OrderDetail (detail_id, order_id, product_id, quantity, unit_price) "
                    "VALUES (?, ?, ?, ?, ?);",
                    [detail_id, order_id, line["product_id"], line["quantity"], line["unit_price"]],
                )

    return get_order(order_id)


def update_status(order_id: str, status: str) -> None:
    """完成订单（唯一允许的状态变更）。"""
    if status == "已完成":
        complete_order(order_id)
        return
    raise DAOError(ErrorCode.BUSINESS_RULE_VIOLATION, "只能完成订单，不能改回未完成")
