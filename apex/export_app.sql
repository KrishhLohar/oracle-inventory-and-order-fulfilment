whenever sqlerror exit sql.sqlcode rollback
set echo off feedback off verify off heading off pages 0 trimspool on trimout on
set long 10000000 longchunksize 32767 lines 32767
variable application_source clob
begin
  apex_util.set_workspace('FULFILMENT');
  declare
    v_files apex_t_export_files;
  begin
    v_files := apex_export.get_application(p_application_id=>100,p_with_acl_assignments=>false);
    :application_source := v_files(1).contents;
  end;
end;
/
print application_source
exit success
