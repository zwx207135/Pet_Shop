"""真实受限账号验证：库存页面 -> 存储过程 -> 自动审计。"""
import pytest
from app import create_app
from app import extensions
from app.services.inventory_service import adjust_inventory
from dao.database import Database


@pytest.mark.integration
def test_inventory_page_uses_database_procedure(config, monkeypatch):
    db = Database(config)
    monkeypatch.setattr(extensions, '_db', db)
    app = create_app()
    app.config.update(TESTING=True, SECRET_KEY='stage3-test')
    client = app.test_client()
    with client.session_transaction() as session:
        session['employee_id'] = 'E001'
        session['role'] = '店长'
    with db.read('manager') as conn:
        before = conn.execute("SELECT quantity FROM dbo.Inventory WHERE product_id='P003'").fetchval()
    changed = False
    try:
        response = client.post('/inventory/P003/adjust', data={'change_qty': '1', 'remark': 'pytest-stage3-page'})
        assert response.status_code == 302
        changed = True
        with db.read('manager') as conn:
            assert conn.execute("SELECT quantity FROM dbo.Inventory WHERE product_id='P003'").fetchval() == before + 1
            audit = conn.execute("SELECT TOP(1) before_qty,after_qty,employee_id FROM dbo.InventoryAudit WHERE product_id='P003' ORDER BY audit_id DESC").fetchone()
            assert (audit[0], audit[1], audit[2].strip()) == (before, before + 1, 'E001')
    finally:
        if changed:
            with app.test_request_context():
                from flask import session
                session['employee_id'] = 'E001'
                session['role'] = '店长'
                adjust_inventory('P003', change_qty=-1, change_type='销售', remark='pytest-stage3-restore')
