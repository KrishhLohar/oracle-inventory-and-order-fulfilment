whenever sqlerror exit sql.sqlcode rollback
set define off

create or replace package fulfilment_screen authid current_user as
  function can_operate return boolean;
  function dashboard return clob;
  procedure submit_operation(p_operation varchar2, p_request varchar2, p_reason varchar2, p_sku varchar2,
    p_location varchar2, p_order varchar2, p_customer varchar2, p_line number, p_quantity number, p_name varchar2);
end fulfilment_screen;
/

create or replace package body fulfilment_screen as
  function can_operate return boolean is
  begin
    return apex_authentication.is_authenticated and apex_acl.has_user_role(
      p_application_id=>to_number(v('APP_ID')),p_user_name=>v('APP_USER'),p_role_static_id=>'OPERATOR');
  end;

  function dashboard return clob is
    v_html clob;
    v_units number;
    v_reserved number;
    v_backordered number;
    v_active number;
    procedure append(p_line varchar2) is
    begin
      dbms_lob.writeappend(v_html, length(p_line),p_line);
    end;
    function esc(p_value varchar2) return varchar2 is
    begin
      return apex_escape.html(p_value);
    end;
    procedure cell(p_value varchar2) is
    begin
      append('<td>'||esc(p_value)||'</td>');
    end;
    procedure card(p_title varchar2,p_value number) is
    begin
      append('<article class="ful-card"><h3>'||esc(p_title)||'</h3><strong>'||to_char(p_value)||'</strong></article>');
    end;
  begin
    dbms_lob.createtemporary(v_html,true,dbms_lob.call);
    select nvl(sum(on_hand),0),nvl(sum(reserved),0) into v_units,v_reserved from ful_owner.ful_inventory_dashboard;
    select nvl(sum(backordered),0),count(*) into v_backordered,v_active from ful_owner.ful_order_queue
      where status not in ('FULFILLED','CANCELLED');
    append('<section class="ful-summary" aria-label="Stock and order totals">');
    card('On hand',v_units);
    card('Reserved',v_reserved);
    card('Backordered units',v_backordered);
    card('Active order lines',v_active);
    append('</section>');
    if can_operate then
      append('<p class="ful-action-link"><a href="'||
        apex_escape.html_attribute(apex_page.get_url(p_page=>1)||'#warehouse-actions')||
        '">Apply a warehouse operation</a></p>');
    end if;
    append('<div class="ful-panel"><h2>Inventory balances</h2><div class="ful-scroll"><table>');
    append('<thead><tr><th scope="col">SKU</th><th scope="col">Product</th><th scope="col">Location</th><th scope="col">On hand</th><th scope="col">Reserved</th><th scope="col">Available</th></tr></thead><tbody>');
    for r in (select * from ful_owner.ful_inventory_dashboard order by sku,location_code fetch first 100 rows only) loop
      append('<tr>');
      cell(r.sku); cell(r.product); cell(r.location_code); cell(r.on_hand); cell(r.reserved); cell(r.available);
      append('</tr>');
    end loop;
    append('</tbody></table></div></div><div class="ful-panel"><h2>Order queue</h2><div class="ful-scroll"><table>');
    append('<thead><tr><th scope="col">Line ID</th><th scope="col">Order</th><th scope="col">SKU</th><th scope="col">Requested</th><th scope="col">Reserved</th><th scope="col">Backordered</th><th scope="col">Shipped</th><th scope="col">Status</th></tr></thead><tbody>');
    for r in (select * from ful_owner.ful_order_queue
              order by case when status in ('FULFILLED','CANCELLED') then 1 else 0 end,created_at,line_id
              fetch first 100 rows only) loop
      append('<tr>');
      cell(r.line_id); cell(r.order_ref); cell(r.sku); cell(r.requested); cell(r.reserved); cell(r.backordered);
      cell(r.shipped); cell(replace(r.status,'_',' '));
      append('</tr>');
    end loop;
    append('</tbody></table></div></div><div class="ful-panel"><h2>Latest stock movements</h2><div class="ful-scroll"><table>');
    append('<thead><tr><th scope="col">UTC time</th><th scope="col">Movement</th><th scope="col">SKU</th><th scope="col">Order</th><th scope="col">Stock change</th><th scope="col">Reserved change</th><th scope="col">Actor</th><th scope="col">Reason</th></tr></thead><tbody>');
    for r in (select * from ful_owner.ful_movement_audit order by movement_id desc fetch first 50 rows only) loop
      append('<tr>');
      cell(to_char(sys_extract_utc(r.created_at),'YYYY-MM-DD HH24:MI:SS'));
      cell(r.movement_type); cell(r.sku); cell(r.order_ref); cell(r.on_hand_delta); cell(r.reserved_delta);
      cell(r.actor); cell(r.reason);
      append('</tr>');
    end loop;
    append('</tbody></table></div></div>');
    return v_html;
  end dashboard;

  procedure submit_operation(p_operation varchar2, p_request varchar2, p_reason varchar2, p_sku varchar2,
    p_location varchar2, p_order varchar2, p_customer varchar2, p_line number, p_quantity number, p_name varchar2) is
    v_actor varchar2(128) := v('APP_USER');
  begin
    savepoint ful_screen_operation;
    if can_operate then
      null;
    else
      raise_application_error(-20008,'Warehouse operator access is required.');
    end if;
    case p_operation
      when 'ORDER' then
        ful_owner.fulfilment.open_order(p_request||'-HEAD',v_actor,p_reason,p_order,p_customer);
        ful_owner.fulfilment.add_line(p_request||'-LINE',v_actor,p_reason,p_order,1,p_sku,p_location,p_quantity);
      when 'ADD_LINE' then
        ful_owner.fulfilment.add_line(p_request,v_actor,p_reason,p_order,p_line,p_sku,p_location,p_quantity);
      when 'RECEIVE' then
        ful_owner.fulfilment.receive_stock(p_request,v_actor,p_reason,p_sku,p_location,p_quantity);
      when 'SHIP' then
        ful_owner.fulfilment.ship_line(p_request,v_actor,p_reason,p_line,p_quantity);
      when 'CANCEL' then
        ful_owner.fulfilment.cancel_line(p_request,v_actor,p_reason,p_line);
      when 'PRODUCT' then
        ful_owner.fulfilment.register_product(p_sku,p_name);
      when 'LOCATION' then
        ful_owner.fulfilment.register_location(p_location,p_name);
      else raise_application_error(-20009,'Choose a warehouse operation.');
    end case;
  exception when others then
    rollback to ful_screen_operation;
    raise;
  end submit_operation;
end fulfilment_screen;
/

show errors package body fulfilment_screen
declare
  v_errors number;
begin
  select count(*) into v_errors from user_errors where name='FULFILMENT_SCREEN' and attribute='ERROR';
  if v_errors>0 then raise_application_error(-20099, 'FULFILMENT_SCREEN did not compile.'); end if;
end;
/
