USE PetCareDB_test;
SELECT @@SPID AS B;
SET LOCK_TIMEOUT 60000;
-- B1 等待A2放行。该过程内部加5件并记录补货状态、流水和审计。
EXEC dbo.usp_ReceiveRestock 'RO_STAGE3_01';
-- B2 查看库存和单据。A回滚时订单保持未完成。
SELECT * FROM dbo.Inventory WHERE product_id='S3P00001';
SELECT * FROM dbo.RestockOrder WHERE restock_id='RO_STAGE3_01';
SELECT * FROM dbo.Orders WHERE order_id='TO_STAGE3_01';
SET LOCK_TIMEOUT -1;
SELECT @@TRANCOUNT AS remaining_transactions;
