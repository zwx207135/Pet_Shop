USE PetCareDB_test;
-- 重置后A1 -> B1 -> A2 -> B2。另重置一轮运行B3对照。
SELECT @@SPID AS A;
-- A1 暂不提交的补货；完整入库事务由 usp_ReceiveRestock 提供，此处拆开以观察中间状态。
BEGIN TRAN;
UPDATE dbo.Inventory SET quantity=quantity+5 WHERE product_id='S3P00001';
-- 暂停：B读15后执行A2。
ROLLBACK;
SELECT @@TRANCOUNT AS remaining_transactions;
