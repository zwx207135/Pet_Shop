-- ============================================================
-- 10_discount_columns.sql
-- PetCareDB v1.0 -> v2.0（折扣字段）
-- 第三阶段第10周 · 成员B（订单与销售主线）
--
-- 在 Orders 上新增三列：
--   discount_rate   折扣率（0 < rate <= 1，1.0000 = 无折扣）
--   discount_amount 折扣金额
--   actual_amount   成交价（PERSISTED 计算列 = total_amount - discount_amount）
-- 默认无折扣（rate=1、amount=0），历史订单数据保持不变。
--
-- 运行前提：已执行 sql/01~08 + migration.sql（v1.0）。
-- 执行身份：sysadmin/dbo。
-- ============================================================

USE PetCareDB;
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

BEGIN TRY
    BEGIN TRANSACTION;

    -- 1. 折扣率：默认 1.0000，约束 (0, 1]（列级 CHECK 只引用自身，可内联）
    IF COL_LENGTH('dbo.Orders', 'discount_rate') IS NULL
        ALTER TABLE dbo.Orders
            ADD discount_rate DECIMAL(5,4) NOT NULL
                CONSTRAINT DF_Orders_discount_rate DEFAULT (1.0000)
                CONSTRAINT CK_Orders_discount_rate
                    CHECK (discount_rate > 0 AND discount_rate <= 1.0000);

    -- 2. 折扣金额：默认 0，约束非负（“不超过总额”见下方表级约束）
    IF COL_LENGTH('dbo.Orders', 'discount_amount') IS NULL
        ALTER TABLE dbo.Orders
            ADD discount_amount DECIMAL(10,2) NOT NULL
                CONSTRAINT DF_Orders_discount_amount DEFAULT (0.00)
                CONSTRAINT CK_Orders_discount_amount CHECK (discount_amount >= 0);

    -- 3. 成交价（计算列）与“折扣不超过总额”的表级约束。
    --    二者都引用本批次新增的 discount_amount，用动态 SQL 避免编译期解析不到新列。
    --    注意：SQL Server 列级 CHECK 不能引用其他列（会报 8141），
    --    因此 “discount_amount <= total_amount” 必须写成表级约束。
    IF COL_LENGTH('dbo.Orders', 'actual_amount') IS NULL
        EXEC sp_executesql N'
            ALTER TABLE dbo.Orders
                ADD actual_amount AS
                    CAST(total_amount - discount_amount AS DECIMAL(10,2)) PERSISTED;
            ALTER TABLE dbo.Orders
                ADD CONSTRAINT CK_Orders_discount_amount_le_total
                    CHECK (discount_amount <= total_amount);
        ';

    -- 4. 版本记录
    IF NOT EXISTS (SELECT 1 FROM dbo.SchemaVersion WHERE version = 'v2.0-discount')
        INSERT INTO dbo.SchemaVersion (version, description)
        VALUES ('v2.0-discount', N'第10周：Orders 折扣率/折扣金额/成交价字段');

    COMMIT TRANSACTION;
    PRINT 'Discount columns migration completed.';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;
    PRINT 'Discount migration failed: ' + ERROR_MESSAGE();
    THROW;
END CATCH;
GO
