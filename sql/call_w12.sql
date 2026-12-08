-- ============================================================
-- call_w12.sql
-- 第12周调用与测试脚本（成员B：订单完成事务）
-- 覆盖：正常提交、重复调用、订单不存在、无明细、库存不足（回滚）。
--
-- 运行前：已执行 order_transaction.sql（创建 usp_CompleteOrder）。
-- 运行方式：sqlcmd -S localhost -E -C -I -f 65001 -i sql/call_w12.sql
-- （不要加 -b：含故意触发拒绝的正反例）。
-- ============================================================

USE PetCareDB;
GO

-- 重置基线（测试库已知基线：P001=20、P003=15），清理上次运行残留的 T12 测试数据
UPDATE dbo.Inventory SET quantity = 20 WHERE product_id = 'P001';
UPDATE dbo.Inventory SET quantity = 15 WHERE product_id = 'P003';
DELETE FROM dbo.InventoryLog WHERE remark LIKE N'订单T12%';
DELETE FROM dbo.OrderDetail WHERE order_id LIKE 'T12%';
DELETE FROM dbo.Orders WHERE order_id LIKE 'T12%';
GO

/* ========================================================
   用例 1：正常提交
   初始：P001 库存 20。插入未完成订单 T1200000001（P001×2，金额 256.00）。
   预期：完成成功；订单状态“已完成”；P001 库存 20 -> 18；多一条销售流水。
   ======================================================== */
SELECT quantity AS P001_before FROM dbo.Inventory WHERE product_id = 'P001';
INSERT INTO dbo.Orders (order_id, member_id, employee_id, order_type, order_time, total_amount, pay_method, order_status)
VALUES ('T1200000001', 'M001', 'E002', N'商品', GETDATE(), 256.00, N'现金', N'未完成');
INSERT INTO dbo.OrderDetail (detail_id, order_id, product_id, quantity, unit_price)
VALUES ('T12D000001', 'T1200000001', 'P001', 2, 128.00);
GO

EXEC dbo.usp_CompleteOrder @order_id = 'T1200000001';
GO

SELECT order_id, order_status FROM dbo.Orders WHERE order_id = 'T1200000001';
SELECT quantity AS P001_after FROM dbo.Inventory WHERE product_id = 'P001';
SELECT TOP 1 product_id, change_type, change_qty, remark FROM dbo.InventoryLog
WHERE product_id = 'P001' ORDER BY change_time DESC;
GO

/* ========================================================
   用例 2：重复调用（同一订单再次完成）
   预期：拒绝，报“订单已完成，不能重复完成”
   ======================================================== */
EXEC dbo.usp_CompleteOrder @order_id = 'T1200000001';
GO

/* ========================================================
   用例 3：订单不存在
   预期：拒绝，报“订单不存在”
   ======================================================== */
EXEC dbo.usp_CompleteOrder @order_id = 'T9999999999';
GO

/* ========================================================
   用例 4：无明细
   预期：拒绝，报“订单没有明细，不能完成”
   ======================================================== */
INSERT INTO dbo.Orders (order_id, member_id, employee_id, order_type, order_time, total_amount, pay_method, order_status)
VALUES ('T1200000004', 'M001', 'E002', N'商品', GETDATE(), 0.00, N'现金', N'未完成');
GO
EXEC dbo.usp_CompleteOrder @order_id = 'T1200000004';
GO
DELETE FROM dbo.Orders WHERE order_id = 'T1200000004';
GO

/* ========================================================
   用例 5：库存不足（P003 订购 100，库存仅 15）——验证整单回滚
   初始：P003 库存 15。插入未完成订单 T1200000005（P003×100）。
   预期：拒绝（触发器报“库存不足”）；订单仍“未完成”；P003 库存仍为 15。
   ======================================================== */
SELECT quantity AS P003_before FROM dbo.Inventory WHERE product_id = 'P003';
INSERT INTO dbo.Orders (order_id, member_id, employee_id, order_type, order_time, total_amount, pay_method, order_status)
VALUES ('T1200000005', 'M001', 'E002', N'商品', GETDATE(), 4500.00, N'现金', N'未完成');
INSERT INTO dbo.OrderDetail (detail_id, order_id, product_id, quantity, unit_price)
VALUES ('T12D000005', 'T1200000005', 'P003', 100, 45.00);
GO

EXEC dbo.usp_CompleteOrder @order_id = 'T1200000005';
GO

SELECT order_id, order_status FROM dbo.Orders WHERE order_id = 'T1200000005';
SELECT quantity AS P003_after FROM dbo.Inventory WHERE product_id = 'P003';
GO

/* ========================================================
   清理：恢复基线（库存 + 删除测试订单、明细与销售流水）
   ======================================================== */
UPDATE dbo.Inventory SET quantity = 20 WHERE product_id = 'P001';
UPDATE dbo.Inventory SET quantity = 15 WHERE product_id = 'P003';
DELETE FROM dbo.InventoryLog WHERE remark LIKE N'订单T12%';
DELETE FROM dbo.OrderDetail WHERE order_id LIKE 'T12%';
DELETE FROM dbo.Orders WHERE order_id LIKE 'T12%';
GO
