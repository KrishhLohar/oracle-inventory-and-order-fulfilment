# Browser walkthrough

Verified Warehouse Control on the local ORDS and Oracle APEX runtime. The operator shipped one reserved unit of GEAR-24 on DEMO-104. The queue showed one shipped unit, one reserved unit and one open backorder. Receiving one unit raised reservations to two and cleared the backorder. The final two-unit shipment left the order fulfilled with three shipped, zero reserved and zero backordered. The audit showed the stock receipt, FIFO reserve and both shipments with the authenticated operator and entered reasons.

A separate viewer sign-in displayed the inventory and order queue without the command form. The [operator dashboard screenshot](warehouse-control.jpg) shows the final order status.
