USE PetCareDB_test;
-- 每轮先 py scripts/reset_stage3.py。顺序 A1 -> B1(等待) -> A2 -> B2。
-- A1 订单会话：P扣2并改订单状态，暂不提交。
SELECT @@SPID AS A;
UPDATE dbo.OrderDetail SET quantity=2 WHERE order_id='TO_STAGE3_01';
UPDATE dbo.Orders SET total_amount=20 WHERE order_id='TO_STAGE3_01';
BEGIN TRAN;
UPDATE dbo.Orders SET order_status=N'已完成' WHERE order_id='TO_STAGE3_01';
UPDATE dbo.Inventory SET quantity=quantity-2 WHERE product_id='S3P00001' AND quantity>=2;
-- 暂停，执行B1；运行 inspect_locks.sql 后，单独执行 A2。
-- A2 第一轮提交，最终P=13；第二轮将COMMIT换成ROLLBACK，最终P=15。
COMMIT;
SELECT @@TRANCOUNT AS remaining_transactions;
