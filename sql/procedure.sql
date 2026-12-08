-- ============================================================
-- procedure.sql
-- PetCare 宠物店管理系统 · 第三阶段第10周（成员B：订单与销售主线）
--
-- 本文件汇总第三阶段存储过程。当前含成员B的对象：
--   dbo.usp_SalesStatistics  销售统计存储过程
-- （成员A 的“库存调整存储过程”待合并到本文件。）
--
-- 销售统计口径：
--   · 只统计已完成（order_status = '已完成'）的商品订单；
--   · 日期范围含开始日期与结束日期当天（end_date 当日 23:59:59 之前计入）；
--   · 无销售记录时，汇总返回一行 0，商品明细返回空集。
--
-- 运行前提：已执行 sql/10_discount_columns.sql（Orders 含 discount_amount/actual_amount）。
-- ============================================================

USE PetCareDB;
GO

CREATE OR ALTER PROCEDURE dbo.usp_SalesStatistics
    @start_date DATE,
    @end_date   DATE
AS
BEGIN
    SET NOCOUNT ON;

    -- 输入检查：空值与非法日期范围
    IF @start_date IS NULL OR @end_date IS NULL
        THROW 50001, N'开始日期与结束日期不能为空', 1;
    IF @start_date > @end_date
        THROW 50002, N'开始日期不能晚于结束日期', 1;

    -- ========================================================
    -- 结果集 1：汇总（订单数、销售数量、销售金额、折扣金额、成交金额）
    -- 按订单先聚合，再跨订单求和，避免多明细订单的折扣/成交价被重复累计。
    -- ========================================================
    SELECT
        COUNT(*)                          AS order_count,
        ISNULL(SUM(x.total_qty), 0)       AS total_qty,
        ISNULL(SUM(x.total_amount), 0)    AS total_amount,
        ISNULL(SUM(x.discount_amount), 0) AS total_discount,
        ISNULL(SUM(x.actual_amount), 0)   AS actual_amount
    FROM (
        SELECT
            o.order_id,
            o.total_amount,
            o.discount_amount,
            o.actual_amount,
            SUM(d.quantity) AS total_qty
        FROM dbo.Orders o
        JOIN dbo.OrderDetail d ON d.order_id = o.order_id
        WHERE o.order_time >= @start_date
          AND o.order_time <  DATEADD(day, 1, @end_date)
          AND o.order_status = N'已完成'
        GROUP BY o.order_id, o.total_amount, o.discount_amount, o.actual_amount
    ) AS x;

    -- ========================================================
    -- 结果集 2：各商品销售情况（销量、销售额、涉及订单数）
    -- ========================================================
    SELECT
        RTRIM(p.product_id)          AS product_id,
        p.product_name,
        ISNULL(SUM(d.quantity), 0)   AS sold_qty,
        ISNULL(SUM(d.subtotal), 0)   AS sales_amount,
        COUNT(DISTINCT o.order_id)   AS order_count
    FROM dbo.Orders o
    JOIN dbo.OrderDetail d ON d.order_id = o.order_id
    JOIN dbo.Product p     ON p.product_id = d.product_id
    WHERE o.order_time >= @start_date
      AND o.order_time <  DATEADD(day, 1, @end_date)
      AND o.order_status = N'已完成'
    GROUP BY p.product_id, p.product_name
    ORDER BY sales_amount DESC, p.product_id;
END;
GO
