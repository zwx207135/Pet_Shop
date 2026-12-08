-- ============================================================
-- function.sql
-- PetCare 宠物店管理系统 · 第三阶段第10周（成员B：订单与销售主线）
--
-- 本文件汇总第三阶段函数。当前含成员B的对象：
--   dbo.fn_SalesSummary    销售汇总表值函数
--   dbo.fn_DiscountRate    折扣率函数
--   dbo.fn_DiscountAmount  折扣金额函数
--   dbo.fn_RestockQuantity 补货量（张文欣）
--
-- 运行前提：已执行 sql/10_discount_columns.sql。
-- ============================================================

USE PetCareDB;
GO

/* ========================================================
   1. 销售汇总表值函数（内联 TVF）
      输入日期范围，返回各商品的销量、销售额与订单数，可在 SELECT 中直接调用。
      只返回区间内有销售的商品；无销售时返回空结果集。
   ======================================================== */
CREATE OR ALTER FUNCTION dbo.fn_SalesSummary (
    @start_date DATE,
    @end_date   DATE
)
RETURNS TABLE
AS
RETURN
(
    SELECT
        RTRIM(p.product_id)       AS product_id,
        p.product_name,
        ISNULL(SUM(d.quantity), 0) AS sold_qty,
        ISNULL(SUM(d.subtotal), 0) AS sales_amount,
        COUNT(DISTINCT d.order_id) AS order_count
    FROM dbo.Product p
    JOIN dbo.OrderDetail d ON d.product_id = p.product_id
    JOIN dbo.Orders o      ON o.order_id = d.order_id
    WHERE o.order_status = N'已完成'
      AND o.order_time >= @start_date
      AND o.order_time <  DATEADD(day, 1, @end_date)
    GROUP BY p.product_id, p.product_name
);
GO

/* ========================================================
   2. 折扣率函数 fn_DiscountRate
      根据会员身份与订单金额计算折扣率：
        · 散客（member_id 为 NULL）或会员不存在：1.0000（无折扣）
        · 会员，订单金额 <  200：0.9500（95 折）
        · 会员，200 <= 金额 < 500：0.9000（9 折）
        · 会员，金额 >= 500：0.8500（85 折）
      非法金额（<=0）按无折扣处理，返回值恒在 (0,1]。
      注：按商品分类的折扣可作为“明细行级”扩展；本函数聚焦订单级折扣。
   ======================================================== */
CREATE OR ALTER FUNCTION dbo.fn_DiscountRate (
    @member_id    CHAR(8),
    @order_amount DECIMAL(10,2)
)
RETURNS DECIMAL(5,4)
AS
BEGIN
    DECLARE @rate DECIMAL(5,4) = 1.0000;

    -- 散客或非法金额：无折扣
    IF @member_id IS NULL OR @order_amount IS NULL OR @order_amount <= 0
        RETURN 1.0000;

    -- 会员不存在：按散客处理
    IF NOT EXISTS (SELECT 1 FROM dbo.Member WHERE member_id = @member_id)
        RETURN 1.0000;

    IF @order_amount >= 500.00
        SET @rate = 0.8500;
    ELSE IF @order_amount >= 200.00
        SET @rate = 0.9000;
    ELSE
        SET @rate = 0.9500;

    RETURN @rate;
END;
GO

-- NULL目标使用商品最低库存；未知商品、缺库存行、负目标返回NULL，避免误认为无需补货。
CREATE OR ALTER FUNCTION dbo.fn_RestockQuantity(@product_id CHAR(8),@target INT)
RETURNS INT
AS
BEGIN
 DECLARE @current INT,@minimum INT;
 SELECT @current=i.quantity,@minimum=p.stock_warn FROM dbo.Product p
 JOIN dbo.Inventory i ON i.product_id=p.product_id WHERE p.product_id=@product_id;
 IF @current IS NULL OR @target<0 RETURN NULL;
 SET @target=COALESCE(@target,@minimum);
 RETURN CASE WHEN @current>=@target THEN 0 ELSE @target-@current END;
END;
GO

/* ========================================================
   3. 折扣金额函数 fn_DiscountAmount
      输入原价金额与折扣率，返回折扣金额 = ROUND(金额 × (1 - 折扣率), 2)。
      金额非正或折扣率非法（<=0 或 >1）时返回 0（视为无折扣）。
   ======================================================== */
CREATE OR ALTER FUNCTION dbo.fn_DiscountAmount (
    @order_amount  DECIMAL(10,2),
    @discount_rate DECIMAL(5,4)
)
RETURNS DECIMAL(10,2)
AS
BEGIN
    IF @order_amount IS NULL OR @order_amount <= 0
        RETURN 0.00;
    IF @discount_rate IS NULL OR @discount_rate <= 0 OR @discount_rate > 1.0000
        RETURN 0.00;
    RETURN CAST(ROUND(@order_amount * (1.0 - @discount_rate), 2) AS DECIMAL(10,2));
END;
GO
