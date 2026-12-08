-- ============================================================
-- procedure.sql
-- PetCare 宠物店管理系统 · 第三阶段第10周（成员B：订单与销售主线）
--
-- 本文件汇总第三阶段存储过程。当前含成员B的对象：
--   dbo.usp_SalesStatistics  销售统计存储过程
--   dbo.usp_AdjustInventory 库存调整（张文欣）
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

CREATE OR ALTER PROCEDURE dbo.usp_AdjustInventory
 @product_id CHAR(8),@change_qty INT,@reason NVARCHAR(100),@employee_id CHAR(8)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 50100,N'请在无外层事务的连接上调用',1;
 IF @change_qty IS NULL OR @change_qty=0 THROW 50101,N'调整数量不能为零或空',1;
 IF NULLIF(LTRIM(RTRIM(@reason)),N'') IS NULL THROW 50102,N'调整原因不能为空',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Employee WHERE employee_id=@employee_id) THROW 50103,N'操作员工不存在',1;
 DECLARE @old_actor SQL_VARIANT=SESSION_CONTEXT(N'employee_id');
 BEGIN TRY
  BEGIN TRAN;
  IF NOT EXISTS(SELECT 1 FROM dbo.Product WHERE product_id=@product_id) THROW 50104,N'商品不存在',1;
  EXEC sys.sp_set_session_context N'employee_id',@employee_id;
  UPDATE dbo.Inventory SET quantity=quantity+@change_qty,update_time=GETDATE()
  WHERE product_id=@product_id AND CAST(quantity AS BIGINT)+@change_qty BETWEEN 0 AND 2147483647;
  IF @@ROWCOUNT<>1 THROW 50105,N'库存不足、库存行不存在或数量溢出',1;
  INSERT dbo.InventoryLog(log_id,product_id,change_type,change_qty,remark)
  VALUES('L'+RIGHT('000000000'+CAST(NEXT VALUE FOR dbo.SEQ_InventoryLog AS VARCHAR(10)),9),
     @product_id,CASE WHEN @change_qty>0 THEN N'入库' ELSE N'销售' END,@change_qty,@reason);
  COMMIT;
  EXEC sys.sp_set_session_context N'employee_id',@old_actor;
  SELECT * FROM dbo.Inventory WHERE product_id=@product_id;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  EXEC sys.sp_set_session_context N'employee_id',@old_actor;
  THROW;
 END CATCH;
END;
GO
