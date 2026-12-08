import sqlite3
import unittest
from contextlib import closing
from test_sqlite_schema import ROOT, ASSETS, schema


class StockSchemaTest(unittest.TestCase):
    def test_partial_return_and_upgrade(self):
        path = ROOT / 'database' / 'matjari_v2.sqlite3'
        with closing(sqlite3.connect(path.as_uri() + '?mode=ro', uri=True)) as source:
            db = sqlite3.connect(':memory:')
            self.addCleanup(db.close)
            source.backup(db)
        db.execute("INSERT INTO sync_cursor(model,last_server_id) VALUES ('stock.move',7)")
        migration = (ASSETS / 'migrate_v2_to_v3.sql').read_text()
        db.executescript(migration)
        self.assertEqual(db.execute('SELECT last_server_id FROM sync_cursor').fetchone(), (7,))
        template = ROOT / 'database' / 'matjari_v3.sqlite3'
        with closing(sqlite3.connect(template.as_uri() + '?mode=ro', uri=True)) as saved:
            self.assertEqual(schema(saved), schema(db))
            self.assertEqual(saved.execute('PRAGMA integrity_check').fetchone(), ('ok',))
            self.assertEqual(saved.execute('PRAGMA user_version').fetchone(), (3,))
        db.executescript("""
            BEGIN;
            INSERT INTO res_company(id,name) VALUES(1,'Merchant');
            INSERT INTO product_template(id,name) VALUES(1,'Coffee');
            INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1);
            INSERT INTO uom_uom(id,name) VALUES(1,'Unit');
            INSERT INTO stock_location(id,name) VALUES(1,'Shelf'),(2,'Customer');
            INSERT INTO stock_picking_type(id,name,code,company_id,default_location_src_id,default_location_dest_id)
                VALUES(1,'Delivery','outgoing',1,1,2),(2,'Return','incoming',1,2,1);
            INSERT INTO stock_picking(id,name,picking_type_id,location_id,location_dest_id,return_id)
                VALUES(1,'OUT',1,1,2,NULL),(2,'RET',2,2,1,1);
            INSERT INTO stock_move(id,picking_id,company_id,product_id,uom_id,product_uom_qty,location_id,location_dest_id,date,origin_returned_move_id)
                VALUES(1,1,1,1,1,'10',1,2,'2026-12-08',NULL),(2,2,1,1,1,'2',2,1,'2026-12-09',1);
            INSERT INTO stock_lot(id,name,product_id) VALUES(1,'LOT-A',1);
            INSERT INTO stock_move_line(id,move_id,company_id,product_id,uom_id,quantity,location_id,location_dest_id,lot_id)
                VALUES(1,1,1,1,1,'10',1,2,1),(2,2,1,1,1,'2',2,1,1);
            COMMIT;
        """)
        returned = db.execute("""SELECT r.return_id, m.origin_returned_move_id, l.quantity, l.lot_id
            FROM stock_move_line l JOIN stock_move m ON m.id=l.move_id
            JOIN stock_picking r ON r.id=m.picking_id WHERE r.return_id IS NOT NULL""").fetchall()
        self.assertEqual(returned, [(1, 1, '2', 1)])
        self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
        with self.assertRaises(sqlite3.IntegrityError), db:
            db.execute('UPDATE stock_move SET origin_returned_move_id=999 WHERE id=2')
        with self.assertRaises(sqlite3.IntegrityError):
            db.executescript(migration)
