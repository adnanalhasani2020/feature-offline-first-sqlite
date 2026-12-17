# Matjari A2UI pilot

Uses the official published A2UI Flutter 0.7.0 and core 0.11.0 packages, not a fork or duplicated renderer. API reference: https://pub.dev/packages/a2ui_flutter/versions/0.7.0 . Upstream licensing remains with the packages.

This isolated package deliberately does not change the existing app's Material imports or dependency graph. The native Odoo quotation summary accepts trusted local values and dispatches only a local refresh callback. No AI service, network actions, SQLite, payment or sale confirmation. Run flutter pub get, flutter analyze, flutter test in this directory. Integration into existing chat is gated on passing those tests and Material compatibility verification. The current chat renderer remains unchanged.
