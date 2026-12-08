from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV22Test(unittest.TestCase):
    def test_combo_preparation_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,22):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'Shop');
                INSERT INTO product_template(id,name) VALUES(1,'Combo'),(2,'Tea');
                INSERT INTO product_product(id,product_tmpl_id) VALUES(1,2);
                INSERT INTO product_combo(id,name,company_id,qty_max,qty_free) VALUES(1,'Drink',1,2,1);
                INSERT INTO product_combo_item(id,combo_id,product_id,extra_price) VALUES(1,1,1,'5.00');
                INSERT INTO product_template_combo_rel VALUES(1,1);
                INSERT INTO pos_config(id,name,company_id) VALUES(1,'Register',1);
                INSERT INTO pos_printer(id,name,use_type,paper_size) VALUES(1,'Kitchen','preparation','80');
                INSERT INTO pos_config_printer_rel VALUES(1,1);
                INSERT INTO pos_order(id,name,company_id,config_id) VALUES(1,'P1',1,1);
                INSERT INTO pos_order_line(id,order_id,product_id,name,combo_item_id) VALUES(1,1,1,'L1',1);
                INSERT INTO pos_prep_order(id,pos_order_id) VALUES(1,1);
                INSERT INTO pos_prep_line(id,prep_order_id,pos_order_line_id,product_id,quantity,cancelled) VALUES(1,1,1,1,'2','1');
                INSERT INTO pos_pack_operation_lot(id,pos_order_line_id,order_id,product_id,lot_name) VALUES(1,1,1,1,'LOT-01');
            """)
            self.assertEqual(db.execute('SELECT quantity,cancelled FROM pos_prep_line').fetchone(), ('2','1'))
            self.assertEqual(db.execute('SELECT lot_name FROM pos_pack_operation_lot').fetchone(), ('LOT-01',))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (22,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
