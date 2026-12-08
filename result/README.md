# result 证据目录

本目录保存第1—9周的真实运行证据，按阶段/周次分类。所有截图和文本均来自本机 SQL Server、pytest 或 Flask 实际运行，不是示意性渲染。

## 目录索引

| 目录 | 内容 | 对应阶段 |
|---|---|---|
| `week1-4/` | 建库建表、插入数据、CRUD、多表查询、统计视图、完整性约束、角色权限截图 | 第一阶段第1—4周 |
| `week5/` | ER 模型数据验证、多商品订单验证 | 第二阶段第5周 |
| `week6/` | 迁移前基线、迁移后快照、迁移执行输出、九组回归输出 | 第二阶段第6周 |
| `week7/` | 应用受限账号与权限验证 | 第二阶段第7周 |
| `week9/` | DAO 集成测试、回归测试、应用侧测试、真实联调日志 | 第二阶段第9周 |
| `app/` | Flask 应用 18 张真实页面截图与后端日志样例 | 第二阶段第7—9周 |
| `er/` | ER 图交付副本（PNG/SVG/Mermaid 源） | 第二阶段第5周 |
| `normalization/` | 规范化分析交付副本 | 第二阶段第6周 |

## 关键证据

| 证据 | 文件 | 结论 |
|---|---|---|
| DAO 集成测试 | `week9/pytest.txt` | 63 passed |
| 应用侧测试 | `week9/app_pytest.txt` | 41 passed |
| 数据库回归 | `week9/regression.txt` | REGRESSION PASS |
| 九组回归明细 | `week6/regression_sqlcmd.txt` | 9 组全部 PASS |
| 迁移前后对比 | `week6/baseline.txt`、`week6/after.txt` | 行数、视图、金额一致 |
| 真实 HTTP 联调 | `week9/app_walkthrough.txt` | exit=0 |
| 第5周数据验证 | `week5/validation.txt` | 基数、金额、库存状态符合设计 |

## 说明

第三阶段第10—13周库存/补货/审计/窗口与递归整合、事务回滚、锁等待/隔离/死锁/改进、并发防重及抢库存证据见 [stage3/README.md](stage3/README.md)。最新回归104项通过，包含真实库存页面与审计验证。

- `er/` 与 `docs/er/` 内容一致，前者用于交付证据归档，后者是可编辑源与生成脚本所在位置。
- `normalization/规范化分析.md` 是第6周规范化分析的交付摘要，完整推导见 `docs/weekly/w6_规范化与迁移说明.md`。
- 应用截图文件名沿用任务清单中的编号；`13_店员越权访问403.png` 的实际 HTTP 行为是 302 重定向 + flash 提示，详见第9周交付报告说明。
