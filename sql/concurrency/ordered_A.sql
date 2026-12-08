USE PetCareDB_test;
-- 重置；A1 -> B1(等待P) -> A2。双方都P->Q，消除本例环形等待。
-- A1
BEGIN TRAN;
UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity-1 WHERE inventory_id='S3I00001';
-- A2
UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity-1 WHERE inventory_id='S3I00002';
COMMIT;
SELECT @@TRANCOUNT AS remaining_transactions;
