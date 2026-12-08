-- 在A、B各自窗口分别执行；取消查询不等于回滚。
IF @@TRANCOUNT>0 ROLLBACK;
SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
SET DEADLOCK_PRIORITY NORMAL;
SET LOCK_TIMEOUT -1;
EXEC sys.sp_set_session_context N'employee_id',NULL;
EXEC sys.sp_set_session_context N'stage3_fail_after_stock',NULL;
SELECT @@TRANCOUNT AS remaining_transactions;
-- 关闭其他实验连接，再运行 py scripts/reset_stage3.py 恢复专用基线。
