-- ============================================================
-- call_w10.sql
-- 第10周调用与测试脚本（成员B：销售统计 / 销售汇总 / 折扣）
-- 覆盖：正常输入、错误日期、无销售区间、散客、非法金额、非法折扣率、重复调用。
--
-- 说明：本脚本用于生成 result/ 下的执行证据；请逐段执行并保存输出，
--       对照每段注释中的“预期结果”核对实际结果。
-- ============================================================

USE PetCareDB;
GO

/* ========================================================
   1. 销售统计存储过程 usp_SalesStatistics
   ======================================================== */
-- 正例：全量范围（预期：2 单，销量 2，销售额 147.90，折扣 0，成交 147.90）
EXEC dbo.usp_SalesStatistics @start_date = '2025-01-01', @end_date = '2025-12-31';
GO

-- 正例：单日范围（预期：同上，2 单）
EXEC dbo.usp_SalesStatistics @start_date = '2025-01-01', @end_date = '2025-01-01';
GO

-- 反例：开始日期晚于结束日期（预期：报错 50002，不返回结果集）
EXEC dbo.usp_SalesStatistics @start_date = '2025-12-31', @end_date = '2025-01-01';
GO

-- 反例：无销售记录的区间（预期：汇总返回 1 行全 0，商品明细为空集）
EXEC dbo.usp_SalesStatistics @start_date = '2026-01-01', @end_date = '2026-01-02';
GO

-- 重复调用验证：同一参数连续调用两次，结果一致（过程只读，不产生副作用）
EXEC dbo.usp_SalesStatistics @start_date = '2025-01-01', @end_date = '2025-01-01';
GO

/* ========================================================
   2. 销售汇总表值函数 fn_SalesSummary（在 SELECT 中调用）
   ======================================================== */
-- 正例：全量范围（预期：P001 销量1/128.00、P002 销量1/19.90）
SELECT * FROM dbo.fn_SalesSummary('2025-01-01', '2025-12-31')
ORDER BY sales_amount DESC;
GO

-- 正例：单日范围（预期：同上）
SELECT * FROM dbo.fn_SalesSummary('2025-01-01', '2025-01-01');
GO

-- 反例：无销售区间（预期：空结果集）
SELECT * FROM dbo.fn_SalesSummary('2026-01-01', '2026-01-02');
GO

/* ========================================================
   3. 折扣函数 fn_DiscountRate / fn_DiscountAmount
   ======================================================== */
-- 会员 M001 金额 128：95 折 → 0.9500
SELECT dbo.fn_DiscountRate('M001', 128.00) AS rate;
-- 会员 M001 金额 300：9 折 → 0.9000
SELECT dbo.fn_DiscountRate('M001', 300.00) AS rate;
-- 会员 M001 金额 600：85 折 → 0.8500
SELECT dbo.fn_DiscountRate('M001', 600.00) AS rate;
-- 散客（NULL）→ 1.0000
SELECT dbo.fn_DiscountRate(NULL, 128.00) AS rate;
-- 不存在的会员 M999 → 1.0000
SELECT dbo.fn_DiscountRate('M999', 128.00) AS rate;
-- 非法金额（0）→ 1.0000
SELECT dbo.fn_DiscountRate('M001', 0.00) AS rate;
GO

-- 折扣金额：128 × (1 - 0.95) = 6.40
SELECT dbo.fn_DiscountAmount(128.00, 0.9500) AS discount;
-- 无折扣（rate=1）→ 0.00
SELECT dbo.fn_DiscountAmount(128.00, 1.0000) AS discount;
-- 非法折扣率 0 → 0.00
SELECT dbo.fn_DiscountAmount(128.00, 0.0000) AS discount;
-- 非法折扣率 1.2 → 0.00
SELECT dbo.fn_DiscountAmount(128.00, 1.2000) AS discount;
GO

/* ========================================================
   4. 折扣落到订单（演示：把历史订单 O2025010101 记为 95 折）
      预期：discount_rate=0.9500，discount_amount=6.40，actual_amount=121.60
   ======================================================== */
UPDATE dbo.Orders
SET discount_rate   = dbo.fn_DiscountRate(member_id, total_amount),
    discount_amount = dbo.fn_DiscountAmount(total_amount,
                          dbo.fn_DiscountRate(member_id, total_amount))
WHERE order_id = 'O2025010101';

SELECT order_id, total_amount, discount_rate, discount_amount, actual_amount
FROM dbo.Orders
WHERE order_id = 'O2025010101';
GO

-- 复原：把该订单折扣重置为无折扣，保持样例库基线不变
UPDATE dbo.Orders
SET discount_rate = 1.0000, discount_amount = 0.00
WHERE order_id = 'O2025010101';
GO
