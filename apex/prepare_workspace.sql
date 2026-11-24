whenever sqlerror exit sql.sqlcode rollback
set define off
declare
  n number;
begin
  select count(*) into n from apex_workspaces where workspace='FULFILMENT';
  if n=0 then
    apex_instance_admin.add_workspace(p_workspace=>'FULFILMENT',p_primary_schema=>'FUL_WEB');
  end if;
end;
/
commit;
