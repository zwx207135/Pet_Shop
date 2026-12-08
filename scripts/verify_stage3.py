"""实际执行正反例与独立连接并发实验，失败即非零退出，证据写入 result/stage3。"""
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
import json
from pathlib import Path
import threading
import time

from reset_stage3 import ROOT, P, Q, connect, deploy, reset, batches

OUT = ROOT / 'result' / 'stage3'
OUT.mkdir(parents=True, exist_ok=True)
records = []


def log(name, **data):
    row = dict(time=datetime.now().isoformat(timespec='milliseconds'), step=name, **data)
    records.append(row)
    print(json.dumps(row, ensure_ascii=False, default=str), flush=True)


def qty(c, p=P):
    return c.execute('SELECT quantity FROM dbo.Inventory WHERE product_id=?', p).fetchval()


def snapshot(c):
    return [tuple(r) for r in c.execute("SELECT product_id,quantity FROM dbo.Inventory WHERE product_id IN (?,?) ORDER BY product_id", P,Q)] + [tuple(c.execute("SELECT (SELECT COUNT(*) FROM dbo.InventoryLog WHERE product_id IN (?,?)),(SELECT COUNT(*) FROM dbo.InventoryAudit WHERE product_id IN (?,?)),(SELECT status FROM dbo.RestockOrder WHERE restock_id='RO_STAGE3_01')",P,Q,P,Q).fetchone())]


def reject(c, sql, params=(), code=None):
    try:
        c.execute(sql, params)
    except Exception as e:
        if code is not None:
            assert str(code) in str(e), str(e)
        log('expected rejection', sql=sql, error=str(e), trancount=c.execute('SELECT @@TRANCOUNT').fetchval())
    else:
        raise AssertionError('Expected rejection: ' + sql)


