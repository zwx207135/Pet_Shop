-- ============================================================
-- call_w11.sql
-- 第11周调用与测试脚本（成员B：订单完成规则触发器）
-- 覆盖：正常完成、明细为空、库存不足、金额不一致、停售商品、重复完成、
--       改回未完成、单条修改、多条修改（含整批回滚）。
--
-- 说明：本脚本逐段执行，每段注释给出“预期结果”；每个用例结束后清理测试数据，
--       不污染样例库。运行方式：sqlcmd -S localhost -E -C -I -f 65001 -i sql/call_w11.sql
-- （不要加 -b：本脚本含故意触发拒绝的正反例）。
-- ============================================================

USE PetCareDB;
GO

/* ========================================================
   用例 1：正常完成（未完成 -> 已完成，明细有效、库存充足）
   预期：完成成功，order_status 变为“已完成”
   ======================================================== */
INSERT INTO dbo.Orders (order_id, member_id, employee_id, order_type, order_time, total_amount, pay_method, order_status)
VALUES ('T1100000001', 'M001', 'E002', N'商品', GETDATE(), 256.00, N'现金', N'未完成');
INSERT INTO dbo.OrderDetail (detail_id, order_id, product_id, quantity, unit_price)
VALUES ('T11D000001', 'T1100000001', 'P001', 2, 128.00);
GO

UPDATE dbo.Orders SET order_status = N'已完成' WHERE order_id = 'T1100000001';
SELECT order_id, order_status FROM dbo.Orders WHERE order_id = 'T1100000001';
GO

-- 清理
DELETE FROM dbo.OrderDetail WHERE order_id = 'T1100000001';
DELETE FROM dbo.Orders WHERE order_id = 'T1100000001';
GO

/* ========================================================
   用例 2：明细为空（完成时无明细）
   预期：拒绝，报“订单没有明细，不能完成”
   ======================================================== */
INSERT INTO dbo.Orders (order_id, member_id, employee_id, order_type, order_time, total_amount, pay_method, order_status)
VALUES ('T1100000002', 'M001', 'E002', N'商品', GETDATE(), 0.00, N'现金', N'未完成');
GO

UPDATE dbo.Orders SET order_status = N'已完成' WHERE order_id = 'T1100000002';
GO

-- 清理
DELETE FROM dbo.Orders WHERE order_id = 'T1100000002';
GO

/* ========================================================
   用例 3：库存不足（P003 订购 100，库存仅 15）
   预期：拒绝，报“库存不足，不能完成订单”
   ======================================================== */
INSERT INTO dbo.Orders (order_id, member_id, employee_id, order_type, order_time, total_amount, pay_method, order_status)
VALUES ('T1100000003', 'M001', 'E002', N'商品', GETDATE(), 4500.00, N'现金', N'未完成');
INSERT INTO dbo.OrderDetail (detail_id, order_id, product_id, quantity, unit_price)
VALUES ('T11D000003', 'T1100000003', 'P003', 100, 45.00);
GO

UPDATE dbo.Orders SET order_status = N'已完成' WHERE order_id = 'T1100000003';
GO

-- 清理
DELETE FROM dbo.OrderDetail WHERE order_id = 'T1100000003';
DELETE FROM dbo.Orders WHERE order_id = 'T1100000003';
GO

/* ========================================================
   用例 4：金额不一致（明细小计 256，订单金额写成 100）
   预期：拒绝，报“订单金额与明细不一致或非正，不能完成”
   ======================================================== */
INSERT INTO dbo.Orders (order_id, member_id, employee_id, order_type, order_time, total_amount, pay_method, order_status)
VALUES ('T1100000004', 'M001', 'E002', N'商品', GETDATE(), 100.00, N'现金', N'未完成');
INSERT INTO dbo.OrderDetail (detail_id, order_id, product_id, quantity, unit_price)
VALUES ('T11D000004', 'T1100000004', 'P001', 2, 128.00);
GO

UPDATE dbo.Orders SET order_status = N'已完成' WHERE order_id = 'T1100000004';
GO

-- 清理
DELETE FROM dbo.OrderDetail WHERE order_id = 'T1100000004';
DELETE FROM dbo.Orders WHERE order_id = 'T1100000004';
GO

