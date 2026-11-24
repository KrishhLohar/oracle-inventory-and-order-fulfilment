whenever sqlerror exit sql.sqlcode rollback
set serveroutput on

declare
  procedure check_operation(p_user varchar2,p_expected number) is
    v_result number := 0;
    v_session number;
  begin
    apex_session.create_session(p_app_id=>100,p_page_id=>1,p_username=>p_user);
    v_session := to_number(v('APP_SESSION'));
    begin
      fulfilment_screen.submit_operation('TEST_UNKNOWN','TEST','Security test',null,null,null,null,null,null,null);
    exception when others then
      v_result := sqlcode;
    end;
    apex_session.delete_session(p_session_id=>v_session);
    if v_result<>p_expected then
      raise_application_error(-20100,p_user||' returned '||v_result||' instead of '||p_expected);
    end if;
  end;
begin
  apex_util.set_workspace('FULFILMENT');
  check_operation('WAREHOUSE_VIEWER',-20008);
  check_operation('WAREHOUSE_OPERATOR',-20009);
  begin
    execute immediate 'delete from ful_owner.ful_movement where 1=0';
    raise_application_error(-20100,'Parsing schema can delete base movements.');
  exception when others then
    if sqlcode not in (-942,-1031) then raise; end if;
  end;
  dbms_output.put_line('PASS APEX viewer denied, operator reaches command validation, parsing schema cannot delete movements');
end;
/
rollback;
exit success
