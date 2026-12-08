-- 张文欣：人工补货单 -> 原子入库。调用前提交单据和明细；过程独立管理事务。
CREATE OR ALTER PROCEDURE dbo.usp_ReceiveRestock @restock_id CHAR(12)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 50100,N'请在无外层事务的连接上调用',1;
 DECLARE @old_actor SQL_VARIANT=SESSION_CONTEXT(N'employee_id');
 DECLARE @actor CHAR(8),@status VARCHAR(10),@p CHAR(8),@q INT;
 BEGIN TRY
  BEGIN TRAN;
  SELECT @actor=employee_id,@status=status FROM dbo.RestockOrder WITH(UPDLOCK,HOLDLOCK) WHERE restock_id=@restock_id;
  IF @status IS NULL THROW 50110,N'补货单不存在',1;
  IF @status<>N'待入库' THROW 50111,N'补货单已入库，禁止重复入库',1;
  IF NOT EXISTS(SELECT 1 FROM dbo.RestockDetail WITH(UPDLOCK,HOLDLOCK) WHERE restock_id=@restock_id)
      THROW 50112,N'补货单没有明细',1;
  EXEC sys.sp_set_session_context N'employee_id',@actor;
  -- HOLDLOCK 保持明细范围稳定；按商品编号加锁，与订单完成过程统一。
  DECLARE items CURSOR LOCAL STATIC READ_ONLY FOR
      SELECT product_id,quantity FROM dbo.RestockDetail WITH(UPDLOCK,HOLDLOCK)
      WHERE restock_id=@restock_id ORDER BY product_id;
  OPEN items;
  FETCH NEXT FROM items INTO @p,@q;
  WHILE @@FETCH_STATUS=0
  BEGIN
   IF @q IS NULL OR @q<=0 THROW 50113,N'补货数量必须为正',1;
   UPDATE dbo.Inventory SET quantity=quantity+@q,update_time=GETDATE()
       WHERE product_id=@p AND quantity<=2147483647-@q;
   IF @@ROWCOUNT<>1 THROW 50114,N'商品缺少库存行或库存溢出',1;
   INSERT dbo.InventoryLog(log_id,product_id,change_type,change_qty,remark)
   VALUES('L'+RIGHT('000000000'+CAST(NEXT VALUE FOR dbo.SEQ_InventoryLog AS VARCHAR(10)),9),@p,N'入库',@q,N'补货单'+RTRIM(@restock_id));
   FETCH NEXT FROM items INTO @p,@q;
  END;
  CLOSE items;
  DEALLOCATE items;
  -- 仅测试库允许的中途故障注入，已发生库存、流水、审计写入。
  IF DB_NAME()=N'PetCareDB_test' AND TRY_CAST(SESSION_CONTEXT(N'stage3_fail_after_stock') AS INT)=1
      THROW 50115,N'测试：库存已增加，单据完成前故障',1;
  UPDATE dbo.RestockOrder SET status=N'已入库',received_at=SYSDATETIME() WHERE restock_id=@restock_id;
  COMMIT;
  EXEC sys.sp_set_session_context N'employee_id',@old_actor;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  EXEC sys.sp_set_session_context N'employee_id',@old_actor;
  THROW;
 END CATCH;
END;
GO
