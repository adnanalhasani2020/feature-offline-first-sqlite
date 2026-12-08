from contextlib import closing
from decimal import Decimal
import sqlite3
import unittest

from test_sqlite_schema import ASSETS, ROOT, schema


class PaymentSchemaTest(unittest.TestCase):
    def test_split_payment_snapshot(self):
        db = sqlite3.connect(':memory:')
        self.addCleanup(db.close)
        def template(version):
            path = ROOT / 'database' / f'matjari_v{version}.sqlite3'
            return closing(sqlite3.connect(path.as_uri() + '?mode=ro', uri=True))

        with template(3) as previous:
            previous.backup(db)
        db.executescript("""
            INSERT INTO sync_cursor(model,last_server_id) VALUES ('account.move',4),('account.move.line',7),('stock.move',8);
            INSERT INTO res_currency(id,name) VALUES(1,'YER');
            INSERT INTO res_company(id,name,currency_id) VALUES(1,'Merchant',1);
            INSERT INTO res_partner(id,name) VALUES(1,'Customer');
            INSERT INTO account_account(id,name,account_type) VALUES(1,'Receivable','asset_receivable');
            INSERT INTO account_journal(id,name,code,type,company_id)
                VALUES(1,'Sales','S','sale',1),(2,'Cash','C','cash',1);
            INSERT INTO account_move(id,move_type,state,date,journal_id,currency_id,partner_id,amount_total,amount_residual)
                VALUES(1,'out_invoice','posted','2026-12-08',1,1,1,'20000','20000'),
                      (2,'out_invoice','posted','2026-12-08',1,1,1,'15000','15000');
        """)
        migration = (ASSETS / 'migrate_v3_to_v4.sql').read_text()
        db.executescript(migration)
        self.assertEqual(db.execute('SELECT model,last_server_id FROM sync_cursor').fetchall(), [('stock.move',8)])
        with template(4) as current:
            self.assertEqual(schema(db), schema(current))
            self.assertEqual(current.execute('PRAGMA user_version').fetchone(), (4,))
            self.assertEqual(current.execute('PRAGMA integrity_check').fetchall(), [('ok',)])
        db.executescript("""
            BEGIN;
            INSERT INTO account_payment_method(id,name,code,payment_type) VALUES(1,'Cash','manual','inbound');
            INSERT INTO account_payment_method_line(id,payment_method_id,journal_id) VALUES(1,1,2);
            INSERT INTO account_payment(id,date,company_id,journal_id,state,partner_type,payment_type,
                partner_id,currency_id,amount,payment_method_line_id,move_id)
                VALUES(1,'2026-12-09',1,2,'paid','customer','inbound',1,1,'30000',1,3);
            INSERT INTO account_move(id,move_type,state,date,journal_id,currency_id,origin_payment_id)
                VALUES(3,'entry','posted','2026-12-09',2,1,1);
            INSERT INTO account_move_line(id,move_id,account_id,currency_id,display_type,balance)
                VALUES(11,1,1,1,'payment_term','20000'),(22,2,1,1,'payment_term','15000'),
                      (33,3,1,1,'product','-30000');
            INSERT INTO account_move__account_payment VALUES(1,1),(2,1);
            INSERT INTO account_partial_reconcile(id,debit_move_id,credit_move_id,amount,
                debit_currency_id,credit_currency_id,debit_amount_currency,credit_amount_currency)
                VALUES(1,11,33,'20000',1,1,'20000','20000'),(2,22,33,'10000',1,1,'10000','10000');
            UPDATE account_move SET amount_residual='0' WHERE id=1;
            UPDATE account_move SET amount_residual='5000' WHERE id=2;
            COMMIT;
        """)
        rows = db.execute("""SELECT i.id,i.amount_total,i.amount_residual,r.amount
            FROM account_payment p JOIN account_move_line credit ON credit.move_id=p.move_id
            JOIN account_partial_reconcile r ON r.credit_move_id=credit.id
            JOIN account_move_line debit ON debit.id=r.debit_move_id
            JOIN account_move i ON i.id=debit.move_id WHERE p.id=1 ORDER BY i.id""").fetchall()
        self.assertEqual(rows, [(1,'20000','0','20000'), (2,'15000','5000','10000')])
        self.assertEqual(sum(Decimal(r[3]) for r in rows), Decimal('30000'))
        for _, total, residual, allocated in rows:
            self.assertEqual(Decimal(total)-Decimal(allocated), Decimal(residual))
        self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
        with self.assertRaises(sqlite3.IntegrityError), db:
            db.execute('UPDATE account_partial_reconcile SET debit_move_id=999 WHERE id=1')
        with self.assertRaises(sqlite3.IntegrityError):
            db.executescript(migration)
