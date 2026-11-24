# Oracle Order Fulfilment and Inventory Platform

Warehouse Control is an Oracle APEX application backed by Oracle Database and a PL/SQL fulfilment package. It manages stock, order lines, partial reservation, replenishment, shipping and cancellation. The dashboard shows on-hand and reserved stock, the backorder queue and the latest audited movements.

## Open the local demo

[Warehouse Control](http://127.0.0.1:8308/ords/r/fulfilment/warehouse-control/warehouse) accepts the local `WAREHOUSE_OPERATOR` and `WAREHOUSE_VIEWER` accounts. Their passwords are in the workspace's protected `.tools/major-oracle/apex-users.env`. The operator can submit stock and order actions. The viewer can inspect the reports. The local database uses synthetic inventory and customer references.

On a fresh demo schema, order `DEMO-104` requests three units of `GEAR-24` at `BLR`. Two units start reserved and one starts backordered. Use the line ID displayed in the queue.

1. Ship one reserved unit and see the order marked partially shipped.
2. Receive one unit of the same SKU at the same location. FIFO allocation fills the outstanding reservation.
3. Ship the remaining two units and review the fulfilled order and associated movement entries.

The operator can also register products and locations, create orders and add lines, and cancel any unshipped remainder. Cancellation releases stock once and makes that stock available to the next backorder. Fully shipped lines stay fulfilled.

## Database consistency and security

Each stock operation locks the SKU and location balance before reading or changing the corresponding reservations and lines. A shipment decreases both on-hand and reserved stock in the same transaction. Each changed balance has a signed movement. The normalized request record stores the actor, reason and logical command identity. Retrying the same request returns without a second stock movement. A conflicting reuse is rejected. Allocation processes active backorders by creation time and line ID. Oracle checks that stock and reservations are whole units and that reserved stock stays within the on-hand balance.

The owning schema is `FUL_OWNER`. The `FUL_WEB` APEX parsing schema receives execute on the definer-rights package and select on the reporting views. It writes through application procedures. APEX authentication protects the dashboard and the `OPERATOR` role gates the command form and server-side submit procedure. The APEX server supplies the authenticated actor. Independent SQL clients supply their own trusted actor and control the transaction boundary.

## Deploy

The verified local stack uses Oracle AI Database Free 26ai, APEX 24.2, ORDS 26.3.1 and Java 25. For a fresh deployment:

1. Start the [Oracle Free container](https://container-registry.oracle.com/ords/f?p=113:4::::::) or an equivalent Oracle instance. Use a persistent Oracle data volume and loopback listener for a local demo.
2. In the PDB, create dedicated `FUL_OWNER` and `FUL_WEB` schemas. The owner needs create session, table, view, sequence and procedure plus tablespace quota. The web schema needs create session and procedure. Run `@db/install.sql` as the owner, optionally `@db/003_demo.sql`, then `@db/004_apex_grants.sql`.
3. Install the APEX development environment in that PDB and configure ORDS in proxied PL/SQL Gateway mode with the matching APEX static assets. Disable REST-enabled SQL and Database Actions for this app. For local ORDS use `serve --ip-addresses 127.0.0.1 --port 8308 --apex-images /path/to/apex/images`. [APEX installation](https://docs.oracle.com/en/database/oracle/apex/24.2/htmig/downloading-installing-apex.html) · [ORDS installation](https://docs.oracle.com/en/database/oracle/oracle-rest-data-services/26.3/ordig/installing-and-configuring-oracle-rest-data-services.html)
4. Run `@apex/prepare_workspace.sql` as the PDB administrator. Run `@apex/workspace_views.sql` as `FUL_WEB`. Import [the native APEX export](apex/f100.sql) into workspace `FULFILMENT` using App Builder and parsing schema `FUL_WEB`. Create designated APEX accounts and assign the `Warehouse operator` application role to the authorized operator. The export carries the role definition with no local user assignments.
5. Verify sign-in, stock dashboard, viewer access and the order walkthrough. Keep credentials and ORDS wallets private. For network service use HTTPS, a supported and patched APEX and ORDS installation, external identity as appropriate and a tested Oracle backup and restore procedure.

The native export is the deployment artifact. The generated page source can be rebuilt in a development workspace using the SQL template, CSS and JavaScript under `apex/`.

## Evidence

- [Oracle lifecycle test](verification/oracle-lifecycle.txt) covers partial allocation and shipping, FIFO replenishment, replay conflict, cancellation and movement reconciliation.
- [Oracle concurrency test](verification/oracle-race.txt) records two sessions competing for the last unit and a confirmed Oracle lock wait. Run the harness with a disposable database using the matching container and `FUL_OWNER_PASSWORD`; copy `tests/` into `/tmp/ful-tests` inside the container before running `python3 tests/verify_race.py`.
- [APEX export import](verification/apex-import.txt) verifies restore into a second application.
- [APEX access test](verification/apex-access.txt) verifies the viewer cannot run operations, the operator reaches command validation and the parsing schema cannot delete stock movements.
- [Browser walkthrough](verification/browser.md) shows the operator clearing a backorder and completing the order.
