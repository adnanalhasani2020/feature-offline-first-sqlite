from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV8Test(unittest.TestCase):
    def test_additive_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            db.execute("INSERT INTO product_template(id,name) VALUES(1,'Tea')")
            db.execute("INSERT INTO outbox(operation_id,model,action,payload_json,created_at) VALUES('v8-op','sale.order','create','{}','2026-12-08')")
            db.commit()
            migration = (ASSETS / 'migrate_v7_to_v8.sql').read_text()
            db.executescript(migration)
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (8,))
            self.assertEqual(db.execute('SELECT name,description FROM product_template').fetchone(), ('Tea', None))
            self.assertEqual(db.execute('SELECT operation_id FROM outbox').fetchone(), ('v8-op',))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
            with self.assertRaises(sqlite3.IntegrityError):
                db.executescript(migration)
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (8,))
