USE PetCareDB_test;
-- B1：A持P时执行，普通等待A提交后继续，最终P=10 Q=8。
BEGIN TRY
 BEGIN TRAN;
 UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity+1 WHERE inventory_id='S3I00001';
 UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity+1 WHERE inventory_id='S3I00002';
 COMMIT;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 THROW;
END CATCH;
SELECT @@TRANCOUNT AS remaining_transactions;