def serial(c):
    reset(c)
    for params, code in [((P,0,'测试','E001'),50101),((P,None,'测试','E001'),50101),((P,1,'','E001'),50102),((P,1,'测试','UNKNOWN'),50103),(('UNKNOWN',1,'测试','E001'),50104),((P,-11,'测试','E001'),50105)]:
        before=snapshot(c)
        reject(c,'EXEC dbo.usp_AdjustInventory ?,?,?,?',params,code)
        assert before==snapshot(c)
    for delta in (5,-2,5):
        cur=c.execute('EXEC dbo.usp_AdjustInventory ?,?,?,?',P,delta,'测试调整','E001')
        while cur.nextset(): pass
    assert qty(c)==18
    assert c.execute('SELECT COUNT(*) FROM dbo.InventoryAudit WHERE product_id=? AND employee_id=?',P,'E001').fetchval()==3
    for target,expected in [(20,2),(10,0),(None,0),(-1,None)]:
        assert c.execute('SELECT dbo.fn_RestockQuantity(?,?)',P,target).fetchval()==expected
    assert c.execute("SELECT dbo.fn_RestockQuantity('UNKNOWN',20)").fetchval() is None
    log('week10 normal/repeated adjustment and function boundary PASS', snapshot=snapshot(c))
    reset(c)
    c.execute('BEGIN TRAN'); c.execute('UPDATE dbo.Inventory SET quantity=quantity+1 WHERE product_id IN (?,?)',P,Q)
    assert c.execute('SELECT COUNT(*) FROM dbo.InventoryAudit WHERE product_id IN (?,?)',P,Q).fetchval()==2
    c.execute('ROLLBACK')
    assert qty(c)==10
    assert c.execute('SELECT COUNT(*) FROM dbo.InventoryAudit WHERE product_id=?',P).fetchval()==0
    # 单行插入/删除和批量删除审计，统一在回滚事务中检查。
    c.execute('BEGIN TRAN'); c.execute('DELETE dbo.Inventory WHERE product_id IN (?,?)',P,Q)
    assert c.execute("SELECT COUNT(*) FROM dbo.InventoryAudit WHERE operation='DELETE' AND product_id IN (?,?)",P,Q).fetchval()==2
    c.execute("INSERT dbo.Inventory(inventory_id,product_id,quantity) VALUES('S3I00001',?,10)",P)
    assert c.execute("SELECT COUNT(*) FROM dbo.InventoryAudit WHERE operation='INSERT' AND product_id=?",P).fetchval()==1
    c.execute('ROLLBACK')
    reject(c,'UPDATE dbo.Inventory SET quantity=-1 WHERE product_id=?',(P,),547)
    log('week11 multirow/insert/delete/rollback/constraint PASS', snapshot=snapshot(c))
    before=snapshot(c)
    c.execute("EXEC sys.sp_set_session_context N'stage3_fail_after_stock',1")
    reject(c,"EXEC dbo.usp_ReceiveRestock 'RO_STAGE3_01'",code=50115)
    c.execute("EXEC sys.sp_set_session_context N'stage3_fail_after_stock',NULL")
    assert before==snapshot(c)
    log('week12 failure after inventory write: complete rollback PASS', before=before, after=snapshot(c))
    c.execute("EXEC dbo.usp_ReceiveRestock 'RO_STAGE3_01'")
    assert qty(c)==15
    before=snapshot(c)
    reject(c,"EXEC dbo.usp_ReceiveRestock 'RO_STAGE3_01'",code=50111)
    assert before==snapshot(c)
    reject(c,"EXEC dbo.usp_ReceiveRestock 'UNKNOWN'",code=50110)
    reject(c,"UPDATE dbo.RestockDetail SET quantity=0 WHERE restock_id='RO_STAGE3_02' AND product_id=?",(P,),547)
    c.execute("DELETE dbo.RestockDetail WHERE restock_id='RO_STAGE3_02'")
    reject(c,"EXEC dbo.usp_ReceiveRestock 'RO_STAGE3_02'",code=50112)
    log('week12 commit/repeat/invalid PASS', snapshot=snapshot(c))
    reset(c)
    c.execute("EXEC dbo.usp_ReceiveRestock 'RO_STAGE3_02'")
    assert (qty(c),qty(c,Q))==(15,11)
    log('week12 multiple products PASS', snapshot=snapshot(c))
    # 确定性窗口查询样本：销售额60/60并列，累计60/120，平均60/60。
    reset(c)
    c.execute('UPDATE dbo.Inventory SET quantity=30 WHERE product_id=?',P)
    for order in ('TO_STAGE3_01','TO_STAGE3_02'):
        c.execute('EXEC dbo.usp_CompleteOrder ?',order)
    raw=(ROOT/'sql/window_query.sql').read_text(encoding='utf-8-sig')
    import re
    for i,sql in enumerate(re.split(r'^\s*GO\s*$',raw,flags=re.M),1):
        if sql.strip():
            cur=c.execute(sql)
            log('window query '+str(i), columns=[d[0] for d in cur.description], rows=[tuple(r) for r in cur.fetchall()])
    # 订单状态已改变、库存已扣后，在销售流水写入点注入故障，验证B侧事务与A侧审计一起回滚。
    reset(c)
    c.execute("""CREATE OR ALTER TRIGGER dbo.trg_stage3_test_failure ON dbo.InventoryLog AFTER INSERT AS
    IF EXISTS(SELECT 1 FROM inserted WHERE remark LIKE N'%TO_STAGE3_01%')
      THROW 50116,N'测试订单中途故障',1;""")
    try:
        before=snapshot(c)
        reject(c,"EXEC dbo.usp_CompleteOrder 'TO_STAGE3_01'",code=50116)
        assert snapshot(c)==before
        assert c.execute("SELECT order_status FROM dbo.Orders WHERE order_id='TO_STAGE3_01'").fetchval()=='未完成'
        log('order mid-write rollback PASS',snapshot=snapshot(c))
    finally:
        c.execute('DROP TRIGGER dbo.trg_stage3_test_failure')
    log('week10-12 PASS')
    for root,expected in [('C001',5),('C002',3),('C003',1),('C999',0)]:
        rows=c.execute('SELECT category_id,parent_id,level,path FROM dbo.fn_CategoryDescendants(?) ORDER BY level,category_id OPTION(MAXRECURSION 100)',root).fetchall()
        assert len(rows)==expected
        log('recursive integration '+root,expected_rows=expected,actual_rows=len(rows),rows=[tuple(r) for r in rows])


