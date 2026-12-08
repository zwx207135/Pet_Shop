USE PetCareDB_test;
SELECT @@SPID AS B;
SET LOCK_TIMEOUT 60000;
-- B1 A第一次读后执行：入5件，RC可立即提交；RR等待A提交。
EXEC dbo.usp_ReceiveRestock 'RO_STAGE3_01';
SELECT quantity FROM dbo.Inventory WHERE product_id='S3P00001'; -- 最终15
SET LOCK_TIMEOUT -1;
