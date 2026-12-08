-- ============================================================
-- recursive_query.sql
-- PetCare 宠物店管理系统 · 第三阶段第12周（成员B：订单与销售主线）
--
-- 业务场景：商品分类（分类—子分类）的层级关系，用递归 CTE 查出
--           某分类下的全部后代（含自身），输出编号、父级、层级与路径。
--
-- 层级数据：两个根（宠物食品/宠物用品），含子节点、孙节点和另一条分支：
--   宠物食品 C001 ─┬─ 猫粮 C002 ─┬─ 幼猫粮 C003
--                  │             └─ 成猫粮 C004
--                  └─ 狗粮 C005
--   宠物用品 C006 ─┬─ 牵引绳 C007
--                  └─ 玩具 C008
--
-- 说明：本表为递归查询的演示层级表，与 Product.category（扁平字典）相互独立。
-- ============================================================

USE PetCareDB;
GO

-- 1. 层级表（带父级编号，父级外键指向自身）
IF OBJECT_ID('dbo.Category', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Category (
        category_id   CHAR(8)     NOT NULL CONSTRAINT PK_Category PRIMARY KEY,
        category_name VARCHAR(50) NOT NULL,
        parent_id     CHAR(8)     NULL
            CONSTRAINT FK_Category_parent FOREIGN KEY (parent_id) REFERENCES dbo.Category(category_id)
    );
END;
GO

-- 2. 样例数据：根节点、子节点、孙节点、另一条分支
IF NOT EXISTS (SELECT 1 FROM dbo.Category)
BEGIN
    INSERT INTO dbo.Category (category_id, category_name, parent_id) VALUES
        ('C001', N'宠物食品', NULL),
        ('C002', N'猫粮',     'C001'),
        ('C003', N'幼猫粮',   'C002'),
        ('C004', N'成猫粮',   'C002'),
        ('C005', N'狗粮',     'C001'),
        ('C006', N'宠物用品', NULL),
        ('C007', N'牵引绳',   'C006'),
        ('C008', N'玩具',     'C006');
END;
GO

-- 3. 把递归 CTE 封装为内联表值函数，便于对任意起点重复调用
--    level 从 0 起（自身=0，子节点=1，孙节点=2，……）；
--    path 用 ' > ' 连接，锚点与递归部分统一 CAST 为 VARCHAR(500)。
CREATE OR ALTER FUNCTION dbo.fn_CategoryDescendants (@root_id CHAR(8))
RETURNS TABLE
AS
RETURN
(
    WITH CategoryTree AS (
        SELECT category_id, category_name, parent_id,
               CAST(0 AS INT)                          AS level,
               CAST(category_name AS VARCHAR(500))     AS path
        FROM dbo.Category
        WHERE category_id = @root_id
        UNION ALL
        SELECT c.category_id, c.category_name, c.parent_id,
               t.level + 1,
               CAST(t.path + ' > ' + c.category_name AS VARCHAR(500))
        FROM dbo.Category c
        JOIN CategoryTree t ON c.parent_id = t.category_id
    )
    SELECT category_id, category_name, parent_id, level, path
    FROM CategoryTree
);
GO

-- ========================================================
-- 用例 1：根节点 C001（宠物食品）→ 自身 + 全部后代共 5 行
-- ========================================================
SELECT category_id, category_name, parent_id, level, path
FROM dbo.fn_CategoryDescendants('C001')
ORDER BY level, category_id
OPTION (MAXRECURSION 100);
GO

-- ========================================================
-- 用例 2：中间节点 C002（猫粮）→ 自身 + 两个孙节点共 3 行
-- ========================================================
SELECT category_id, category_name, parent_id, level, path
FROM dbo.fn_CategoryDescendants('C002')
ORDER BY level, category_id
OPTION (MAXRECURSION 100);
GO

-- ========================================================
-- 用例 3：叶子节点 C003（幼猫粮）→ 仅自身 1 行
-- ========================================================
SELECT category_id, category_name, parent_id, level, path
FROM dbo.fn_CategoryDescendants('C003')
ORDER BY level, category_id
OPTION (MAXRECURSION 100);
GO

-- ========================================================
-- 用例 4：不存在的编号 C999 → 空结果集
-- ========================================================
SELECT category_id, category_name, parent_id, level, path
FROM dbo.fn_CategoryDescendants('C999')
ORDER BY level, category_id
OPTION (MAXRECURSION 100);
GO