def locks(c, spids):
    rows=c.execute('SELECT session_id,blocking_session_id,wait_type,wait_resource FROM sys.dm_exec_requests WHERE session_id IN (?,?)',*spids).fetchall()
    detail=c.execute('''SELECT l.request_session_id,l.resource_type,l.request_mode,l.request_status,RTRIM(l.resource_description),OBJECT_NAME(p.object_id),i.name
    FROM sys.dm_tran_locks l LEFT JOIN sys.partitions p ON p.hobt_id=l.resource_associated_entity_id
    LEFT JOIN sys.indexes i ON i.object_id=p.object_id AND i.index_id=p.index_id
    WHERE l.request_session_id IN (?,?)''',*spids).fetchall()
    log('locks', sessions=spids, requests=[tuple(r) for r in rows], locks=[tuple(r) for r in detail])


def concurrent(c):
    with connect() as a, connect() as b, ThreadPoolExecutor(2) as pool:
        spids=[a.execute('SELECT @@SPID').fetchval(), b.execute('SELECT @@SPID').fetchval()]
        log('environment',spids=spids, version=c.execute('SELECT @@VERSION').fetchval(), rcsi=c.execute('SELECT is_read_committed_snapshot_on FROM sys.databases WHERE name=DB_NAME()').fetchval())
        for finish,expected in [('COMMIT',13),('ROLLBACK',15)]:
            reset(c)
            # 与任务书一致：订单会话扣2，补货会话入5；订单状态也一并提交/回滚。
            c.execute("UPDATE dbo.OrderDetail SET quantity=2 WHERE order_id='TO_STAGE3_01'; UPDATE dbo.Orders SET total_amount=20 WHERE order_id='TO_STAGE3_01'")
            a.execute("BEGIN TRAN"); a.execute("UPDATE dbo.Orders SET order_status=N'已完成' WHERE order_id='TO_STAGE3_01'; UPDATE dbo.Inventory SET quantity=quantity-2 WHERE product_id=?",P)
            f=pool.submit(b.execute,"EXEC dbo.usp_ReceiveRestock 'RO_STAGE3_01'")
            time.sleep(.6)
            assert not f.done()
            locks(c,spids)
            a.execute(finish)
            f.result(15)
            assert qty(c)==expected
            log('write wait '+finish,expected=expected,actual=qty(c),order=c.execute("SELECT order_status FROM dbo.Orders WHERE order_id='TO_STAGE3_01'").fetchval(),snapshot=snapshot(c))
        reset(c)
        a.execute('BEGIN TRAN'); a.execute('UPDATE dbo.Inventory SET quantity=15 WHERE product_id=?',P)
        b.execute('SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED')
        assert qty(b)==15
        log('dirty read',value=15)
        a.execute('ROLLBACK')
        assert qty(b)==10
        b.execute('SET TRANSACTION ISOLATION LEVEL READ COMMITTED')
        a.execute('BEGIN TRAN'); a.execute('UPDATE dbo.Inventory SET quantity=15 WHERE product_id=?',P)
        rcsi=c.execute('SELECT is_read_committed_snapshot_on FROM sys.databases WHERE name=DB_NAME()').fetchval()
        f=pool.submit(qty,b)
        time.sleep(.5)
        if rcsi:
            assert f.result(15)==10
        else:
            assert not f.done(); locks(c,spids)
        a.execute('ROLLBACK')
        assert f.result(15)==10
        log('native READ COMMITTED comparison PASS',rcsi=rcsi,value=10)
        a.execute('BEGIN TRAN'); a.execute('UPDATE dbo.Inventory SET quantity=15 WHERE product_id=?',P)
        f=pool.submit(lambda: b.execute('SELECT quantity FROM dbo.Inventory WITH(READCOMMITTEDLOCK) WHERE product_id=?',P).fetchval())
        time.sleep(.6); assert not f.done(); locks(c,spids)
        a.execute('ROLLBACK'); assert f.result(15)==10
        log('READ COMMITTED lock comparison PASS',value=10)
        for isolation in ('READ COMMITTED','REPEATABLE READ'):
            reset(c)
            a.execute('SET TRANSACTION ISOLATION LEVEL '+isolation+'; BEGIN TRAN')
            first=qty(a)
            f=pool.submit(b.execute,"EXEC dbo.usp_ReceiveRestock 'RO_STAGE3_01'")
            if isolation=='READ COMMITTED':
                f.result(15); second=qty(a); assert (first,second)==(10,15)
                a.execute('COMMIT')
            else:
                time.sleep(.6); assert not f.done(); locks(c,spids)
                second=qty(a); assert (first,second)==(10,10)
                a.execute('COMMIT'); f.result(15)
            log(isolation,first=first,second=second,final=qty(c))
        a.execute('SET TRANSACTION ISOLATION LEVEL READ COMMITTED')
        # 真实 Inventory 表上逐主键获取相反顺序的锁；每个连接只由一个线程使用。
        reset(c)
        a.execute('BEGIN TRAN'); a.execute("UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity-1 WHERE inventory_id='S3I00001'")
        b.execute('SET DEADLOCK_PRIORITY LOW; BEGIN TRAN'); b.execute("UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity+1 WHERE inventory_id='S3I00002'")
        def update(conn,p,delta):
            try:
                conn.execute("UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity+? WHERE inventory_id=?",delta,'S3I00001' if p==P else 'S3I00002')
                conn.execute('COMMIT')
                return 'commit'
            except Exception as e:
                if conn.execute('SELECT @@TRANCOUNT').fetchval(): conn.execute('ROLLBACK')
                return str(e)
        fa=pool.submit(update,a,Q,-1)
        time.sleep(.4); locks(c,spids)
        log('deadlock cycle',relation='A holds P waits Q; B holds Q then requests P')
        fb=pool.submit(update,b,P,1)
        results=[fa.result(25),fb.result(25)]
        assert any('1205' in x for x in results),results
        assert (qty(c),qty(c,Q))==(9,7)
        log('deadlock 1205 PASS',relation='A holds P waits Q; B holds Q waits P',results=results,snapshot=snapshot(c))
        reset(c)
        a.execute('BEGIN TRAN'); a.execute('UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity-1 WHERE product_id=?',P)
        def ordered_b():
            b.execute('BEGIN TRAN'); b.execute('UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity+1 WHERE product_id=?',P)
            b.execute('UPDATE dbo.Inventory WITH(ROWLOCK) SET quantity=quantity+1 WHERE product_id=?',Q)
            b.execute('COMMIT')
        fb=pool.submit(ordered_b); time.sleep(.5); assert not fb.done(); locks(c,spids)
        a.execute('UPDATE dbo.Inventory SET quantity=quantity-1 WHERE product_id=?',Q); a.execute('COMMIT'); fb.result(15)
        assert (qty(c),qty(c,Q))==(10,8)
        log('ordered access improvement PASS',snapshot=snapshot(c))
        reset(c)
        fa=pool.submit(b.execute,"EXEC dbo.usp_ReceiveRestock 'RO_STAGE3_01'")
        try:
            a.execute("EXEC dbo.usp_ReceiveRestock 'RO_STAGE3_01'")
            left='success'
        except Exception as e:
            left=str(e)
        try:
            fa.result(15); right='success'
        except Exception as e:
            right=str(e)
        assert [left,right].count('success')==1 and qty(c)==15
        log('concurrent same restock exactly once PASS',results=[left,right],snapshot=snapshot(c))
        reset(c)
        def complete(conn,oid):
            try: conn.execute('EXEC dbo.usp_CompleteOrder ?',oid); return 'success'
            except Exception as e: return str(e)
        futures=[pool.submit(complete,a,'TO_STAGE3_01'),pool.submit(complete,b,'TO_STAGE3_02')]
        results=[f.result(25) for f in futures]
        assert results.count('success')==1 and qty(c)==4,results
        statuses=[r[0] for r in c.execute("SELECT order_status FROM dbo.Orders WHERE order_id IN ('TO_STAGE3_01','TO_STAGE3_02')")]
        assert sorted(statuses)==sorted(['已完成','未完成'])
        log('two orders x6 contention PASS',results=results,quantity=qty(c),statuses=statuses)
        log('cleanup',trancounts=[x.execute('SELECT @@TRANCOUNT').fetchval() for x in (a,b)])


if __name__=='__main__':
    try:
        with connect() as c:
            deploy(c)
            serial(c)
            concurrent(c)
            reset(c)
            log('ALL PASS; baseline restored')
    finally:
        (OUT/'verification.json').write_text(json.dumps(records,ensure_ascii=False,indent=2,default=str),encoding='utf-8')
