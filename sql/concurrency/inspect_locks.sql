USE PetCareDB_test;
-- 第三连接在等待期间采集，需 VIEW SERVER STATE（2022+可能需 VIEW SERVER PERFORMANCE STATE）。
SELECT SYSDATETIME() AS captured_at,session_id,blocking_session_id,wait_type,wait_resource
FROM sys.dm_exec_requests WHERE database_id=DB_ID();
SELECT l.request_session_id,l.resource_type,l.request_mode,l.request_status,
 l.resource_description,OBJECT_NAME(p.object_id) AS table_name,i.name AS index_name
FROM sys.dm_tran_locks l
LEFT JOIN sys.partitions p ON p.hobt_id=l.resource_associated_entity_id
LEFT JOIN sys.indexes i ON i.object_id=p.object_id AND i.index_id=p.index_id
WHERE l.resource_database_id=DB_ID();
SELECT product_id,inventory_id,%%lockres%% AS key_lock_resource FROM dbo.Inventory WITH(NOLOCK)
WHERE product_id IN ('S3P00001','S3Q00001');
