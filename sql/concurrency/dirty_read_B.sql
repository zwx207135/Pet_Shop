USE PetCareDB_test;
SELECT @@SPID AS B;
SELECT is_read_committed_snapshot_on FROM sys.databases WHERE name=DB_NAME();
-- B1 A未提交时读15（脏读）。
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
SELECT quantity FROM dbo.Inventory WHERE product_id='S3P00001';
-- B2 A回滚后读10。
SELECT quantity FROM dbo.Inventory WHERE product_id='S3P00001';
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
-- B3 重置后再次运行A1，在A2之前运行本句。
-- RCSI关闭时普通RC读取等待，开启时读取旧提交值10；不修改数据库选项。
SELECT quantity FROM dbo.Inventory WHERE product_id='S3P00001';
-- 强制锁式RC对照：无论RCSI如何均等待A2，然后读10。
SELECT quantity FROM dbo.Inventory WITH(READCOMMITTEDLOCK) WHERE product_id='S3P00001';
