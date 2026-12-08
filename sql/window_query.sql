-- 张文欣：仅统计已完成商品订单，金额口径为明细原价小计（非订单折后额）。
-- 1. 商品销售金额排名：同额同名次；RANK 跳号，DENSE_RANK 连续。
WITH sales AS (
 SELECT p.product_id,p.product_name,COALESCE(SUM(d.subtotal),0) AS amount
 FROM dbo.Product p
 LEFT JOIN (dbo.OrderDetail d JOIN dbo.Orders o ON o.order_id=d.order_id AND o.order_status=N'已完成' AND o.order_type=N'商品')
 ON d.product_id=p.product_id
 GROUP BY p.product_id,p.product_name
)
SELECT *,RANK() OVER(ORDER BY amount DESC) AS sales_rank,
 DENSE_RANK() OVER(ORDER BY amount DESC) AS dense_sales_rank FROM sales ORDER BY amount DESC,product_id;
GO
-- 2. 累计销售额：先按日期聚合，再以日期唯一排序；无销售日不补零。
WITH daily AS (
 SELECT CAST(order_time AS DATE) AS sale_date,SUM(total_amount) AS amount
 FROM dbo.Orders WHERE order_status=N'已完成' AND order_type=N'商品' GROUP BY CAST(order_time AS DATE)
)
SELECT *,SUM(amount) OVER(ORDER BY sale_date ROWS UNBOUNDED PRECEDING) AS running_amount
FROM daily ORDER BY sale_date;
GO
-- 3. 最近3笔订单移动平均：包含当前笔及前2笔，开头不足3笔按实际笔数。
SELECT order_id,order_time,total_amount,
 AVG(CAST(total_amount AS DECIMAL(18,2))) OVER(ORDER BY order_time,order_id ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS moving_avg_3
FROM dbo.Orders WHERE order_status=N'已完成' AND order_type=N'商品' ORDER BY order_time,order_id;
GO
