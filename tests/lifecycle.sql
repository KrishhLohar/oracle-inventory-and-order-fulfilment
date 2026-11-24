whenever sqlerror exit sql.sqlcode rollback
set serveroutput on

declare
  v_tag varchar2(20) := 'T'||substr(rawtohex(sys_guid()),1,12);
  v_line number;
  v_second number;
  v_third number;
  procedure eq(p_found number,p_expected number,p_check varchar2) is
  begin
    if p_found is null or p_found<>p_expected then
      raise_application_error(-20100,p_check||' expected '||p_expected||' found '||p_found);
    end if;
  end;
  procedure inventory(p_on_hand number,p_reserved number) is
    v_inventory ful_inventory_dashboard%rowtype;
  begin
    select * into v_inventory from ful_inventory_dashboard where sku=v_tag and location_code=v_tag;
    eq(v_inventory.on_hand,p_on_hand,'Inventory on hand');
    eq(v_inventory.reserved,p_reserved,'Inventory reserved');
    eq(v_inventory.available,p_on_hand-p_reserved,'Inventory available');
  end;
  procedure quantities(p_line number,p_shipped number,p_reserved number,p_backordered number) is
    v_order ful_order_queue%rowtype;
  begin
    select * into v_order from ful_order_queue where line_id=p_line;
    eq(v_order.shipped,p_shipped,'Line shipped');
    eq(v_order.reserved,p_reserved,'Line reserved');
    eq(v_order.backordered,p_backordered,'Line backordered');
  end;
  procedure audit_total(p_receipts number,p_releases number) is
    v_receipts number;
    v_releases number;
    v_reserved number;
    v_on_hand number;
    v_relative ful_inventory_dashboard%rowtype;
  begin
    select count(case when movement_type='RECEIPT' then 1 end),
           count(case when movement_type='RELEASE' then 1 end),
           sum(on_hand_delta),sum(reserved_delta)
      into v_receipts,v_releases,v_on_hand,v_reserved
      from ful_movement_audit where sku=v_tag;
    select * into v_relative from ful_inventory_dashboard where sku=v_tag;
    eq(v_receipts,p_receipts,'Receipt movements');
    eq(v_releases,p_releases,'Release movements');
    eq(v_on_hand,v_relative.on_hand,'Movement total on hand');
    eq(v_reserved,v_relative.reserved,'Movement total reserved');
  end;
begin
  fulfilment.register_product(v_tag,'Lifecycle Product');
  fulfilment.register_location(v_tag,'Lifecycle Location');
  fulfilment.receive_stock(v_tag||'-r1','tester','Opening stock',v_tag,v_tag,2);
  fulfilment.open_order(v_tag||'-o1','tester','Enter order',v_tag||'-A','DEMO');
  fulfilment.add_line(v_tag||'-l1','tester','Reserve order',v_tag||'-A',1,v_tag,v_tag,3);
  select line_id into v_line from ful_order_queue where order_ref=v_tag||'-A';
  inventory(2,2);
  quantities(v_line,0,2,1);
  fulfilment.open_order(v_tag||'-o2','tester','Enter order',v_tag||'-B','DEMO');
  fulfilment.add_line(v_tag||'-l2','tester','Reserve order',v_tag||'-B',1,v_tag,v_tag,1);
  select line_id into v_second from ful_order_queue where order_ref=v_tag||'-B';
  quantities(v_second,0,0,1);
  fulfilment.open_order(v_tag||'-o3','tester','Enter order',v_tag||'-C','DEMO');
  fulfilment.add_line(v_tag||'-l3','tester','Reserve order',v_tag||'-C',1,v_tag,v_tag,1);
  select line_id into v_third from ful_order_queue where order_ref=v_tag||'-C';

  begin
    fulfilment.ship_line(v_tag||'-s1','tester','Partial shipment',v_line,3);
    raise_application_error(-20100,'Overship should fail');
  exception when others then
    if sqlcode<>-20006 then raise; end if;
  end;
  fulfilment.ship_line(v_tag||'-s1','tester','Partial shipment',v_line,1);
  fulfilment.ship_line(v_tag||'-s1','tester','Partial shipment',v_line,1);
  inventory(1,1);
  quantities(v_line,1,1,1);

  fulfilment.receive_stock(v_tag||'-r2','tester','First replenishment',v_tag,v_tag,2);
  fulfilment.receive_stock(v_tag||'-r2','tester','First replenishment',v_tag,v_tag,2);
  quantities(v_line,1,2,0);
  quantities(v_second,0,1,0);
  quantities(v_third,0,0,1);
  inventory(3,3);
  begin
    fulfilment.receive_stock(v_tag||'-r2','tester','First replenishment',v_tag,v_tag,8);
    raise_application_error(-20100,'Conflicting request should fail');
  exception when others then
    if sqlcode<>-20004 then raise; end if;
  end;
  fulfilment.ship_line(v_tag||'-s2','tester','Finish first order',v_line,2);
  fulfilment.cancel_line(v_tag||'-c2','tester','Customer cancellation',v_second);
  fulfilment.cancel_line(v_tag||'-c2','tester','Customer cancellation',v_second);
  fulfilment.cancel_line(v_tag||'-c3','tester','Cancellation repeated',v_second);
  quantities(v_line,3,0,0);
  quantities(v_second,0,0,0);
  quantities(v_third,0,1,0);
  inventory(1,1);
  audit_total(2,1);
  dbms_output.put_line('PASS partial reservations, partial ship, FIFO replenishment, replay conflict, cancellation and movement reconciliation');
  rollback;
end;
/
exit success