/* ========================================================
   用例 5：停售商品（先把 P003 停售，再尝试完成含 P003 的订单）
   预期：拒绝，报“订单包含停售商品或非法数量，不能完成”
   ======================================================== */
UPDATE dbo.Product SET status = N'停售' WHERE product_id = 'P003';
INSERT INTO dbo.Orders (order_id, member_id, employee_id, order_type, order_time, total_amount, pay_method, order_status)
VALUES ('T1100000005', 'M001', 'E002', N'商品', GETDATE(), 45.00, N'现金', N'未完成');
INSERT INTO dbo.OrderDetail (detail_id, order_id, product_id, quantity, unit_price)
VALUES ('T11D000005', 'T1100000005', 'P003', 1, 45.00);
GO

UPDATE dbo.Orders SET order_status = N'已完成' WHERE order_id = 'T1100000005';
GO

-- 清理并复原商品状态
DELETE FROM dbo.OrderDetail WHERE order_id = 'T1100000005';
DELETE FROM dbo.Orders WHERE order_id = 'T1100000005';
UPDATE dbo.Product SET status = N'在售' WHERE product_id = 'P003';
GO

/* ========================================================
   用例 6：重复完成（已完成订单再次完成）
   预期：拒绝，报“已完成订单不能重复完成，也不能改回未完成”
   ======================================================== */
UPDATE dbo.Orders SET order_status = N'已完成' WHERE order_id = 'O2025010101';
GO

/* ========================================================
   用例 7：改回未完成（已完成 -> 未完成）
   预期：拒绝，同上
   ======================================================== */
UPDATE dbo.Orders SET order_status = N'未完成' WHERE order_id = 'O2025010101';
GO

/* ========================================================
   用例 8：多条修改——一次完成两笔有效订单（多行处理）
   预期：两笔都成功变为“已完成”
   ======================================================== */
INSERT INTO dbo.Orders (order_id, member_id, employee_id, order_type, order_time, total_amount, pay_method, order_status)
VALUES ('T1100000008', 'M001', 'E002', N'商品', GETDATE(), 128.00, N'现金', N'未完成'),
       ('T1100000009', 'M002', 'E002', N'商品', GETDATE(), 19.90, N'现金', N'未完成');
INSERT INTO dbo.OrderDetail (detail_id, order_id, product_id, quantity, unit_price)
VALUES ('T11D000008', 'T1100000008', 'P001', 1, 128.00),
       ('T11D000009', 'T1100000009', 'P002', 1, 19.90);
GO

UPDATE dbo.Orders SET order_status = N'已完成'
WHERE order_id IN ('T1100000008', 'T1100000009');
SELECT order_id, order_status FROM dbo.Orders WHERE order_id IN ('T1100000008', 'T1100000009');
GO

-- 清理
DELETE FROM dbo.OrderDetail WHERE order_id IN ('T1100000008', 'T1100000009');
DELETE FROM dbo.Orders WHERE order_id IN ('T1100000008', 'T1100000009');
GO

/* ========================================================
   用例 9：多条修改——一有效一非法（P003 库存不足），整批回滚
   预期：拒绝，两笔都保持“未完成”（触发器原子拒绝整个 UPDATE）
   ======================================================== */
INSERT INTO dbo.Orders (order_id, member_id, employee_id, order_type, order_time, total_amount, pay_method, order_status)
VALUES ('T1100000010', 'M001', 'E002', N'商品', GETDATE(), 128.00, N'现金', N'未完成'),
       ('T1100000011', 'M001', 'E002', N'商品', GETDATE(), 4500.00, N'现金', N'未完成');
INSERT INTO dbo.OrderDetail (detail_id, order_id, product_id, quantity, unit_price)
VALUES ('T11D000010', 'T1100000010', 'P001', 1, 128.00),
       ('T11D000011', 'T1100000011', 'P003', 100, 45.00);
GO

UPDATE dbo.Orders SET order_status = N'已完成'
WHERE order_id IN ('T1100000010', 'T1100000011');
GO

SELECT order_id, order_status FROM dbo.Orders WHERE order_id IN ('T1100000010', 'T1100000011');
GO

-- 清理
DELETE FROM dbo.OrderDetail WHERE order_id IN ('T1100000010', 'T1100000011');
DELETE FROM dbo.Orders WHERE order_id IN ('T1100000010', 'T1100000011');
GO
