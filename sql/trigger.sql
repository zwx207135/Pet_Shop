-- ============================================================
-- trigger.sql
-- PetCare 宠物店管理系统 · 第三阶段第11周（成员B：订单与销售主线）
--
-- 本文件汇总第三阶段触发器。当前含成员B的对象：
--   dbo.trg_Orders_CompletionRule  订单完成规则触发器
-- （成员A 的“库存审计触发器”待合并到本文件。）
--
-- 规则说明（AFTER UPDATE，支持多行，结合 inserted/deleted 判断）：
--   1. 已完成订单为终态：对已完成的订单再次 UPDATE（含重复完成、改回未完成）一律拒绝；
--   2. 完成时（未完成 -> 已完成）订单必须至少有一条明细；
--   3. 明细商品必须为“在售”且数量 > 0；
--   4. 订单金额必须等于明细小计之和且为正；
--   5. 完成所需库存必须充足（每种商品的订购总量 <= 当前库存）。
--
-- 边界说明：
--   · 下单即完成（INSERT 时 status 直接为“已完成”）由第12周订单事务统一保证，
--     本触发器只守护“未完成 -> 已完成”的完成动作；
--   · 库存扣减由第12周事务在状态置完成后执行（带库存条件的 UPDATE），
--     因此本触发器读到的是“尚未扣减”的库存，检查是有效的；
--   · 折扣率/折扣金额应在完成前写入，完成后订单不可再修改。
-- ============================================================

USE PetCareDB;
GO

CREATE OR ALTER TRIGGER dbo.trg_Orders_CompletionRule
ON dbo.Orders
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- 规则 1：已完成订单为终态，禁止重复完成或改回未完成
    IF EXISTS (
        SELECT 1
        FROM deleted d
        JOIN inserted i ON i.order_id = d.order_id
        WHERE d.order_status = N'已完成'
    )
    BEGIN
        RAISERROR(N'已完成订单不能重复完成，也不能改回未完成', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- 仅当存在“未完成 -> 已完成”的完成动作时才继续校验
    IF NOT EXISTS (
        SELECT 1
        FROM deleted d
        JOIN inserted i ON i.order_id = d.order_id
        WHERE d.order_status <> N'已完成'
          AND i.order_status = N'已完成'
    )
        RETURN;

    -- 规则 2：完成时订单必须至少有一条明细
    IF EXISTS (
        SELECT 1
        FROM deleted d
        JOIN inserted i ON i.order_id = d.order_id
        WHERE d.order_status <> N'已完成'
          AND i.order_status = N'已完成'
          AND NOT EXISTS (SELECT 1 FROM dbo.OrderDetail od WHERE od.order_id = i.order_id)
    )
    BEGIN
        RAISERROR(N'订单没有明细，不能完成', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- 规则 3：明细商品必须在售且数量为正
    IF EXISTS (
        SELECT 1
        FROM deleted d
        JOIN inserted i      ON i.order_id = d.order_id
        JOIN dbo.OrderDetail od ON od.order_id = i.order_id
        JOIN dbo.Product p      ON p.product_id = od.product_id
        WHERE d.order_status <> N'已完成'
          AND i.order_status = N'已完成'
          AND (p.status <> N'在售' OR od.quantity <= 0)
    )
    BEGIN
        RAISERROR(N'订单包含停售商品或非法数量，不能完成', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- 规则 4：订单金额必须等于明细小计之和且为正
    IF EXISTS (
        SELECT 1
        FROM deleted d
        JOIN inserted i ON i.order_id = d.order_id
        WHERE d.order_status <> N'已完成'
          AND i.order_status = N'已完成'
          AND (i.total_amount <= 0
               OR i.total_amount <> (SELECT ISNULL(SUM(od.subtotal), 0)
                                     FROM dbo.OrderDetail od
                                     WHERE od.order_id = i.order_id))
    )
    BEGIN
        RAISERROR(N'订单金额与明细不一致或非正，不能完成', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- 规则 5：完成所需库存充足（按商品汇总需求量，逐商品比较）
    IF EXISTS (
        SELECT 1
        FROM (
            SELECT od.product_id, SUM(od.quantity) AS need_qty
            FROM deleted d
            JOIN inserted i        ON i.order_id = d.order_id
            JOIN dbo.OrderDetail od ON od.order_id = i.order_id
            WHERE d.order_status <> N'已完成'
              AND i.order_status = N'已完成'
            GROUP BY od.product_id
        ) req
        JOIN dbo.Inventory inv ON inv.product_id = req.product_id
        WHERE inv.quantity < req.need_qty
    )
    BEGIN
        RAISERROR(N'库存不足，不能完成订单', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;
END;
GO
