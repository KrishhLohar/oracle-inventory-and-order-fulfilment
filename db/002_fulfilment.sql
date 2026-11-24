whenever sqlerror exit sql.sqlcode rollback
set define off

create or replace package fulfilment authid definer as
  procedure register_product(p_sku varchar2, p_name varchar2);
  procedure register_location(p_code varchar2, p_name varchar2);
  procedure open_order(p_request varchar2, p_actor varchar2, p_reason varchar2,
                       p_order varchar2, p_customer varchar2);
  procedure add_line(p_request varchar2, p_actor varchar2, p_reason varchar2,
                     p_order varchar2, p_line_no number, p_sku varchar2, p_location varchar2, p_quantity number);
  procedure receive_stock(p_request varchar2, p_actor varchar2, p_reason varchar2,
                          p_sku varchar2, p_location varchar2, p_quantity number);
  procedure ship_line(p_request varchar2, p_actor varchar2, p_reason varchar2,
                       p_line_id number, p_quantity number);
  procedure cancel_line(p_request varchar2, p_actor varchar2, p_reason varchar2, p_line_id number);
end fulfilment;
/

create or replace package body fulfilment as
  procedure require_id(p_value varchar2, p_max number) is
  begin
    if p_value is null or length(p_value)>p_max or not regexp_like(p_value, '^[A-Za-z0-9_.-]+$', 'c') then
      raise_application_error(-20001, 'Invalid identifier.');
    end if;
  end;

  procedure require_quantity(p_qty number, p_max number default 1000000) is
  begin
    if p_qty is null or p_qty <> trunc(p_qty) or p_qty not between 1 and p_max then
      raise_application_error(-20002, 'Invalid whole quantity.');
    end if;
  end;

  function request_is_new(p_request varchar2, p_action varchar2, p_actor varchar2,
                          p_reason varchar2, p_payload varchar2) return boolean is
    v_existing ful_request%rowtype;
  begin
    require_id(p_request, 80);
    if trim(p_actor) is null or length(p_actor)>128 or trim(p_reason) is null or length(p_reason)>240 then
      raise_application_error(-20003, 'Actor and reason are required.');
    end if;
    insert into ful_request(request_id, action_name, payload, actor, reason)
      values(p_request, p_action, p_payload, p_actor, p_reason);
    return true;
  exception when dup_val_on_index then
    select * into v_existing from ful_request where request_id=p_request;
    if v_existing.action_name<>p_action or v_existing.payload<>p_payload or
       v_existing.actor<>p_actor or v_existing.reason<>p_reason then
      raise_application_error(-20004, 'Request ID already used for another operation.');
    end if;
    return false;
  end;

  procedure register_product(p_sku varchar2, p_name varchar2) is
  begin
    require_id(p_sku, 40);
    insert into ful_product values(p_sku, trim(p_name));
  end;

  procedure register_location(p_code varchar2, p_name varchar2) is
  begin
    require_id(p_code, 40);
    insert into ful_location values(p_code, trim(p_name));
  end;

  procedure lock_inventory(p_sku varchar2, p_location varchar2, p_available out number) is
    v_locked varchar2(40);
  begin
    begin
      select sku into v_locked from ful_inventory
        where sku=p_sku and location_code=p_location for update;
    exception when no_data_found then
      begin
        insert into ful_inventory(sku,location_code) values(p_sku,p_location);
      exception when dup_val_on_index then null;
      end;
      select sku into v_locked from ful_inventory
        where sku=p_sku and location_code=p_location for update;
    end;
    select on_hand-reserved into p_available from ful_inventory
      where sku=p_sku and location_code=p_location;
  end;

  procedure move_stock(p_request varchar2, p_line number, p_sku varchar2, p_location varchar2,
                       p_type varchar2, p_on_hand number, p_reserved number) is
  begin
    update ful_inventory set on_hand=on_hand+p_on_hand, reserved=reserved+p_reserved
      where sku=p_sku and location_code=p_location;
    insert into ful_movement(request_id,line_id,sku,location_code,movement_type,on_hand_delta,reserved_delta)
      values(p_request,p_line,p_sku,p_location,p_type,p_on_hand,p_reserved);
  end;

  procedure allocate_waiting(p_request varchar2, p_sku varchar2, p_location varchar2, p_available number) is
    v_available number := p_available;
    v_granted number;
  begin
    if v_available <= 0 then return; end if;
    for waiting in (
      select l.line_id, l.requested-l.shipped-r.quantity remaining
      from ful_line l join ful_reservation r on r.line_id=l.line_id
      where l.sku=p_sku and l.location_code=p_location and l.cancelled=0
        and l.requested-l.shipped-r.quantity>0
      order by l.created_at,l.line_id
    ) loop
      v_granted := least(waiting.remaining,v_available);
      update ful_reservation set quantity=quantity+v_granted where line_id=waiting.line_id;
      move_stock(p_request, waiting.line_id, p_sku, p_location, 'RESERVE', 0, v_granted);
      v_available := v_available-v_granted;
      exit when v_available=0;
    end loop;
  end;

  procedure open_order(p_request varchar2, p_actor varchar2, p_reason varchar2,
                       p_order varchar2, p_customer varchar2) is
  begin
    savepoint ful_operation;
    require_id(p_order,48);
    require_id(p_customer,80);
    if not request_is_new(p_request,'OPEN',p_actor,p_reason,p_order||':'||p_customer) then return; end if;
    insert into ful_order(order_ref,customer_ref,created_by) values(p_order,p_customer,p_actor);
  exception when others then
    rollback to ful_operation;
    raise;
  end;

  procedure add_line(p_request varchar2, p_actor varchar2, p_reason varchar2,
                     p_order varchar2, p_line_no number, p_sku varchar2, p_location varchar2, p_quantity number) is
    v_available number;
    v_line number;
  begin
    savepoint ful_operation;
    require_id(p_order,48);
    require_id(p_sku,40);
    require_id(p_location,40);
    require_quantity(p_line_no,999);
    require_quantity(p_quantity);
    if not request_is_new(p_request,'ADD_LINE',p_actor,p_reason,
        p_order||':'||p_line_no||':'||p_sku||':'||p_location||':'||p_quantity) then return; end if;
    lock_inventory(p_sku,p_location,v_available);
    insert into ful_line(order_ref,line_no,sku,location_code,requested)
      values(p_order,p_line_no,p_sku,p_location,p_quantity) returning line_id into v_line;
    insert into ful_reservation(line_id) values(v_line);
    allocate_waiting(p_request,p_sku,p_location,v_available);
  exception when others then
    rollback to ful_operation;
    raise;
  end;

  procedure receive_stock(p_request varchar2, p_actor varchar2, p_reason varchar2,
                          p_sku varchar2, p_location varchar2, p_quantity number) is
    v_available number;
  begin
    savepoint ful_operation;
    require_id(p_sku,40);
    require_id(p_location,40);
    require_quantity(p_quantity);
    if not request_is_new(p_request,'RECEIVE',p_actor,p_reason,p_sku||':'||p_location||':'||p_quantity) then return; end if;
    lock_inventory(p_sku,p_location,v_available);
    move_stock(p_request,null,p_sku,p_location,'RECEIPT',p_quantity,0);
    allocate_waiting(p_request,p_sku,p_location,v_available+p_quantity);
  exception when others then
    rollback to ful_operation;
    raise;
  end;

  procedure lock_line_stock(p_line_id number, p_available out number, p_line out ful_line%rowtype,
                            p_reserved out number) is
  begin
    select * into p_line from ful_line where line_id=p_line_id;
    lock_inventory(p_line.sku,p_line.location_code,p_available);
    select * into p_line from ful_line where line_id=p_line_id;
    select quantity into p_reserved from ful_reservation where line_id=p_line_id;
  exception when no_data_found then
    raise_application_error(-20005,'Order line not found.');
  end;

  procedure ship_line(p_request varchar2, p_actor varchar2, p_reason varchar2,
                       p_line_id number, p_quantity number) is
    v_available number;
    v_reserved number;
    v_line ful_line%rowtype;
  begin
    savepoint ful_operation;
    require_quantity(p_line_id,999999999999999);
    require_quantity(p_quantity);
    if not request_is_new(p_request,'SHIP',p_actor,p_reason,p_line_id||':'||p_quantity) then return; end if;
    lock_line_stock(p_line_id,v_available,v_line,v_reserved);
    if v_line.cancelled=1 or p_quantity>v_reserved then
      raise_application_error(-20006,'Quantity exceeds active reservation.');
    end if;
    update ful_reservation set quantity=quantity-p_quantity where line_id=p_line_id;
    update ful_line set shipped=shipped+p_quantity where line_id=p_line_id;
    move_stock(p_request,p_line_id,v_line.sku,v_line.location_code,'SHIP',-p_quantity,-p_quantity);
  exception when others then
    rollback to ful_operation;
    raise;
  end;

  procedure cancel_line(p_request varchar2, p_actor varchar2, p_reason varchar2, p_line_id number) is
    v_available number;
    v_reserved number;
    v_line ful_line%rowtype;
  begin
    savepoint ful_operation;
    require_quantity(p_line_id,999999999999999);
    if not request_is_new(p_request,'CANCEL',p_actor,p_reason,to_char(p_line_id,'FM999999999999999')) then return; end if;
    lock_line_stock(p_line_id,v_available,v_line,v_reserved);
    if v_line.cancelled=1 then return; end if;
    if v_line.shipped=v_line.requested then
      raise_application_error(-20007,'A fully shipped line cannot be cancelled.');
    end if;
    update ful_line set cancelled=1 where line_id=p_line_id;
    if v_reserved>0 then
      update ful_reservation set quantity=0 where line_id=p_line_id;
      move_stock(p_request,p_line_id,v_line.sku,v_line.location_code,'RELEASE',0,-v_reserved);
      allocate_waiting(p_request,v_line.sku,v_line.location_code,v_available+v_reserved);
    end if;
  exception when others then
    rollback to ful_operation;
    raise;
  end;
end fulfilment;
/

show errors package fulfilment
show errors package body fulfilment

declare
  v_errors number;
begin
  select count(*) into v_errors from user_errors where name='FULFILMENT' and attribute='ERROR';
  if v_errors>0 then raise_application_error(-20099, 'FULFILMENT did not compile.'); end if;
end;
/
