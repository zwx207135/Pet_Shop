-- ============================================================
-- order_transaction.sql
-- PetCare 宠物店管理系统 · 第三阶段第12周（成员B：订单与销售主线）
--
-- 订单完成事务：dbo.usp_CompleteOrder
--   输入待完成订单编号，原子地完成“校验 -> 置已完成 -> 扣库存 -> 写销售流水”。
--
-- 事务边界与对象调用关系：
--   1. 本过程是订单完成业务的唯一入口，事务边界在过程内（BEGIN TRAN/COMMIT/ROLLBACK）；
--   2. 先 UPDATE Orders 置“已完成”，触发第11周触发器 trg_Orders_CompletionRule
--      （校验明细/商品/数量/金额/库存，此时库存尚未扣减，检查有效）；
--   3. 再按商品汇总需求量，用带库存条件的 UPDATE 扣减库存并写销售流水，
--      该条件 UPDATE 是并发安全的最终校验（rowcount=0 即库存不足则回滚）；
--   4. 任一步失败都由 TRY/CATCH 统一回滚，保证不会出现“扣了库存却没完成”或反之。
--
-- 错误码：
--   50010 订单不存在；50011 订单已完成（重复完成）；50012 无明细；50013 库存不足。
-- ============================================================

USE PetCareDB;
GO

CREATE OR ALTER PROCEDURE dbo.usp_CompleteOrder
    @order_id CHAR(12)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT <> 0 THROW 50100, N'请在无外层事务的连接上调用', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1. 锁定并读取订单头（UPDLOCK 防并发重复完成）
        DECLARE @order_status VARCHAR(10);
        SELECT @order_status = order_status
        FROM dbo.Orders WITH (UPDLOCK, ROWLOCK)
        WHERE order_id = @order_id;

        IF @order_status IS NULL
            THROW 50010, N'订单不存在', 1;
        IF @order_status = N'已完成'
            THROW 50011, N'订单已完成，不能重复完成', 1;

        -- 2. 明细非空
        IF NOT EXISTS (SELECT 1 FROM dbo.OrderDetail WHERE order_id = @order_id)
            THROW 50012, N'订单没有明细，不能完成', 1;

        -- 3. 置为已完成：触发 trg_Orders_CompletionRule（商品/数量/金额/库存校验）
        UPDATE dbo.Orders SET order_status = N'已完成' WHERE order_id = @order_id;

        -- 4. 逐商品扣减库存并写销售流水（带库存条件，并发安全）
        DECLARE @product_id CHAR(8), @need INT;
        DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT product_id, SUM(quantity)
            FROM dbo.OrderDetail
            WHERE order_id = @order_id
            GROUP BY product_id
            ORDER BY product_id;

        OPEN cur;
        FETCH NEXT FROM cur INTO @product_id, @need;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            UPDATE dbo.Inventory
            SET quantity = quantity - @need, update_time = GETDATE()
            WHERE product_id = @product_id AND quantity >= @need;

            IF @@ROWCOUNT = 0
                THROW 50013, N'库存不足，不能完成订单', 1;

            INSERT INTO dbo.InventoryLog (log_id, product_id, change_type, change_qty, remark)
            VALUES (
                'L' + RIGHT('000000000' + CAST(NEXT VALUE FOR dbo.SEQ_InventoryLog AS VARCHAR(10)), 9),
                @product_id, N'销售', -@need, N'订单' + RTRIM(@order_id)
            );

            FETCH NEXT FROM cur INTO @product_id, @need;
        END;
        CLOSE cur;
        DEALLOCATE cur;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
