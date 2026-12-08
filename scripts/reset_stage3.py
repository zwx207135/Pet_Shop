"""张文欣：第三阶段专用数据基线。仅操作 PetCareDB_test 中 S3/TO/RO 编号。"""
from pathlib import Path
import re
import sys

import pyodbc

ROOT = Path(__file__).resolve().parents[1]
P, Q = 'S3P00001', 'S3Q00001'


def connect():
    conn = pyodbc.connect('DRIVER={ODBC Driver 18 for SQL Server};SERVER=localhost;'
                          'DATABASE=PetCareDB_test;Trusted_Connection=yes;Encrypt=yes;'
                          'TrustServerCertificate=yes;APP=PetCareStage3;', autocommit=True, timeout=5)
    conn.timeout = 30
    return conn


def batches(conn, path):
    raw = (ROOT / path).read_bytes()
    try:
        text = raw.decode('utf-8-sig')
    except UnicodeDecodeError:
        text = raw.decode('gb18030')
    text = re.sub(r'\bUSE\s+PetCareDB\s*;', 'USE PetCareDB_test;', text, flags=re.I)
    for batch in re.split(r'^\s*GO\s*$', text, flags=re.M | re.I):
        if batch.strip():
            cur = conn.execute(batch)
            while cur.nextset():
                pass


def deploy(conn):
    assert conn.execute('SELECT DB_NAME()').fetchval() == 'PetCareDB_test'
    for file in ('10_discount_columns.sql', '10_restock_tables.sql', 'procedure.sql',
                 'function.sql', 'trigger.sql', 'restock_transaction.sql',
                 'order_transaction.sql', 'recursive_query.sql', '13_grant_procs.sql'):
        batches(conn, 'sql/' + file)


def reset(conn):
    assert conn.execute('SELECT DB_NAME()').fetchval() == 'PetCareDB_test'
    conn.execute("""
    SET XACT_ABORT ON;
    BEGIN TRAN;
    DELETE dbo.OrderDetail WHERE order_id IN ('TO_STAGE3_01','TO_STAGE3_02');
    DELETE dbo.Orders WHERE order_id IN ('TO_STAGE3_01','TO_STAGE3_02');
    DELETE dbo.RestockDetail WHERE restock_id IN ('RO_STAGE3_01','RO_STAGE3_02');
    DELETE dbo.RestockOrder WHERE restock_id IN ('RO_STAGE3_01','RO_STAGE3_02');
    DELETE dbo.InventoryLog WHERE product_id IN ('S3P00001','S3Q00001');
    IF NOT EXISTS(SELECT 1 FROM dbo.Product WHERE product_id='S3P00001')
      INSERT dbo.Product(product_id,product_name,category,price,stock_warn,status)
      VALUES('S3P00001',N'第三阶段P',N'实验',10,12,N'在售'),('S3Q00001',N'第三阶段Q',N'实验',20,10,N'在售');
    IF NOT EXISTS(SELECT 1 FROM dbo.Inventory WHERE product_id='S3P00001')
      INSERT dbo.Inventory(inventory_id,product_id,quantity) VALUES('S3I00001','S3P00001',10),('S3I00002','S3Q00001',8);
    UPDATE dbo.Inventory SET quantity=CASE product_id WHEN 'S3P00001' THEN 10 ELSE 8 END
      WHERE product_id IN ('S3P00001','S3Q00001');
    DELETE dbo.InventoryAudit WHERE product_id IN ('S3P00001','S3Q00001');
    INSERT dbo.RestockOrder(restock_id,employee_id) VALUES('RO_STAGE3_01','E001'),('RO_STAGE3_02','E001');
    INSERT dbo.RestockDetail(restock_id,product_id,quantity)
      VALUES('RO_STAGE3_01','S3P00001',5),('RO_STAGE3_02','S3Q00001',3),('RO_STAGE3_02','S3P00001',5);
    INSERT dbo.Orders(order_id,employee_id,total_amount,order_status)
      VALUES('TO_STAGE3_01','E001',60,N'未完成'),('TO_STAGE3_02','E001',60,N'未完成');
    INSERT dbo.OrderDetail(detail_id,order_id,product_id,quantity,unit_price)
      VALUES('S3D0000001','TO_STAGE3_01','S3P00001',6,10),('S3D0000002','TO_STAGE3_02','S3P00001',6,10);
    COMMIT;
    """)


def clean(conn):
    """移除本实验固定编号，供依赖原始样例行数的旧回归套件使用。保留程序对象。"""
    assert conn.execute('SELECT DB_NAME()').fetchval() == 'PetCareDB_test'
    conn.execute("""
    SET XACT_ABORT ON;
    BEGIN TRAN;
    DELETE dbo.OrderDetail WHERE order_id IN ('TO_STAGE3_01','TO_STAGE3_02');
    DELETE dbo.Orders WHERE order_id IN ('TO_STAGE3_01','TO_STAGE3_02');
    DELETE dbo.RestockDetail WHERE restock_id IN ('RO_STAGE3_01','RO_STAGE3_02');
    DELETE dbo.RestockOrder WHERE restock_id IN ('RO_STAGE3_01','RO_STAGE3_02');
    DELETE dbo.InventoryLog WHERE product_id IN ('S3P00001','S3Q00001');
    DELETE dbo.Inventory WHERE product_id IN ('S3P00001','S3Q00001');
    DELETE dbo.InventoryAudit WHERE product_id IN ('S3P00001','S3Q00001');
    DELETE dbo.Product WHERE product_id IN ('S3P00001','S3Q00001');
    COMMIT;
    """)


if __name__ == '__main__':
    with connect() as conn:
        if '--clean' in sys.argv:
            clean(conn)
            print('Stage3 fixtures removed; program objects retained')
            sys.exit(0)
        if '--deploy' in sys.argv:
            deploy(conn)
        reset(conn)
        print('PetCareDB_test reset: P=10 Q=8; RO_STAGE3_01/02; TO_STAGE3_01/02')
