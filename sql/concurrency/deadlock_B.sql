USE PetCareDB_test;
SELECT @@SPID AS B;
SET DEADLOCK_PRIORITY LOW;
-- B1：A1之后执行，先持有Q。
BEGIN TRAN;
UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity+1 WHERE inventory_id='S3I00002';
-- B2：A2等待后执行，形成 A持P等Q / B持Q等P。
BEGIN TRY
 UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity+1 WHERE inventory_id='S3I00001';
 COMMIT;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 SELECT ERROR_NUMBER() AS error,ERROR_MESSAGE() AS message;
END CATCH;
SET DEADLOCK_PRIORITY NORMAL;
SELECT @@TRANCOUNT AS remaining_transactions;
-- B为牺牲者时补货全部回滚，A提交后P=9 Q=7。
