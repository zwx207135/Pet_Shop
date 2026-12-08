-- ============================================================
-- 13_grant_procs.sql
-- 第三阶段第13周 · 应用整合（成员B）
--
-- 把第10—12周新增的过程/函数的最小执行权限授给应用账号。
-- 借助所有权链（对象与表同属 dbo），应用账号只需拿到这些入口对象的
-- EXECUTE/SELECT，过程内部的表/视图访问不再单独校验。
--
-- 运行前提：已执行 10_discount_columns.sql、procedure.sql、function.sql、
--           trigger.sql、recursive_query.sql、order_transaction.sql。
-- 执行身份：sysadmin/dbo。
-- ============================================================

USE PetCareDB;
GO

GRANT EXECUTE ON dbo.usp_AdjustInventory TO role_manager;
GRANT EXECUTE ON dbo.usp_ReceiveRestock TO role_manager;
GRANT EXECUTE ON dbo.fn_RestockQuantity TO role_manager;
GRANT SELECT ON dbo.InventoryAudit TO role_manager;
GO

-- 订单完成事务：店员开单后完成订单时调用
GRANT EXECUTE ON dbo.usp_CompleteOrder TO role_clerk, role_manager;

-- 销售汇总表值函数：店长报表调用（内联 TVF 用 SELECT 授权）
GRANT SELECT ON dbo.fn_SalesSummary TO role_manager;

-- 折扣标量函数：店员开单时计算折扣率/折扣金额（标量函数用 EXECUTE 授权）
GRANT EXECUTE ON dbo.fn_DiscountRate   TO role_clerk, role_manager;
GRANT EXECUTE ON dbo.fn_DiscountAmount TO role_clerk, role_manager;

-- 递归查询函数：店长分析用
GRANT SELECT ON dbo.fn_CategoryDescendants TO role_manager;

PRINT 'Procedure/function grants ready.';
GO
