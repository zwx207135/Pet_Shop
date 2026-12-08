-- 张文欣：可重复执行的补货结构迁移。连接目标库后执行。
SET XACT_ABORT ON;
GO
IF OBJECT_ID('dbo.RestockOrder') IS NULL
CREATE TABLE dbo.RestockOrder (
    restock_id CHAR(12) NOT NULL PRIMARY KEY,
    employee_id CHAR(8) NOT NULL REFERENCES dbo.Employee(employee_id),
    status VARCHAR(10) NOT NULL DEFAULT N'待入库' CHECK(status IN(N'待入库',N'已入库')),
    created_at DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    received_at DATETIME2 NULL,
    CHECK ((status=N'待入库' AND received_at IS NULL) OR (status=N'已入库' AND received_at IS NOT NULL))
);
IF OBJECT_ID('dbo.RestockDetail') IS NULL
CREATE TABLE dbo.RestockDetail (
    detail_id BIGINT IDENTITY PRIMARY KEY,
    restock_id CHAR(12) NOT NULL REFERENCES dbo.RestockOrder(restock_id),
    product_id CHAR(8) NOT NULL REFERENCES dbo.Product(product_id),
    quantity INT NOT NULL CHECK(quantity>0),
    UNIQUE(restock_id,product_id)
);
IF OBJECT_ID('dbo.SEQ_RestockOrder') IS NULL
    CREATE SEQUENCE dbo.SEQ_RestockOrder AS BIGINT START WITH 1001;
GO
