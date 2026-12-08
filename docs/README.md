# docs 文档索引

本目录按用途分为周文档、阶段报告、指南、契约和 ER 图源文件。根目录 `README.md` 是项目总览，`ai_log.md` 是 AI 使用记录。

## 目录结构

```text
docs/
├─ weekly/       第1—6周过程文档
├─ reports/      第一、二阶段报告与第9周应用侧交付报告
│  └─ archive/   合并前的数据侧/应用侧分报告（仅存档）
├─ guides/       操作手册
├─ contracts/    A/B 交接用的 DAO 接口约定
├─ er/           ER 图源文件、导出图与生成脚本
└─ 组内分工.md    组内分工与产出对照
```

## 主要文档

| 文档 | 内容 |
|---|---|
| `reports/第一阶段报告.md` | 第1—4周数据库初建、CRUD、约束与权限 |
| `reports/第二阶段报告.md` | 第5—9周合并报告：ER、规范化、迁移、DAO、Flask 应用、测试与安全 |
| `reports/第9周_应用侧交付报告.md` | 第7—9周应用侧真实联调、截图与测试的详细记录 |
| `weekly/w1_场景设计.md` | 业务场景、角色与流程 |
| `weekly/w2_关系模式设计.md` | 9 张表、字段、主码、候选码、外码 |
| `weekly/w3_DDL与CRUD.md` | 建库建表与增删改查 |
| `weekly/w5_ER模型与规则清单.md` | ER 图、实体/联系、BR-01—BR-44、P-01—P-18 |
| `weekly/w6_规范化与迁移说明.md` | 函数依赖、3NF/BCNF、迁移步骤、前后回归 |
| `guides/操作手册.md` | 安装、初始化、登录账号、功能操作、常见问题 |
| `contracts/第7-9周_DAO接口约定.md` | DAO 签名、错误码、事务边界、验收用例 |
| `er/petcare_er.png` / `.svg` | ER 图导出 |
| `er/petcare_er.mmd` / `render_er.py` | Mermaid 源与 matplotlib 导出脚本 |
| `组内分工.md` | 成员分工、周次任务与证据路径 |

## 第三阶段（第10—13周）

- [第三阶段报告](reports/第三阶段报告.md)：库存与补货、订单与销售、窗口与递归查询、两项业务事务、应用整合、并发实验及部署复现。
- [实际运行证据](../result/stage3/README.md)：数据库验证与104项回归测试。

## 项目链接

- 运行证据：`../result/README.md`
- 项目总览与复现：`../README.md`
