"""SQLite schema regression tests. Run with python3 -m unittest discover -s test."""
from contextlib import closing
from pathlib import Path
import sqlite3
import unittest


ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / 'assets' / 'database'
V1 = (ASSETS / 'schema_v1.sql').read_text()
V2 = (ASSETS / 'migrate_v1_to_v2.sql').read_text()


def schema(db):
    return db.execute("SELECT type, name, sql FROM sqlite_master ORDER BY type, name").fetchall()


class MerchantSchemaTest(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(':memory:')
        self.addCleanup(self.db.close)
        self.db.executescript(V1)

    def test_upgrade_preserves_pending_work(self):
        self.db.execute("INSERT INTO cache_scope VALUES (1,'server','db',7,4)")
        self.db.execute("INSERT INTO outbox(operation_id,model,action,payload_json,created_at) "
                        "VALUES ('op','sale.order','create','{}','2026-12-08')")
        self.db.executescript(V2)
        self.assertEqual(self.db.execute('PRAGMA user_version').fetchone(), (2,))
        self.assertEqual(self.db.execute('SELECT user_id, company_id FROM cache_scope').fetchone(), (7, 4))
        self.assertEqual(self.db.execute('SELECT operation_id, state FROM outbox').fetchone(), ('op', 'pending'))
        before = schema(self.db)
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.executescript(V2)
        self.assertEqual(schema(self.db), before)

    def test_duplicate_packaging_barcode_aborts_without_data_loss(self):
        self.db.executescript("""
            INSERT INTO uom_uom(id,name) VALUES(1,'Box');
            INSERT INTO product_template(id,name) VALUES(1,'Coffee');
            INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1);
            INSERT INTO product_uom(id,product_id,uom_id,barcode) VALUES(1,1,1,'001'),(2,1,1,'001');
        """)
        with self.assertRaises(sqlite3.IntegrityError):
            with self.db:
                self.db.executescript(V2)
        self.assertEqual(self.db.execute('PRAGMA user_version').fetchone(), (1,))
        self.assertEqual(self.db.execute('SELECT count(*) FROM product_uom').fetchone(), (2,))
        self.assertEqual(self.db.execute("SELECT count(*) FROM sqlite_master WHERE name='account_move'").fetchone(), (0,))

    def test_empty_template(self):
        self.db.executescript(V2)
        path = ROOT / 'database' / 'matjari_v2.sqlite3'
        with closing(sqlite3.connect(path.as_uri() + '?mode=ro', uri=True)) as db:
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (2,))
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchall(), [('ok',)])
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(schema(db), schema(self.db))
            tables = db.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()
            self.assertEqual(len(tables), 37)
            for (table,) in tables:
                self.assertEqual(db.execute(f'SELECT count(*) FROM "{table}"').fetchone(), (0,))

    def test_document_lines_taxes_and_reversals(self):
        self.db.executescript(V2)
        self.db.executescript("""
            BEGIN;
            INSERT INTO res_currency(id,name) VALUES(1,'YER');
            INSERT INTO res_company(id,name,currency_id) VALUES(1,'Merchant',1);
            INSERT INTO res_partner(id,name) VALUES(3,'Customer'),(4,'Vendor');
            INSERT INTO uom_uom(id,name) VALUES(1,'Unit');
            INSERT INTO product_template(id,name) VALUES(1,'Coffee');
            INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1);
            INSERT INTO account_account(id,name,account_type) VALUES(1,'Revenue','income');
            INSERT INTO account_journal(id,name,code,type,company_id) VALUES
                (1,'Sales','S','sale',1),(2,'Purchases','P','purchase',1);
            INSERT INTO sale_order(id,name,company_id,partner_id,partner_invoice_id,partner_shipping_id,date_order)
                VALUES(1,'S1',1,3,3,3,'2026-12-08');
            INSERT INTO sale_order_line(id,order_id,product_id,product_uom_id,product_uom_qty,price_unit)
                VALUES(1,1,1,1,'2.5','1.2500'),(2,1,1,1,'1','1.2500');
            INSERT INTO purchase_order(id,name,company_id,partner_id,currency_id,date_order)
                VALUES(1,'P1',1,4,1,'2026-12-08');
            INSERT INTO purchase_order_line(id,order_id,product_id,uom_id,product_qty,price_unit,date_planned)
                VALUES(1,1,1,1,'5','1.00','2026-12-09');
            INSERT INTO account_move(id,move_type,state,date,journal_id,currency_id,reversed_entry_id)
                VALUES(2,'out_refund','posted','2026-12-09',1,1,1),
                      (1,'out_invoice','posted','2026-12-08',1,1,NULL),
                      (3,'in_invoice','draft','2026-12-08',2,1,NULL),
                      (4,'in_refund','draft','2026-12-09',2,1,3);
            INSERT INTO account_move_line(id,move_id,display_type,currency_id,account_id,purchase_line_id)
                VALUES(1,1,'product',1,1,NULL),(2,1,'line_note',1,NULL,NULL),
                      (3,1,'payment_term',1,1,NULL),(4,3,'product',1,1,1);
            INSERT INTO sale_order_line_invoice_rel VALUES(1,1),(2,1);
            INSERT INTO account_tax_group(id,name,company_id) VALUES(1,'Group',1);
            INSERT INTO account_tax(id,name,company_id,tax_group_id,type_tax_use,amount_type,amount,sequence)
                VALUES(1,'A',1,1,'sale','percent','5',1),(2,'B',1,1,'sale','percent','1.25',2);
            INSERT INTO account_tax_sale_order_line_rel VALUES(1,1),(1,2);
            INSERT INTO account_move_line_account_tax_rel VALUES(1,1),(1,2);
            COMMIT;
        """)
        self.assertEqual(self.db.execute('SELECT price_unit FROM sale_order_line WHERE id=1').fetchone(), ('1.2500',))
        self.assertEqual(self.db.execute('SELECT id FROM invoice_line_ids WHERE move_id=1 ORDER BY id').fetchall(), [(1,), (2,)])
        self.assertEqual(self.db.execute('SELECT id,reversed_entry_id FROM account_move WHERE reversed_entry_id IS NOT NULL ORDER BY id').fetchall(), [(2,1),(4,3)])
        self.assertEqual(self.db.execute('SELECT purchase_line_id FROM account_move_line WHERE id=4').fetchone(), (1,))
        self.assertEqual(self.db.execute('PRAGMA foreign_key_check').fetchall(), [])
        with self.assertRaises(sqlite3.IntegrityError), self.db:
            self.db.execute('INSERT INTO sale_order_line_invoice_rel VALUES(2,1)')
        with self.assertRaises(sqlite3.IntegrityError), self.db:
            self.db.execute('INSERT INTO sale_order_line_invoice_rel VALUES(1,999)')
