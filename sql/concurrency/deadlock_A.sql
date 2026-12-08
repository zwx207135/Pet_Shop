USE PetCareDB_test;
SELECT @@SPID AS A;
-- 重置。只选中各步骤执行：A1 -> B1 -> A2(等待) -> B2(1205)。
-- 主键精确定位库存，避免小表扫描在第一步就请求另一商品锁。
-- A1
BEGIN TRAN;
UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity-1 WHERE inventory_id='S3I00001';
-- A2：请求Q前由第三连接采锁；B2请求P形成环。
BEGIN TRY
 UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity-1 WHERE inventory_id='S3I00002';
 COMMIT;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 SELECT ERROR_NUMBER() AS error,ERROR_MESSAGE() AS message;
END CATCH;
SELECT @@TRANCOUNT AS remaining_transactions;
