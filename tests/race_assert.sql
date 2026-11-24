whenever sqlerror exit sql.sqlcode rollback
set serveroutput on
declare
  v_count number;
begin
  select count(*) into v_count from ful_order_queue where sku='&1'
    and ((order_ref='&1-A' and reserved=1 and backordered=0)
      or (order_ref='&1-B' and reserved=0 and backordered=1));
  if v_count<>2 then raise_application_error(-20100,'Expected one reserve and one backorder'); end if;
  select count(*) into v_count from ful_inventory_dashboard where sku='&1' and on_hand=1 and reserved=1 and available=0;
  if v_count<>1 then raise_application_error(-20100,'Last unit was not conserved'); end if;
  select count(*) into v_count from ful_movement_audit where sku='&1' and movement_type='RESERVE';
  if v_count<>1 then raise_application_error(-20100,'Expected exactly one reservation movement'); end if;
  dbms_output.put_line('PASS last-unit race conserved stock, with second order backordered');
end;
/
exit success
