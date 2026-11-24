whenever sqlerror exit sql.sqlcode rollback
set define off

declare
  procedure create_once(p_ddl varchar2) is
  begin
    execute immediate p_ddl;
  exception when others then
    if sqlcode <> -955 then raise; end if;
  end;
begin
  create_once(q'[
    create table ful_product (
      sku varchar2(40) primary key,
      name varchar2(120) not null
    )
  ]');
  create_once(q'[
    create table ful_location (
      code varchar2(40) primary key,
      name varchar2(120) not null
    )
  ]');
  create_once(q'[
    create table ful_inventory (
      sku varchar2(40) references ful_product,
      location_code varchar2(40) references ful_location,
      on_hand number default 0 not null,
      reserved number default 0 not null,
      constraint ful_inventory_pk primary key(sku, location_code),
      constraint ful_inventory_quantity check(
        trunc(on_hand) = on_hand and trunc(reserved) = reserved
        and reserved between 0 and on_hand and on_hand <= 1000000000
      )
    )
  ]');
  create_once(q'[
    create table ful_order (
      order_ref varchar2(48) primary key,
      customer_ref varchar2(80) not null,
      created_at timestamp with time zone default systimestamp not null,
      created_by varchar2(128) not null
    )
  ]');
  create_once(q'[
    create table ful_line (
      line_id number generated always as identity primary key,
      order_ref varchar2(48) not null references ful_order,
      line_no number not null check(line_no between 1 and 999 and line_no = trunc(line_no)),
      sku varchar2(40) not null,
      location_code varchar2(40) not null,
      requested number not null check(requested between 1 and 1000000 and requested = trunc(requested)),
      shipped number default 0 not null,
      cancelled number(1) default 0 not null check(cancelled in (0,1)),
      created_at timestamp with time zone default systimestamp not null,
      constraint ful_line_order_no unique(order_ref, line_no),
      constraint ful_line_inventory foreign key(sku, location_code) references ful_inventory,
      constraint ful_line_shipped check(shipped between 0 and requested and shipped = trunc(shipped))
    )
  ]');
  create_once(q'[
    create table ful_reservation (
      line_id number primary key references ful_line,
      quantity number default 0 not null check(quantity between 0 and 1000000 and quantity = trunc(quantity))
    )
  ]');
  create_once(q'[
    create table ful_request (
      request_id varchar2(80) primary key,
      action_name varchar2(30) not null,
      payload varchar2(2000) not null,
      actor varchar2(128) not null,
      reason varchar2(240) not null,
      created_at timestamp with time zone default systimestamp not null
    )
  ]');
  create_once(q'[
    create table ful_movement (
      movement_id number generated always as identity primary key,
      request_id varchar2(80) not null references ful_request,
      line_id number references ful_line,
      sku varchar2(40) not null,
      location_code varchar2(40) not null,
      movement_type varchar2(20) not null,
      on_hand_delta number default 0 not null,
      reserved_delta number default 0 not null,
      created_at timestamp with time zone default systimestamp not null,
      constraint ful_movement_inventory foreign key(sku, location_code) references ful_inventory,
      constraint ful_movement_quantity check(
        (movement_type='RECEIPT' and line_id is null and on_hand_delta>0 and reserved_delta=0)
        or (movement_type='RESERVE' and line_id is not null and on_hand_delta=0 and reserved_delta>0)
        or (movement_type='SHIP' and line_id is not null and on_hand_delta<0 and reserved_delta=on_hand_delta)
        or (movement_type='RELEASE' and line_id is not null and on_hand_delta=0 and reserved_delta<0)
      )
    )
  ]');
  create_once('create index ful_line_queue_ix on ful_line(sku, location_code, cancelled, created_at, line_id)');
  create_once('create index ful_move_request_ix on ful_movement(request_id)');
  create_once('create index ful_move_line_ix on ful_movement(line_id)');
end;
/

create or replace view ful_inventory_dashboard as
select i.sku, p.name product, i.location_code, o.name location_name,
       i.on_hand, i.reserved, i.on_hand - i.reserved available
from ful_inventory i
join ful_product p on p.sku=i.sku
join ful_location o on o.code=i.location_code;

create or replace view ful_order_queue as
select l.line_id, l.order_ref, l.line_no, h.customer_ref, l.sku, l.location_code,
       l.requested, l.shipped, r.quantity reserved,
       case when l.cancelled=1 then 0 else l.requested - l.shipped - r.quantity end backordered,
       case when l.cancelled=1 then 'CANCELLED'
            when l.shipped=l.requested then 'FULFILLED'
            when l.shipped>0 then 'PARTIALLY_SHIPPED'
            when r.quantity=l.requested then 'RESERVED'
            when r.quantity>0 then 'PARTIALLY_RESERVED'
            else 'BACKORDERED' end status,
       l.created_at
from ful_line l
join ful_order h on h.order_ref=l.order_ref
join ful_reservation r on r.line_id=l.line_id;

create or replace view ful_movement_audit as
select m.movement_id, m.created_at, m.request_id, h.actor, h.reason, m.movement_type,
       m.line_id, l.order_ref, m.sku, m.location_code, m.on_hand_delta, m.reserved_delta
from ful_movement m
join ful_request h on h.request_id=m.request_id
left join ful_line l on l.line_id=m.line_id;
