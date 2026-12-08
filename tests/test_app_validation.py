"""表单校验与业务层 DB 无关的校验/合并逻辑（成员B）。

覆盖：
- ``parse_int`` / ``parse_decimal``：非整数、负数、超长、空值 -> VALIDATION_ERROR；
- 表单层 ``_parse_items``：跳过空商品、数量校验、空明细拦截；
- ``order_service.create_order`` 的 DB 无关部分：支付方式校验、重复商品合并。
  （第13周整合后 create_order 直接写库并调用库内函数，完整下单流程见集成验证。）
"""

from __future__ import annotations

import pytest

from dao import DAOError

from app.routes.orders import _parse_items
from app.services import order_service
from app.services.validation import parse_decimal, parse_int


# ---------- parse_int / parse_decimal ----------

def test_parse_int_ok():
    assert parse_int("3", "数量") == 3


def test_parse_int_non_int_raises_validation():
    with pytest.raises(DAOError) as ei:
        parse_int("abc", "数量")
    assert ei.value.code == "VALIDATION_ERROR"


def test_parse_int_negative_raises_validation():
    with pytest.raises(DAOError) as ei:
        parse_int("-1", "数量", minimum=1)
    assert ei.value.code == "VALIDATION_ERROR"


def test_parse_int_empty_raises_validation():
    with pytest.raises(DAOError) as ei:
        parse_int("", "数量")
    assert ei.value.code == "VALIDATION_ERROR"


def test_parse_decimal_ok():
    from decimal import Decimal

    assert parse_decimal("39.90", "价格") == Decimal("39.90")


def test_parse_decimal_non_numeric_raises_validation():
    with pytest.raises(DAOError) as ei:
        parse_decimal("abc", "金额")
    assert ei.value.code == "VALIDATION_ERROR"


# ---------- _parse_items（表单层）----------

def test_parse_items_skips_empty_and_parses_quantity():
    items = _parse_items(["P001", "", "P002"], ["2", "3", "1"])
    assert items == [("P001", 2), ("P002", 1)]


def test_parse_items_non_int_quantity_raises():
    with pytest.raises(DAOError) as ei:
        _parse_items(["P001"], ["abc"])
    assert ei.value.code == "VALIDATION_ERROR"


def test_parse_items_negative_quantity_raises():
    with pytest.raises(DAOError) as ei:
        _parse_items(["P001"], ["-5"])
    assert ei.value.code == "VALIDATION_ERROR"


def test_parse_items_all_empty_raises():
    with pytest.raises(DAOError) as ei:
        _parse_items(["", ""], ["", ""])
    assert ei.value.code == "VALIDATION_ERROR"


# ---------- order_service.create_order（DB 无关部分）----------

def test_create_order_rejects_invalid_pay_method():
    with pytest.raises(DAOError) as ei:
        order_service.create_order(member_id=None, pay_method="刷卡", items=[("P001", 1)])
    assert ei.value.code == "VALIDATION_ERROR"


def test_merge_items_combines_duplicates():
    merged = order_service._merge_items([("P001", 2), ("P002", 1), ("P002", 2)])
    assert merged == {"P001": 2, "P002": 3}
